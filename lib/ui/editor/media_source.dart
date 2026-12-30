import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/note.dart';
import '../../services/photo_album.dart';
import '../../services/sync_engine.dart';
import '../../state/providers.dart';

final mediaSourceProvider = Provider<MediaSource>((ref) => MediaSource.of(ref.watch(syncEngineProvider),
    keepScreenOn: (on) => ref.read(screenAwakeProvider).hold('video', on)));

/// Where the note body gets its files.
class MediaSource {
  const MediaSource(
      {required this.resolve,
      required this.onPhone,
      required this.progress,
      required this.whyNot,
      required this.playing,
      required this.keepScreenOn,
      required this.copyToAlbum});

  MediaSource.of(SyncEngine sync, {required this.keepScreenOn})
      : resolve = sync.resolve,
        onPhone = sync.onPhone,
        progress = sync.progress,
        whyNot = ((f) => (sync.notHad[f.id] ?? Fetched.unreachable).why),
        playing = ((id, on) => on ? sync.playing.add(id) : sync.playing.remove(id)),
        copyToAlbum = ((f) => const PhotoAlbum().save(() => sync.resolve(f), ext: f.ext, mime: f.mime));

  /// The file: on the phone, cached, or downloaded from the cloud. null when it can't be had ([whyNot]).
  final Future<File?> Function(MediaFile f) resolve;

  /// The file only when it needs no download.
  final Future<File?> Function(MediaFile f) onPhone;

  /// How much of a file's download has arrived (0–1); null while there is nothing to tell.
  final ValueListenable<double?> Function(String id) progress;

  /// What to show in place of a file that couldn't be had. It says what would help: "needs the network"
  /// sends somebody who is signed out looking in the wrong place.
  final String Function(MediaFile f) whyNot;

  /// Says that a file is being played (on) or no longer is: it stays on the phone meanwhile.
  final void Function(String id, bool on) playing;

  /// Keeps the screen from switching itself off while a video plays.
  final Future<void> Function(bool on) keepScreenOn;

  /// Puts a copy of the file into the phone's photo album.
  final Future<AlbumSave> Function(MediaFile f) copyToAlbum;

  /// The same, and what to tell the user about it ([saved]: when it went well).
  Future<String> saveToAlbum(MediaFile f, {String saved = '已存到手機相簿'}) async => switch (await copyToAlbum(f)) {
        AlbumSave.saved => saved,
        AlbumSave.notHad => whyNot(f),
        AlbumSave.noRoom => '手機的空間不足，沒有存到相簿',
        AlbumSave.failed => '沒有存到相簿，請再試一次',
      };
}
