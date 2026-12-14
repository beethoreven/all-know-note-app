import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/log.dart';
import 'auth_service.dart';
import 'drive_store.dart';

/// Sends one large file to Drive over as many connections as it takes.
///
/// Drive opens a session for the file and remembers how much of it has arrived. After a lost connection it
/// is asked, and the rest goes on from there: a change from mobile data to Wi‑Fi, or the phone pausing the
/// app for a while, costs a piece and not the file. The session lasts a week.
///
/// ★ There is no limit on the whole: how long a file takes says nothing about whether it is getting
///   anywhere. It gives up after [triesInVain] tries in a row in which Drive got nothing new.
class ResumableUpload {
  ResumableUpload(
      {required this.token,
      required this.tokenRefused,
      required this.errorFor,
      this.stall = const Duration(seconds: 60),
      this.answer = const Duration(minutes: 3),
      this.pieceSize = 32 * 1024 * 1024,
      this.triesInVain = 12,
      this.pause = _pause});

  /// An access token; asked for with every request, since a large file outlives one.
  final Future<String> Function() token;

  /// Called with a token that Drive refused.
  final Future<void> Function(String token) tokenRefused;

  /// What an answer that no retry can help means to the user.
  final CloudError Function(int status, String? reason) errorFor;

  /// A connection that takes nothing for this long is given up.
  final Duration stall;

  /// How long Drive may take to answer once it has a whole piece.
  final Duration answer;

  /// How much goes into one request; read from the file as it is sent, so it isn't held in memory. Drive
  /// wants a multiple of 256 KB.
  final int pieceSize;

  final Future<void> Function(int failures) pause;

  final int triesInVain;

  static const _endpoint = 'https://www.googleapis.com/upload/drive/v3/files';

  static Future<void> _pause(int failures) =>
      Future<void>.delayed(Duration(seconds: failures > 5 ? 30 : 1 << (failures - 1)));

  /// Returns Drive's description of the new file; empty when that got lost, with the file all there.
  Future<Map<String, Object?>> send(File file,
      {required Map<String, Object?> metadata,
      required String mime,
      required String fields,
      void Function(int sent, int total)? onProgress}) async {
    final total = await file.length();
    Uri? session;
    var arrived = 0, failures = 0;
    // Whether it is unknown how much of the last piece arrived.
    var ask = false;
    while (true) {
      try {
        if (session == null) {
          session = await _open(total, metadata, mime, fields);
          arrived = 0;
          ask = false;
        }
        final end = arrived + pieceSize < total ? arrived + pieceSize : total;
        final reply = ask
            ? await _request('PUT', session, headers: {'Content-Range': 'bytes */$total'})
            : await _request('PUT', session,
                headers: {'Content-Range': 'bytes $arrived-${end - 1}/$total'},
                length: end - arrived,
                body: () => file.openRead(arrived, end),
                onSent: (n) => onProgress?.call(arrived + n, total));
        if (reply.status == 200 || reply.status == 201) return reply.json;
        if (reply.status == 308) {
          final next = _next(reply.range);
          if (next > arrived) {
            failures = 0;
          } else if (!ask) {
            throw const _Again('nothing_arrived');
          }
          arrived = next;
          ask = false;
          onProgress?.call(arrived, total);
          continue;
        }
        // The session is over; what it held is lost.
        if (reply.status == 404 || reply.status == 410) {
          session = null;
          throw const _Again('session_over');
        }
        throw errorFor(reply.status, reply.reason);
      } on FileSystemException {
        rethrow; // The phone's side: the file can't be read.
      } on CloudError {
        rethrow;
      } on NotSignedIn {
        rethrow;
      } on DriveNotAuthorized {
        rethrow;
      } catch (e) {
        failures++;
        AppLog.warn('upload.again', {
          'type': e is _Again ? e.why : e.runtimeType.toString(),
          'failures': failures,
          'arrived_mb': arrived ~/ (1024 * 1024),
        });
        if (failures >= triesInVain) throw const CloudError('network', '無法連上 Google 雲端硬碟，請確認網路後再試');
        ask = session != null;
        await pause(failures);
      }
    }
  }

  Future<Uri> _open(int total, Map<String, Object?> metadata, String mime, String fields) async {
    final body = utf8.encode(jsonEncode(metadata));
    final reply = await _request('POST', Uri.parse('$_endpoint?uploadType=resumable&fields=${Uri.encodeQueryComponent(fields)}'),
        headers: {
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': mime,
          'X-Upload-Content-Length': '$total',
        },
        length: body.length,
        body: () => Stream.value(body));
    final location = reply.location;
    if (reply.status != 200) throw errorFor(reply.status, reply.reason);
    if (location == null) throw const _Again('no_session');
    return Uri.parse(location);
  }

  /// The first byte Drive doesn't have: "bytes=0-999" means it has a thousand. No range: nothing.
  static int _next(String? range) {
    final last = RegExp(r'^(?:bytes=)?0-(\d+)$').firstMatch(range ?? '')?.group(1);
    return last == null ? 0 : int.parse(last) + 1;
  }

  /// One request on a connection of its own. Throws when a later try may do better.
  Future<_Reply> _request(String method, Uri uri,
      {required Map<String, String> headers,
      int length = 0,
      Stream<List<int>> Function()? body,
      void Function(int sent)? onSent}) async {
    final access = await token();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final stuck = Completer<_Reply>();
    Timer? watch;
    void alive(Duration limit) {
      watch?.cancel();
      watch = Timer(limit, () {
        if (!stuck.isCompleted) stuck.completeError(const _Again('stalled'));
      });
    }

    Future<_Reply> talk() async {
      final request = await client.openUrl(method, uri);
      // 308 is Drive's "go on", no redirect.
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $access');
      request.contentLength = length;
      if (body != null) {
        var sent = 0;
        await request.addStream(body().map((chunk) {
          alive(stall);
          onSent?.call(sent += chunk.length);
          return chunk;
        }));
      }
      alive(answer);
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      return _Reply(response.statusCode, response.headers.value(HttpHeaders.locationHeader),
          response.headers.value(HttpHeaders.rangeHeader), text);
    }

    try {
      alive(stall);
      final talking = talk()..ignore();
      final reply = await Future.any([talking, stuck.future]);
      if (reply.status == 401) {
        await tokenRefused(access);
        throw const _Again('token');
      }
      if (reply.status >= 500 || reply.status == 429 || reply.status == 403 && _busy.contains(reply.reason)) {
        throw _Again('status_${reply.status}');
      }
      return reply;
    } finally {
      watch?.cancel();
      client.close(force: true);
    }
  }

  static const _busy = {'rateLimitExceeded', 'userRateLimitExceeded', 'backendError', 'sharingRateLimitExceeded'};
}

class _Reply {
  _Reply(this.status, this.location, this.range, this.text);

  final int status;
  final String? location, range;
  final String text;

  Map<String, Object?> get json {
    try {
      if (jsonDecode(text) case final Map<dynamic, dynamic> m) return m.cast<String, Object?>();
    } on FormatException {
      // Nothing, or cut off.
    }
    return const {};
  }

  /// Drive's word for what went wrong.
  String? get reason {
    try {
      if (jsonDecode(text) case {'error': {'errors': [{'reason': final String r}, ...]}}) return r;
    } on FormatException {
      // Not from Drive itself.
    }
    return null;
  }
}

/// Worth another try.
class _Again implements Exception {
  const _Again(this.why);

  final String why;
}
