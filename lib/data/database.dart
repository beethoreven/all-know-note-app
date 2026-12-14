import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// The local database. Notes always live on the phone first; the cloud holds a copy when sync is on.
///
/// - A note has a UUID and a last-modified stamp; deleting marks it (a tombstone) so a later
///   sync can't bring it back from another phone.
/// - The file is files/db/note.sqlite. Android auto-backup only backs up that folder
///   (android/app/src/main/res/xml/); images are too big for its 25 MB cap.

/// One note. At most one live (not deleted) note per day: a partial unique index enforces it.
@DataClassName('NoteRow')
class Notes extends Table {
  TextColumn get id => text()();

  /// The day it belongs to, 2026-11-10 (Taiwan calendar day).
  TextColumn get day => text()();
  TextColumn get title => text()();

  /// The body as a Quill Delta (JSON). Images and videos are embeds that name a file in
  /// files/images/ or files/videos/.
  TextColumn get body => text()();

  /// The body's plain text, kept for search so search never parses JSON.
  TextColumn get bodyPlain => text()();

  /// Mood.code, or null when none is chosen.
  TextColumn get mood => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// Changed since the last upload.
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Unsaved writing, kept every few seconds so a killed app loses nothing.
/// Never synced, never shown on the calendar.
@DataClassName('DraftRow')
class Drafts extends Table {
  /// 'new:2026-11-10' for a new note, 'edit:' + the note id for editing an existing one.
  TextColumn get key => text()();
  TextColumn get noteId => text().nullable()();
  TextColumn get day => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();

  /// Mood.code, or null when none is chosen.
  TextColumn get mood => text().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Where each note image or video is: the file on the phone (`files/images/<id>.jpg`,
/// `files/videos/<id>.mp4`), a copy in the user's Drive folder (「全知筆記/圖片」, 「全知筆記/影片」), or
/// both. With 「圖片與影片存到雲端」 on, the phone's copy is deleted once the cloud copy's MD5 matches;
/// showing it later downloads it to the cache.
@DataClassName('MediaRow')
class Media extends Table {
  @override
  String get tableName => 'media';

  TextColumn get id => text()();

  /// 'image' or 'video' (MediaKind.code).
  TextColumn get kind => text().withDefault(const Constant('image'))();
  BoolColumn get hasLocal => boolean().withDefault(const Constant(true))();
  TextColumn get cloudFileId => text().nullable()();

  /// What the cloud reported when the file went up, null when it reported nothing. ★ Nothing is decided
  /// by it: the cloud is asked again before a phone's copy is deleted (SyncEngine._cloudCopy).
  TextColumn get cloudMd5 => text().nullable()();
  IntColumn get createdAt => integer()();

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

@DriftDatabase(tables: [Notes, Drafts, Settings, Media])
class AppDb extends _$AppDb {
  AppDb(super.e);

  factory AppDb.open() => AppDb(driftDatabase(
        name: 'note',
        native: DriftNativeOptions(databasePath: () async {
          final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'db'));
          await dir.create(recursive: true);
          return p.join(dir.path, 'note.sqlite');
        }),
      ));

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          // One live note per day. Deleted ones stay as tombstones and don't count.
          await customStatement('CREATE UNIQUE INDEX notes_one_per_day ON notes (day) WHERE deleted = 0');
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Version 2 (cloud) added the table of image files. Existing image files get rows on
            // first use (Store.recordLocalFiles), so nothing written by version 1 is lost.
            await m.createTable(media);
          } else if (from < 3) {
            // Version 3 (videos): the table of image files also holds videos, so it is renamed
            // from `images` and gets a kind; every existing row is an image.
            await m.renameTable(media, 'images');
            await m.addColumn(media, media.kind);
          }
          if (from < 3) {
            // The cloud switch covers videos too; its setting follows the new name.
            await customStatement("UPDATE settings SET key = 'sync_media' WHERE key = 'sync_images'");
          }
          if (from < 4) {
            // Version 4 (moods): existing notes and drafts have none.
            await m.addColumn(notes, notes.mood);
            await m.addColumn(drafts, drafts.mood);
          }
          if (from < 5) {
            // Version 5 changes no table. An older app may have downloaded a note that has a mood
            // and stored it without one, as up to date as the cloud copy; app 2.0.0 shipped schema 4
            // without this. The next sync downloads every such note once more (SyncKeys.refetchNotes).
            await customStatement(
                "INSERT INTO settings (key, value) VALUES ('sync_refetch_notes', '1') ON CONFLICT (key) DO NOTHING");
          }
        },
      );
}
