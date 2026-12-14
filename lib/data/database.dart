import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// The local database. Notes always live on the phone first; the cloud holds a copy when sync is on.
/// The file is files/db/notes.sqlite. Android auto-backup only backs up that folder
/// (android/app/src/main/res/xml/); pictures are too big for its 25 MB cap.

/// One note. What can change is in two parts, each with a version name (`rev`) of its own: the content
/// (title and body), and everything else (notebook, star, tags, reminder, trash, deleted). Starring a
/// note on one phone and rewriting it on another therefore don't collide.
///
/// `cloud…Rev` is the version the cloud had when the two last agreed: this phone has a change to
/// send when it differs from the phone's own, the cloud has news when it differs from the cloud's.
@DataClassName('NoteRow')
@TableIndex(name: 'notes_updated', columns: {#updatedAt})
class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get notebookId => text()();
  TextColumn get title => text()();

  /// The body as a Quill Delta (JSON). Files are embeds that name them (domain/note.dart).
  TextColumn get body => text()();

  /// Worked out whenever the body is written (Store), so that lists, search and clean-ups never
  /// parse a body: its plain text, the files it uses (MediaFile.encode), and whether it holds
  /// something this version can't read.
  TextColumn get bodyPlain => text()();
  TextColumn get media => text().withDefault(const Constant('[]'))();
  BoolColumn get unknown => boolean().withDefault(const Constant(false))();

  IntColumn get createdAt => integer()();

  /// When the content last changed; shown to the user.
  IntColumn get updatedAt => integer()();
  TextColumn get contentRev => text()();
  TextColumn get cloudContentRev => text().nullable()();

  BoolColumn get starred => boolean().withDefault(const Constant(false))();

  /// A JSON list of the tags' names.
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  IntColumn get remindAt => integer().nullable()();

  /// When it was put in the trash.
  IntColumn get trashedAt => integer().nullable()();

  /// Deleted for good. The row stays, emptied, so that another phone can't bring the note back.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get metaAt => integer()();
  TextColumn get metaRev => text()();
  TextColumn get cloudMetaRev => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('NotebookRow')
class Notebooks extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get starred => boolean().withDefault(const Constant(false))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get changedAt => integer()();
  TextColumn get rev => text()();
  TextColumn get cloudRev => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Unsaved writing, kept every few seconds so a killed app loses nothing. Never synced, never listed.
@DataClassName('DraftRow')
class Drafts extends Table {
  /// 'new:' + a random id for a new note, 'edit:' + the note id for editing an existing one.
  TextColumn get key => text()();
  TextColumn get noteId => text().nullable()();
  TextColumn get notebookId => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();

  /// The files the body uses, as in [Notes.media].
  TextColumn get media => text().withDefault(const Constant('[]'))();

  /// The version that was being edited (NoteInput.baseRev).
  TextColumn get baseRev => text().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Where each file of a note is: on the phone (`files/<folder>/<id>.<ext>`), in the user's Drive
/// (「全知筆記/圖片」 and so on), or both.
@DataClassName('MediaRow')
class Media extends Table {
  @override
  String get tableName => 'media';

  TextColumn get id => text()();

  /// MediaKind.code.
  TextColumn get kind => text()();
  TextColumn get ext => text()();
  BoolColumn get hasLocal => boolean().withDefault(const Constant(true))();
  TextColumn get cloudFileId => text().nullable()();
  TextColumn get cloudMd5 => text().nullable()();
  IntColumn get createdAt => integer()();

  /// A text that names the file went to the cloud, before the file itself did or not.
  BoolColumn get named => boolean().withDefault(const Constant(false))();

  /// Since when such a file, never uploaded, has no use here (Store.cleanupMedia).
  IntColumn get unusedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Notes, Notebooks, Drafts, Media, Settings])
class AppDb extends _$AppDb {
  AppDb(super.e);

  factory AppDb.open() => AppDb(driftDatabase(
        name: 'notes',
        native: DriftNativeOptions(databasePath: () async {
          final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'db'));
          await dir.create(recursive: true);
          return p.join(dir.path, 'notes.sqlite');
        }),
      ));

  @override
  int get schemaVersion => 1;
}
