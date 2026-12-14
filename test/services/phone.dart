import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/data/database.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/services/auth_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:drift/native.dart';

import 'fake_cloud.dart';

class MemoryStorage implements AuthStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

/// The pieces of a body, as a Quill Delta.
String bodyOf(List<Object> inserts) => jsonEncode([for (final i in [...inserts, '\n']) {'insert': i}]);

String textBody(String text) => bodyOf([text]);

/// One simulated phone: its own database and folders, the shared fake cloud, a signed-in account.
class Phone {
  Phone._(this.store, this.auth, this.sync, this.dir);

  final Store store;
  final AuthService auth;
  final SyncEngine sync;
  final Directory dir;
  bool onWifi = true;

  /// What the sync said while it took long.
  final long = <String?>[];

  /// How often the sync told that notes changed.
  int told = 0;

  static Future<Phone> create(FakeCloud cloud,
      {String sub = 'u1', Duration limit = const Duration(seconds: 45)}) async {
    final dir = Directory.systemTemp.createTempSync('akn_phone_');
    final store = Store(AppDb(NativeDatabase.memory()),
        filesDir: Directory('${dir.path}/files'), cacheDir: Directory('${dir.path}/cache'));
    final auth = AuthService(MemoryStorage()..values['auth_user'] = jsonEncode({'sub': sub, 'email': '$sub@example.com'}));
    await auth.init();
    late final Phone phone;
    return phone = Phone._(
        store,
        auth,
        SyncEngine(
            store: store,
            auth: auth,
            cloud: ({required interactive}) => cloud,
            onWifi: () async => phone.onWifi,
            onNotesChanged: () async => phone.told++,
            onLongWork: (text) => phone.long.add(text),
            retryPause: Duration.zero,
            imageLimit: limit,
            fileLimit: limit),
        dir);
  }

  /// Every file on this phone (the database is in memory), by name.
  Set<String> get files => {
        for (final f in dir.listSync(recursive: true).whereType<File>()) f.path.substring(dir.path.length + 1),
      };

  /// The phone as it is [time] later: every file was last touched that much earlier.
  Future<void> later(Duration time) async {
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      try {
        await f.setLastModified((await f.lastModified()).subtract(time));
      } on FileSystemException {
        // A sync running meanwhile moved or deleted it.
      }
    }
    await store.db.customStatement('UPDATE media SET unused_at = unused_at - ${time.inMilliseconds}');
  }

  Future<Note> write(String title, [String body = NoteBody.empty, Note? over]) async => store.save(NoteInput(
      id: over?.id,
      notebookId: over?.notebookId ?? await store.defaultNotebook(),
      title: title,
      body: body,
      baseRev: over?.contentRev));

  /// Puts a file with [content] on the phone as the editor does.
  Future<MediaFile> put(MediaFile f, [String? content]) async {
    final file = store.mediaFile(f);
    await file.create(recursive: true);
    await file.writeAsString(content ?? 'content of ${f.name}');
    await store.addMedia(f);
    return f;
  }

  Future<List<NoteSummary>> notes([NoteFilter f = const NoteFilter()]) => store.watchNotes(f).first;

  Future<List<String>> titles() async => [for (final n in await notes()) n.heading]..sort();

  Future<String> text(String id) async => NoteBody.plainText((await store.byId(id))!.body);

  Future<String?> content(MediaFile f) async => (await sync.resolve(f))?.readAsString();

  Future<void> dispose() async {
    sync.dispose();
    await store.db.close();
    dir.deleteSync(recursive: true);
  }
}

