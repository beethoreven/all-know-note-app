import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/drive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';

class _SignedIn implements AuthStorage {
  @override
  Future<String?> read(String key) async =>
      key == 'auth_user' ? jsonEncode({'sub': 'u1', 'email': 'u1@example.com', 'name': null, 'photo': null}) : null;

  @override
  Future<void> write(String key, String? value) async {}
}

/// Every connection goes to a server of this test instead of Google.
class _ToLocal extends HttpOverrides {
  _ToLocal(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)
    ..connectionFactory = (uri, _, _) => Socket.startConnect(InternetAddress.loopbackIPv4, port);
}

void main() {
  late HttpServer server;
  late GoogleDriveStore drive;

  /// The requests that arrived.
  final asked = <HttpRequest>[];

  /// The phone's end of the connection each request came on.
  final ports = <int>[];

  /// Completes once the phone closed the request that never got an answer.
  var hungUp = Completer<void>();

  /// What was sent to change a file.
  final changes = <Object?>[];

  /// What Drive has, by id, as it would answer with every field.
  const files = {
    'old': {'id': 'old', 'name': 'a.jpg', 'size': '3', 'md5Checksum': 'abc', 'trashed': true},
    'kept': {'id': 'kept', 'name': 'a.jpg', 'size': '3', 'md5Checksum': 'abc', 'trashed': false},
    'trashed': {'id': 'trashed', 'name': 'b.jpg', 'size': '3', 'md5Checksum': 'def', 'trashed': true},
  };

  setUp(() async {
    GoogleSignInPlatform.instance = FakeGoogle();
    final auth = AuthService(_SignedIn());
    await auth.init();
    drive = GoogleDriveStore(auth, interactive: false);
    asked.clear();
    changes.clear();
    ports.clear();
    hungUp = Completer<void>();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked.add(request);
      ports.add(request.connectionInfo!.remotePort);
      if (request.uri.pathSegments.last == 'hang') {
        // Never answers; says when the phone has hung up.
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.listen(null, onError: (Object _) {}, onDone: () {
          if (!hungUp.isCompleted) hungUp.complete();
          socket.destroy();
        });
        return;
      }
      if (request.uri.pathSegments.last == 'needs-new-token' &&
          request.headers.value(HttpHeaders.authorizationHeader) == 'Bearer drive') {
        // The first token has expired.
        request.response
          ..statusCode = 401
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'error': {
              'code': 401,
              'message': 'x',
              'errors': [
                {'reason': 'authError'}
              ]
            }
          }));
        return request.response.close();
      }
      if (request.method == 'PATCH') changes.add(jsonDecode(await utf8.decodeStream(request)));
      final response = request.response..headers.contentType = ContentType.json;
      if (request.uri.path == '/upload/drive/v3/files') {
        response.headers.set(HttpHeaders.locationHeader, 'https://www.googleapis.com/session');
        return response.close();
      }
      if (request.uri.path == '/session') {
        // It has everything, but what it says about the file gets lost.
        await request.drain<void>();
        return response.close();
      }
      if (request.uri.path == '/drive/v3/files') {
        // Every file of that name, whatever the question says about the trash.
        final name = RegExp(r"name = '([^']*)'").firstMatch(request.uri.queryParameters['q']!)!.group(1);
        response.write(jsonEncode({
          'files': [for (final f in files.values) if (f['name'] == name) f]
        }));
        return response.close();
      }
      if (request.uri.queryParameters['alt'] == 'media') {
        response
          ..headers.contentType = ContentType.binary
          ..add([1, 2, 3]);
        return response.close();
      }
      final id = request.uri.pathSegments.last;
      final file = files[id == 'needs-new-token' ? 'kept' : id];
      if (file == null) {
        final status = id == 'broken' ? 500 : 404;
        response
          ..statusCode = status
          ..write(jsonEncode({
            'error': {
              'code': status,
              'message': 'x',
              'errors': [
                {'reason': 'x'}
              ]
            }
          }));
      } else {
        // Like Drive: only the fields that were asked for.
        final wanted = request.uri.queryParameters['fields']!.split(',');
        response.write(jsonEncode({
          for (final e in file.entries)
            if (wanted.contains(e.key)) e.key: e.value
        }));
      }
      await response.close();
    });
  });

  tearDown(() => server.close(force: true));

  Future<T> local<T>(Future<T> Function() body) => HttpOverrides.runWithHttpOverrides(body, _ToLocal(server.port));

  // What decides whether the phone's only copy of an image may be deleted (SyncEngine._cloudCopy).
  test('a file\'s metadata says whether it is in the trash, and its MD5', () async {
    final kept = (await local(() => drive.metadata('kept')))!;
    expect((kept.trashed, kept.md5), (false, 'abc'));
    final trashed = (await local(() => drive.metadata('trashed')))!;
    expect((trashed.trashed, trashed.md5), (true, 'def'));
    expect(asked.map((r) => r.method).toSet(), {'GET'});
  });

  test('one pass asks for its token once and keeps its connection; an expired token is replaced once', () async {
    final google = _CountingGoogle();
    GoogleSignInPlatform.instance = google;
    for (final id in ['kept', 'trashed', 'old']) {
      await local(() => drive.metadata(id));
    }
    expect(google.asked, 1);
    expect(ports.toSet(), hasLength(1), reason: 'no new handshake per request');

    expect((await local(() => drive.metadata('needs-new-token')))!.id, 'kept');
    expect(google.cleared, ['drive']);
    expect(google.asked, 2);
    await local(() => drive.metadata('kept'));
    expect(google.asked, 2, reason: 'the new token is kept too');
    expect(asked.last.headers.value(HttpHeaders.authorizationHeader), 'Bearer drive-2');
  });

  test('a request given up on is stopped, not left to arrive later; the next one opens a new connection', () async {
    drive.requestTimeout = const Duration(milliseconds: 300);
    await local(() => drive.metadata('kept'));
    await expectLater(local(() => drive.metadata('hang')), throwsA(isA<CloudError>()));
    await hungUp.future.timeout(const Duration(seconds: 5));
    await local(() => drive.metadata('kept'));
    expect(ports.last, isNot(ports.first));
  });

  test('a file Drive doesn\'t have is null; an error is an error, not "doesn\'t have"', () async {
    expect(await local(() => drive.metadata('never-there')), isNull);
    await expectLater(local(() => drive.metadata('broken')), throwsA(isA<CloudError>()));
  });

  test('a file is looked for by its name alone, wherever it is, but not in the trash', () async {
    final found = await local(() => drive.findByName('a.jpg'));
    expect(found!.id, 'kept');
    expect(asked.single.uri.queryParameters['q'], "name = 'a.jpg' and trashed = false");
    expect(await local(() => drive.findByName('b.jpg')), isNull, reason: 'only one in the trash');
    expect(await local(() => drive.findByName('never-there.jpg')), isNull);
  });

  test('no room on the phone for a download is the phone\'s error, not the network\'s', () async {
    final dir = Directory.systemTemp.createTempSync('akn_drive_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final whole = File('${dir.path}/a.jpg');
    await local(() => drive.downloadToFile('kept', whole));
    expect(await whole.readAsBytes(), [1, 2, 3]);
    // A folder that isn't there: the file can't be written, as on a full phone.
    await expectLater(local(() => drive.downloadToFile('kept', File('${dir.path}/none/a.jpg'))),
        throwsA(isA<FileSystemException>()));
    // The phone's own error ends that request alone; the next one goes through.
    expect((await local(() => drive.metadata('kept')))!.id, 'kept');
  });

  test('requests at the same time share the connections and the token', () async {
    final google = _CountingGoogle();
    GoogleSignInPlatform.instance = google;
    final found = await local(() => Future.wait([for (final id in ['kept', 'trashed', 'old', 'kept']) drive.metadata(id)]));
    expect([for (final f in found) f!.id], ['kept', 'trashed', 'old', 'kept']);
    expect(google.asked, 1);
  });

  test('into the trash with a mark on the file, and out of it without', () async {
    await local(() => drive.setTrashed('kept', true));
    await local(() => drive.setTrashed('kept', false));
    expect(changes, [
      {'trashed': true, 'appProperties': {'akn_cleared': '1'}},
      {'trashed': false, 'appProperties': {'akn_cleared': null}},
    ]);
    await local(() => drive.setTrashed('never-there', true));
  });

  test('a large file that arrived without the answer arriving is found, not sent again', () async {
    final dir = Directory.systemTemp.createTempSync('akn_drive_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/a.jpg')..writeAsBytesSync(List.filled(6 * 1024 * 1024, 7));
    expect((await local(() => drive.upload('folder', 'a.jpg', file, 'image/jpeg'))).id, 'kept');
    expect([for (final r in asked) r.method], ['POST', 'PUT', 'GET']);
  });

  test('an unreachable Drive is an error too', () async {
    final port = server.port;
    await server.close(force: true);
    await expectLater(
        HttpOverrides.runWithHttpOverrides(() => drive.metadata('kept'), _ToLocal(port)),
        throwsA(isA<CloudError>().having((e) => e.kind, 'kind', 'network')));
  });
}

/// Counts the access tokens asked for; after one is cleared, the system hands out another.
class _CountingGoogle extends FakeGoogle {
  int asked = 0;
  final cleared = <String>[];

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
      ClientAuthorizationTokensForScopesParameters params) async {
    asked++;
    return ClientAuthorizationTokenData(accessToken: cleared.isEmpty ? 'drive' : 'drive-${cleared.length + 1}');
  }

  @override
  Future<void> clearAuthorizationToken(ClearAuthorizationTokenParams params) async => cleared.add(params.accessToken);
}
