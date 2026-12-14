import 'dart:math';

import 'package:all_know_note/core/time.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/domain/note_filter.dart';
import 'package:all_know_note/services/drive_store.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'fake_cloud.dart';
import 'phone.dart';

/// How many random runs: `--dart-define=RUNS=1000` for a long one.
const runs = int.fromEnvironment('RUNS', defaultValue: 40);
const seed = int.fromEnvironment('SEED', defaultValue: 1);

/// Two phones and one cloud, everything at random and overlapping: writing, editing, starring, trashing,
/// deleting, syncing, looking at pictures, clean-ups, days going by, the network failing, Android
/// clearing the cache. Nothing a person wrote or added may be lost or mixed up, and nothing may be left
/// behind that nobody will clear.
///
/// Every text written holds a mark of its own. A text may only disappear because a person, having seen
/// it, replaced or deleted it.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (var run = seed; run < seed + runs; run++) {
    test('run $run', () async {
      final r = Random(run);
      GoogleSignInPlatform.instance = FakeGoogle();
      var clock = DateTime.now();
      TimeRules.now = () => clock = clock.add(const Duration(milliseconds: 7));
      addTearDown(() => TimeRules.now = DateTime.now);
      final cloud = FakeCloud();
      final phones = [await Phone.create(cloud), await Phone.create(cloud)];
      for (final p in phones) {
        addTearDown(p.dispose);
        await p.sync.setNotesOn(true, media: true);
      }
      Future<void> hiccup() async {
        if (r.nextInt(3) == 0) await Future<void>.delayed(Duration(microseconds: r.nextInt(800)));
        if (r.nextInt(25) == 0) throw const CloudError('network', 'no');
      }

      cloud
        ..beforeList = hiccup
        ..beforeRead = hiccup
        ..beforeAnswer = ((_) => hiccup())
        ..beforeDownload = ((_) => hiccup())
        ..beforeUpload = ((_) => hiccup())
        ..beforeUploadAnswer = (_) => hiccup();

      final wanted = <String>{}; // marks that must be somewhere
      var marks = 0, files = 0;
      final contents = <String, String>{};

      Future<List<Object>> pieces(Phone p) async {
        final mark = 'm${marks++};';
        final out = <Object>[mark];
        for (var i = r.nextInt(3); i > 0; i--) {
          final n = files++;
          final f = MediaFile('00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}', MediaKind.image, 'jpg');
          contents[f.id] = 'picture $n';
          await p.put(f, 'picture $n');
          out.add({NoteBody.imageType: ImageRef(f.id, 1, 1).encode()});
        }
        return out;
      }

      String markOf(String text) => RegExp(r'm\d+;').firstMatch(text)!.group(0)!;

      Future<void> act(Phone p) async {
        final all = await p.notes();
        final pick = all.isEmpty ? null : all[r.nextInt(all.length)];
        switch (r.nextInt(14)) {
          case 0 || 1:
            final body = bodyOf(await pieces(p));
            await p.write('', body);
            wanted.add(markOf(NoteBody.plainText(body)));
          case 2 || 3 || 4 when pick != null:
            final had = await p.store.byId(pick.id);
            if (had == null) return;
            // The editor is open for a while, then saves over what it opened with.
            final body = bodyOf(await pieces(p));
            await Future<void>.delayed(Duration(microseconds: r.nextInt(3000)));
            await p.write('', body, had);
            wanted.add(markOf(NoteBody.plainText(body)));
            wanted.remove(markOf(NoteBody.plainText(had.body)));
          case 5 when pick != null:
            await p.store.starNote(pick.id, r.nextBool());
          case 6 when pick != null:
            await p.store.trashNotes([pick.id]);
          case 7:
            final trash = await p.notes(const NoteFilter(trashed: true));
            if (trash.isEmpty) return;
            final t = trash[r.nextInt(trash.length)];
            if (r.nextBool()) return p.store.restoreNotes([t.id]);
            await p.store.deleteForGood([t.id]);
            wanted.remove(markOf(t.snippet));
          case 8 when pick != null:
            final n = await p.store.byId(pick.id);
            for (final f in NoteBody.media(n?.body ?? NoteBody.empty)) {
              final got = await p.content(f);
              if (got != null) expect(got, contents[f.id]);
            }
          case 9:
            await p.store.cleanupMedia(onlyOld: true);
          case 10:
            await p.later(const Duration(days: 3));
          case 11:
            for (final f in cloud.files.values) {
              f.createdAt = f.createdAt.subtract(const Duration(days: 3));
            }
            clock = clock.add(const Duration(days: 1));
          case 12 when p.store.cacheDir.existsSync():
            p.store.cacheDir.deleteSync(recursive: true); // Android
          default:
            await p.sync.syncNow();
        }
      }

      for (var step = 0; step < 60; step++) {
        // One person per phone: their own actions follow each other, the rest overlaps.
        final i = r.nextInt(2), p = phones[i];
        final acts = [act(p), if (r.nextBool()) act(phones[1 - i]), if (r.nextInt(3) == 0) p.sync.syncNow()];
        await Future.wait(acts);
      }

      // Quiet again: both settle.
      cloud
        ..beforeList = null
        ..beforeRead = null
        ..beforeAnswer = null
        ..beforeDownload = null
        ..beforeUpload = null
        ..beforeUploadAnswer = null;
      for (var i = 0; i < 4; i++) {
        clock = clock.add(const Duration(days: 1));
        for (final p in phones) {
          await p.sync.whenIdle();
          await p.sync.syncNow();
          expect(p.sync.state, SyncState.ok);
        }
      }

      Future<Map<String, (String, bool)>> state(Phone p) async => {
            for (final t in [false, true])
              for (final n in await p.notes(NoteFilter(trashed: t)))
                n.id: (NoteBody.plainText((await p.store.byId(n.id))!.body), n.starred),
          };
      final one = await state(phones[0]), two = await state(phones[1]);
      expect(one, two, reason: 'both phones hold the same');
      final there = {for (final (text, _) in one.values) markOf(text)};
      expect(wanted.difference(there), isEmpty, reason: 'nothing written is lost');

      // Every picture still used can be had, and is the right one.
      for (final p in phones) {
        for (final f in (await p.store.mediaInUse()).values) {
          expect(await p.content(f), contents[f.id], reason: '${f.name} lost');
        }
      }

      // A fortnight later nothing is left: on the phones only text, in the cloud only what notes use.
      for (final f in cloud.files.values) {
        f.createdAt = f.createdAt.subtract(const Duration(days: 14));
      }
      for (var i = 0; i < 2; i++) {
        clock = clock.add(const Duration(days: 1));
        for (final p in phones) {
          await p.store.cleanupMedia();
          await p.later(const Duration(days: 8));
          await p.store.cleanupMedia();
          await p.sync.syncNow();
          expect(p.files, isEmpty);
        }
      }
      final used = (await phones[0].store.mediaInUse()).keys.toSet();
      final inCloud = {
        for (final e in cloud.files.entries)
          if (!e.value.appData && !cloud.trashed.contains(e.key)) e.value.name.split('.').first,
      };
      expect(inCloud, used);
    });
  }
}
