import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:all_know_note/services/drive_store.dart';
import 'package:all_know_note/services/resumable_upload.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every connection goes to a server of this test instead of Google.
class _ToLocal extends HttpOverrides {
  _ToLocal(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)
    ..connectionFactory = (uri, _, _) => Socket.startConnect(InternetAddress.loopbackIPv4, port);
}

/// Drive's side of a resumable upload, over real connections.
class _Drive {
  late HttpServer server;
  late int port;
  final sessions = <int, List<int>>{};
  final finished = <List<int>>[];
  final tokens = <String>[];
  Map<String, Object?>? metadata;
  int asked = 0, pieces = 0;

  /// What goes wrong with the next pieces, one each; null: nothing.
  final trouble = <Future<void> Function(HttpRequest r, List<int> got)?>[];

  /// Answers instead of the usual one, for the next requests of any kind.
  final refusals = <(int, String)>[];

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((r) => unawaited(_answer(r).catchError((Object _) {})));
  }

  static Future<void> cut(HttpRequest r) async =>
      (await r.response.detachSocket(writeHeaders: false)).destroy();

  Future<void> _say(HttpRequest r, int status, [Object? body, Map<String, String> headers = const {}]) async {
    r.response.statusCode = status;
    headers.forEach(r.response.headers.set);
    if (body != null) r.response.write(jsonEncode(body));
    await r.response.close();
  }

  Future<void> _answer(HttpRequest r) async {
    tokens.add(r.headers.value('authorization')!.substring(7));
    if (refusals.isNotEmpty) {
      await r.drain<void>();
      final (status, reason) = refusals.removeAt(0);
      return _say(r, status, {'error': {'errors': [{'reason': reason}]}});
    }
    if (r.method == 'POST') {
      metadata = (jsonDecode(await utf8.decodeStream(r)) as Map).cast();
      final id = sessions.length + 1;
      sessions[id] = [];
      return _say(r, 200, null, {'location': 'https://www.googleapis.com/session/$id'});
    }
    final got = sessions[int.parse(r.uri.pathSegments.last)];
    if (got == null) return _say(r, 404);
    final range = r.headers.value('content-range')!;
    final total = int.parse(range.split('/').last);
    if (range.startsWith('bytes */')) {
      asked++;
    } else {
      pieces++;
      expect(int.parse(RegExp(r'bytes (\d+)-').firstMatch(range)!.group(1)!), got.length,
          reason: 'goes on exactly where Drive is');
      final wrong = trouble.isEmpty ? null : trouble.removeAt(0);
      if (wrong != null) return wrong(r, got);
      await for (final chunk in r) {
        got.addAll(chunk);
      }
    }
    if (got.length < total) {
      return _say(r, 308, null, {if (got.isNotEmpty) 'range': 'bytes=0-${got.length - 1}'});
    }
    if (!finished.contains(got)) finished.add(got);
    return _say(r, 200, {'id': 'new', 'name': metadata!['name'], 'size': '$total'});
  }

  /// Takes [bytes] of a piece, then the connection is gone.
  Future<void> Function(HttpRequest r, List<int> got) after(int bytes) => (r, got) async {
        var n = 0;
        await for (final chunk in r) {
          got.addAll(chunk);
          if ((n += chunk.length) >= bytes) break;
        }
        await cut(r);
      };
}

void main() {
  late _Drive drive;
  late Directory dir;
  late File file;
  late List<int> content;
  var token = 't1';
  final pauses = <int>[];
  final progress = <(int, int)>[];
  const mb = 1024 * 1024;

  setUp(() async {
    drive = _Drive();
    await drive.start();
    dir = Directory.systemTemp.createTempSync('akn_upload_');
    final r = Random(1);
    content = List.generate(3 * mb + 123, (_) => r.nextInt(256));
    file = File('${dir.path}/f')..writeAsBytesSync(content);
    token = 't1';
    pauses.clear();
    progress.clear();
  });

  tearDown(() async {
    await drive.server.close(force: true);
    dir.deleteSync(recursive: true);
  });

  Future<Map<String, Object?>> send({Duration stall = const Duration(seconds: 5), int piece = mb, int tries = 12}) =>
      HttpOverrides.runWithHttpOverrides(
          () => ResumableUpload(
                token: () async => token,
                tokenRefused: (t) async => token = '${t}x',
                errorFor: (status, reason) => CloudError(reason ?? '$status', ''),
                stall: stall,
                answer: stall,
                pieceSize: piece,
                triesInVain: tries,
                pause: (n) async => pauses.add(n),
              ).send(file,
                  metadata: {'name': '檔案.akn', 'parents': ['folder']},
                  mime: 'application/octet-stream',
                  fields: 'id,name',
                  onProgress: (sent, total) => progress.add((sent, total))),
          _ToLocal(drive.port));

  void arrivedOnce() {
    expect(drive.finished, hasLength(1));
    expect(drive.finished.single, content);
  }

  test('goes up in pieces, whole and under its name, and tells how far it is', () async {
    expect((await send())['id'], 'new');
    arrivedOnce();
    expect(drive.pieces, 4);
    expect(drive.metadata, {'name': '檔案.akn', 'parents': ['folder']});
    expect(progress.last, (content.length, content.length));
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i].$1, greaterThanOrEqualTo(progress[i - 1].$1));
    }
    expect(pauses, isEmpty);
  });

  test('a connection lost in the middle: asks what arrived, and sends only the rest', () async {
    drive.trouble.addAll([null, drive.after(300000)]);
    await send();
    arrivedOnce();
    expect(drive.asked, 1);
    expect(drive.sessions, hasLength(1));
  });

  test('lost over and over, but further each time: never gives up', () async {
    drive.trouble.addAll([for (var i = 0; i < 30; i++) drive.after(60000)]);
    await send(piece: 4 * mb);
    arrivedOnce();
    expect(drive.asked, greaterThan(12));
    expect(pauses.toSet(), {1}, reason: 'each bit of progress starts the count anew');
  });

  test('a connection that stands still is given up, and the upload goes on over another', () async {
    final never = Completer<void>();
    addTearDown(never.complete);
    drive.trouble.add((r, got) => never.future);
    await send(stall: const Duration(milliseconds: 300), piece: 4 * mb);
    arrivedOnce();
    expect(drive.asked, 1);
  });

  test('the last answer lost: the file is there once, not twice', () async {
    drive.trouble.add((r, got) async {
      await for (final chunk in r) {
        got.addAll(chunk);
      }
      await _Drive.cut(r);
    });
    await send(piece: 4 * mb);
    arrivedOnce();
    expect((drive.pieces, drive.asked, drive.sessions.length), (1, 1, 1));
  });

  test('a token that ran out on the way is replaced', () async {
    drive.trouble.add((r, got) async {
      await for (final chunk in r) {
        got.addAll(chunk);
      }
      drive.refusals.add((401, 'authError'));
      await _Drive.cut(r);
    });
    await send();
    arrivedOnce();
    expect(drive.tokens.toSet(), {'t1', 't1x'});
  });

  test('Drive is busy: tried again', () async {
    drive.refusals.addAll([(503, 'backendError'), (403, 'userRateLimitExceeded'), (429, 'x')]);
    await send();
    arrivedOnce();
    expect(pauses, [1, 2, 3]);
  });

  test('a session that is over starts anew', () async {
    drive.trouble.addAll([
      null,
      (r, got) async {
        await r.drain<void>();
        drive.sessions[1] = [1]; // Nobody asks for it any more.
        r.response.statusCode = 410;
        await r.response.close();
      }
    ]);
    await send();
    arrivedOnce();
    expect(drive.sessions, hasLength(2));
  });

  test('no room in the Drive is said at once', () async {
    drive.refusals.add((403, 'storageQuotaExceeded'));
    await expectLater(send(), throwsA(isA<CloudError>().having((e) => e.kind, 'kind', 'storageQuotaExceeded')));
    expect(pauses, isEmpty);
  });

  test('without any network it ends, and says so', () async {
    await drive.server.close(force: true);
    for (final tries in [12, 24]) {
      pauses.clear();
      await expectLater(send(tries: tries), throwsA(isA<CloudError>().having((e) => e.kind, 'kind', 'network')));
      expect(pauses, hasLength(tries - 1));
    }
  });

  test('a file that can\'t be read is no matter of the network', () async {
    drive.trouble.add(drive.after(1000));
    final sending = expectLater(send(piece: 4 * mb), throwsA(isA<FileSystemException>()));
    while (drive.pieces == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    file.deleteSync();
    await sending;
  });
}
