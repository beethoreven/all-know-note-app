import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/services/api_client.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/daily_check.dart';
import 'package:all_know_note/services/font_licenses.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemoryStorage implements AuthStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

/// Every check uses one of the day's checks; the app says how many are left, so repeated
/// 「已是最新」 answers are visibly new and the last ones aren't spent unawares.
void main() {
  late Store store;
  late Directory images;
  late int left;

  /// What the server says about the font list in its next answers.
  late Map<String, Object?> fontsAnswer;

  /// The newest release the server reports (null: it doesn't know), and its minimum version.
  String? latestAnswer;
  late String minAnswer;

  /// How many next requests the server answers 503 (just woken up, data not loaded yet); and all requests.
  var notReady = 0, asked = 0;

  /// How many next requests get no answer at all.
  var lost = 0;

  /// What maybeRun waits before asking again.
  var wait = Duration.zero;

  /// The server's clock in its answers (null: not sent, as by an older server).
  DateTime? serverTime;

  setUp(() {
    images = Directory.systemTemp.createTempSync('akn_check_');
    store = Store(AppDb(NativeDatabase.memory()), filesDir: images);
    left = 3;
    fontsAnswer = {'status': 'none'};
    latestAnswer = '1.0.0';
    minAnswer = '0.1.0';
    notReady = 0;
    asked = 0;
    lost = 0;
    wait = Duration.zero;
    serverTime = null;
  });

  tearDown(() async {
    TimeRules.now = DateTime.now;
    await store.db.close();
    images.deleteSync(recursive: true);
  });

  Future<DailyCheckService> service() async {
    final storage = _MemoryStorage()
      ..values['auth_user'] = jsonEncode({'sub': 'u1', 'email': 'me@example.com', 'name': '小明', 'photo': null})
      ..values['auth_app_token'] = 'akn1.a.b'
      ..values['auth_app_token_exp'] =
          '${DateTime.now().toUtc().add(const Duration(days: 100)).millisecondsSinceEpoch ~/ 1000}';
    final auth = AuthService(storage);
    await auth.init();
    // Like the server: each check takes one; with none left it answers 429.
    final api = ApiClient(
      baseUrl: 'https://backend.test/all-know-note',
      client: MockClient((req) async {
        asked++;
        if (lost > 0) {
          lost--;
          throw const SocketException('no answer'); // a server still starting up, past the request's time
        }
        if (notReady > 0) {
          notReady--;
          return http.Response.bytes(utf8.encode(jsonEncode({'code': 'not_ready', 'error': '暫時無法檢查，請稍後再試'})), 503);
        }
        if (left == 0) {
          return http.Response.bytes(utf8.encode(jsonEncode({'code': 'daily_limit', 'error': '今天的檢查次數已經用完，明天會自動恢復'})), 429);
        }
        left--;
        // As bytes: the font list has Chinese in it, and the server answers in UTF-8.
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'min_app_version': minAnswer,
              'force_update': DailyCheckService.compareVersions('1.0.0', minAnswer) < 0,
              'latest_version': latestAnswer,
              'force_reason': '',
              'update_url': '',
              'announcement': '',
              'checks_left': left,
              'fonts': fontsAnswer,
              // As the backend writes it (Python's isoformat).
              if (serverTime != null) 'server_time': serverTime!.toUtc().toIso8601String().replaceFirst('Z', '+00:00'),
            })),
            200);
      }),
    )..auth = auth;
    return DailyCheckService(
        store: store, auth: auth, api: api, appVersion: () => '1.0.0', coldStartWait: wait);
  }

  test('each check says how many checks are left today', () async {
    final check = await service();
    expect(await check.run(), 'App 已是最新版，字體清單已是最新（今天還可以檢查 2 次）');
    expect(await check.checksLeftToday(), 2);
    expect(await check.run(), 'App 已是最新版，字體清單已是最新（今天還可以檢查 1 次）');
    expect(await check.run(), 'App 已是最新版，字體清單已是最新（今天還可以檢查 0 次）');
    expect(await check.run(), '今天的檢查次數已經用完，明天會自動恢復');
    expect(await check.checksLeftToday(), 0);
  });

  test('a newer release is said in the check, and once on opening the app', () async {
    final check = await service();
    left = 10;
    latestAnswer = '1.0.0';
    expect(await check.run(), startsWith('App 已是最新版'));
    expect(await check.takeNewVersion(), isNull);

    latestAnswer = '1.2.0';
    expect(await check.run(), startsWith('有新版本 1.2.0 可以下載，字體清單已是最新'));
    expect(await check.takeNewVersion(), '1.2.0');
    expect(await check.takeNewVersion(), isNull, reason: 'told once');

    latestAnswer = null; // the server doesn't know right now: what was known stays
    expect(await check.run(), startsWith('有新版本 1.2.0'));

    latestAnswer = '1.3.0';
    await check.run();
    expect(await check.takeNewVersion(), '1.3.0', reason: 'a newer one is told again');

    latestAnswer = 'v1.4';
    await check.run();
    expect(await store.getSetting(CheckKeys.latestVersion), '1.3.0', reason: 'not a version: ignored');
  });

  test('a server just woken up: asked again shortly, and only a lasting failure counts against the day', () async {
    final check = await service();
    left = 10;
    notReady = 1; // the first request wakes it up; the data is loaded by the next
    await check.maybeRun();
    expect(asked, 2);
    expect(await store.getSetting(CheckKeys.lastOkDay), '${TimeRules.today()}');
    expect(await store.getSetting(CheckKeys.failCount), isNull, reason: 'not ready uses no retry');

    await store.setSetting(CheckKeys.lastOkDay, null);
    asked = 0;
    notReady = 99;
    await check.maybeRun();
    expect(asked, 3, reason: 'two quick retries, then it waits for a later launch');
    expect(await store.getSetting(CheckKeys.failCount), '1', reason: 'one failure, not one per attempt');
    expect(await store.getSetting(CheckKeys.lastOkDay), isNull);
  });

  test('no answer from a server still starting up is asked again shortly too', () async {
    final check = await service();
    left = 10;
    lost = 1;
    await check.maybeRun();
    expect(asked, 2);
    expect(await store.getSetting(CheckKeys.lastOkDay), '${TimeRules.today()}');
    expect(await store.getSetting(CheckKeys.failCount), isNull);
  });

  test('returning to the app while a check waits joins it: one failure, not two', () async {
    wait = const Duration(milliseconds: 50);
    final check = await service();
    left = 10;
    notReady = 99;
    final first = check.maybeRun();
    // Back in the app while the first waits to ask again.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final second = check.maybeRun();
    await Future.wait([first, second]);
    expect(asked, 3);
    expect(await store.getSetting(CheckKeys.failCount), '1');
  });

  test('the newest release not known yet: never「已是最新版」, and asked once more shortly', () async {
    final check = await service();
    left = 10;
    latestAnswer = null;
    expect(await check.run(), startsWith('暫時無法確認有沒有新版本'));
    asked = 0;
    await store.setSetting(CheckKeys.lastOkDay, null);
    await check.maybeRun();
    expect(asked, 2, reason: 'the server fetches it in the background after the first request');
    asked = 0;
    await check.maybeRun();
    expect(asked, 0, reason: 'once a day');
  });

  test('while a forced update shows, no separate new-version notice', () async {
    final check = await service();
    left = 10;
    latestAnswer = '2.0.0';
    minAnswer = '2.0.0';
    await check.run();
    expect(await check.forceUpdate(), isNotNull);
    expect(await check.takeNewVersion(), isNull);
  });

  test("yesterday's count says nothing today", () async {
    final check = await service();
    await check.run();
    await store.setSetting(CheckKeys.checksLeftDay, '2000-01-01');
    expect(await check.checksLeftToday(), isNull);
  });

  test('the licence page follows the font list on the phone: a newly listed font is credited at once', () async {
    const source = '來源：數位發展部，CNS11643中文標準交換碼全字庫網站，https://www.cns11643.gov.tw';
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    // As registered at start-up (main.dart).
    LicenseRegistry.addLicense(() => fontLicenses(() => DailyCheckService.storedFonts(store)));
    Future<List<LicenseEntry>> fontEntries() => LicenseRegistry.licenses.where((e) => e is FontLicenseEntry).toList();
    expect(await fontEntries(), isEmpty, reason: 'no font list on the phone yet');

    fontsAnswer = {
      'status': 'updated',
      'version': '20261124000000',
      'content': {
        'fonts': [
          {'id': 1, 'name': '全字庫正楷體', 'sort': 1, 'licensed': true, 'attribution': source},
          {'id': 2, 'name': '不需要說明的字體', 'sort': 2, 'licensed': true},
        ],
      },
    };
    final check = await service();
    expect(await check.run(), contains('已更新字體清單'));
    final entries = await fontEntries();
    expect(entries.single.packages, ['全字庫正楷體']);
    expect(entries.single.paragraphs.single.text, source);
  });

  test('the update link only opens our own release page or website', () {
    expect(UpdateLinks.allowed('https://github.com/beethoreven/all-know-note-app/releases/latest'), isTrue);
    expect(UpdateLinks.allowed('https://all-know-note.github.io/'), isTrue);
    expect(UpdateLinks.allowed('https://ALL-KNOW-NOTE.github.io/download'), isTrue);
    for (final bad in [
      'http://all-know-note.github.io/',
      'https://github.com/someone-else/all-know-note-app/releases',
      'https://github.com/beethoreven/all-know-note-app-evil/releases',
      'https://github.com/beethoreven/all-know-note-app/issues/1',
      'https://github.com/beethoreven/all-know-note-app/releases/../issues/1',
      'https://github.com.evil.example/beethoreven/all-know-note-app/',
      'https://all-know-note.github.io.evil.example/',
      'https://user@all-know-note.github.io/',
      'https://all-know-note.github.io:8443/',
      'https://example.com/app.apk',
      '',
      'not a url',
    ]) {
      expect(UpdateLinks.allowed(bad), isFalse, reason: bad);
      expect(UpdateLinks.target(bad), UpdateLinks.website, reason: bad);
    }
    expect(UpdateLinks.target(' https://github.com/beethoreven/all-know-note-app/releases/latest '),
        'https://github.com/beethoreven/all-know-note-app/releases/latest');
  });

  test('while blocked by a forced update, checks on opening or returning are spaced out and leave some for the button',
      () async {
    final check = await service();
    left = 10;
    minAnswer = '9.0.0';
    await check.maybeRun();
    expect(await check.forceUpdate(), isNotNull);
    expect(asked, 1);
    // Back from 「前往更新」 a minute later, and again: no check each time.
    await check.maybeRun();
    await check.maybeRun();
    expect(asked, 1);

    // Hours later: checked again (the minimum may have been lowered meanwhile).
    Future<void> hoursLater() =>
        store.setSetting(CheckKeys.lastAt, '${DateTime.now().subtract(const Duration(hours: 3)).millisecondsSinceEpoch}');
    await hoursLater();
    await check.maybeRun();
    expect(asked, 2);

    // Only a couple of the day's checks left: those are for 「重新檢查」.
    await store.setSetting(CheckKeys.checksLeft, '2');
    await store.setSetting(CheckKeys.checksLeftDay, '${TimeRules.today()}');
    await hoursLater();
    await check.maybeRun();
    expect(asked, 2);
    await check.run();
    expect(asked, 3);
  });

  group('the trash empties by the server\'s clock, not only this phone\'s', () {
    final real = DateTime.utc(2026, 12, 1, 4);

    Future<String> trashedOnAnotherPhone() async {
      TimeRules.now = () => real;
      final n = await store.save(NoteInput(notebookId: await store.defaultNotebook(), title: '剛丟的', body: NoteBody.empty));
      await store.trashNotes([n.id]);
      await store.setSetting('sync_notes', '1');
      return n.id;
    }

    test('a phone whose clock is a month fast keeps what another phone just put in the trash', () async {
      final id = await trashedOnAnotherPhone();
      final check = await service();
      left = 10;
      TimeRules.now = () => real.add(const Duration(days: 31));
      serverTime = real;
      await check.run();
      await store.emptyOldTrash();
      expect(await store.byId(id), isNotNull, reason: 'it has really been in the trash for a moment, not a month');

      // A real month later the server says so too.
      TimeRules.now = () => real.add(const Duration(days: 61, minutes: 1));
      serverTime = real.add(const Duration(days: 30, minutes: 1));
      await check.run();
      await store.emptyOldTrash();
      expect(await store.byId(id), isNull);
    });

    test('the clock set forward since the last check: only what the server last vouched for goes', () async {
      final id = await trashedOnAnotherPhone();
      final check = await service();
      left = 10;
      serverTime = real;
      await check.run();
      // The app starts after the clock was moved a month on; the start's clean-up comes before that day's check.
      TimeRules.now = () => real.add(const Duration(days: 31));
      await store.emptyOldTrash();
      expect(await store.byId(id), isNotNull);
    });

    test('a server whose clock runs ahead empties nothing early: it can only hold the emptying back', () async {
      final id = await trashedOnAnotherPhone();
      final check = await service();
      left = 10;
      serverTime = real.add(const Duration(days: 31));
      await check.run();
      await store.emptyOldTrash();
      expect(await store.byId(id), isNotNull);
    });

    test('an answer without the server\'s time keeps the last one known', () async {
      final id = await trashedOnAnotherPhone();
      final check = await service();
      left = 10;
      TimeRules.now = () => real.add(const Duration(days: 31));
      serverTime = real;
      await check.run();
      serverTime = null;
      await check.run();
      await store.emptyOldTrash();
      expect(await store.byId(id), isNotNull);
    });
  });
}
