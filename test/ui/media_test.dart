import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:all_know_note/app.dart';
import 'package:all_know_note/data/store.dart';
import 'package:all_know_note/domain/note.dart';
import 'package:all_know_note/services/cache_leftovers.dart';
import 'package:all_know_note/services/image_service.dart';
import 'package:all_know_note/services/sync_engine.dart';
import 'package:all_know_note/services/video_service.dart';
import 'package:all_know_note/state/providers.dart';
import 'package:all_know_note/ui/editor/toolbar.dart';
import 'package:all_know_note/ui/editor/video_player_page.dart';
import 'package:all_know_note/ui/editor/video_trim_page.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../fake_video_player.dart';
import '../services/fake_pictures.dart';
import '../services/fake_video.dart';
import 'helpers.dart';

void main() {
  setUpUi();

  appTest('several pictures at once: asked once how to keep them, put where the cursor is in the order chosen', (tester) async {
    final phone = FlutterImageCompressPlatform.instance;
    FlutterImageCompressPlatform.instance = FakeCompress();
    addTearDown(() => FlutterImageCompressPlatform.instance = phone);
    final cache = Directory('${dir.path}/picker');
    final paths = (await tester.runAsync(() async => [
          for (final width in [40, 50, 60])
            (File('${cache.path}/3f2b8c1e-9a4d-4c7b-8e21-0d5f6a7b8c$width/IMG.png')
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(await pngOf(width, 30)))
                .path,
        ]))!;
    final store = await pumpApp(tester, overrides: [
      imageServiceProvider.overrideWith((ref) => ImageService(ref.watch(storeProvider),
          picker: FakePicker(paths), leftovers: CacheLeftovers(() async => cache, () async => Directory('${dir.path}/support')))),
    ]);
    await tap(tester, find.byTooltip('新增筆記'));
    final body = tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    body.replaceText(0, 0, '前XX後', const TextSelection(baseOffset: 1, extentOffset: 3));
    await tester.pump();
    final button = find.byIcon(Icons.image_outlined);
    await tester.scrollUntilVisible(button, 120,
        scrollable: find.descendant(of: find.byType(NoteToolbar), matching: find.byType(Scrollable)));
    await tester.ensureVisible(button);
    await tester.pump();
    await tap(tester, button);
    expect(find.textContaining('完整圖片（原檔共 '), findsOneWidget);
    await tap(tester, '壓縮圖片');
    // Three pictures take more turns than settle waits for, and a bar that stands still schedules no frame.
    bool busy() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, '儲存')).onPressed == null;
    for (var i = 0; i < 20 && busy(); i++) {
      await settle(tester);
    }
    expect(busy(), isFalse);
    expect(find.text('正在加入圖片'), findsNothing, reason: 'the dialog closes when the work is done');
    await tap(tester, '儲存');

    final ops = jsonDecode((await onlyNote(tester, store)).body) as List;
    final inserted = [for (final op in ops) (op as Map)['insert']];
    expect((inserted.first, inserted.last), ('前', '後\n'), reason: 'they replace what was selected, and nothing else');
    expect([
      for (final f in NoteBody.media((await onlyNote(tester, store)).body)) f.kind,
    ], [MediaKind.image, MediaKind.image, MediaKind.image]);
    final widths = RegExp(r'"w\D+(\d+)').allMatches((await onlyNote(tester, store)).body.replaceAll(r'\', '')).map((m) => m[1]);
    expect(widths, ['40', '50', '60']);
    expect(cache.listSync(), isEmpty);
  });

  group('videos', () {
    late FakeVideoPlatform phone;
    late FakeVideoPlayerPlatform player;
    const short = PickedVideo(uri: 'content://picker/short', durationMs: 83000, width: 1920, height: 1080);
    const long = PickedVideo(uri: 'content://picker/long', durationMs: 600000, width: 1920, height: 1080);

    setUp(() {
      phone = FakeVideoPlatform();
      player = FakeVideoPlayerPlatform();
      VideoPlayerPlatform.instance = player;
    });

    Override videosWith() =>
        videoServiceProvider.overrideWith((ref) => VideoService(ref.watch(storeProvider), platform: phone));

    /// The toolbar is one row that scrolls sideways; 「加上影片」 is near its end.
    Future<void> tapAddVideo(WidgetTester tester) async {
      final button = find.byIcon(Icons.videocam_outlined);
      await tester.scrollUntilVisible(button, 120,
          scrollable: find.descendant(of: find.byType(NoteToolbar), matching: find.byType(Scrollable)));
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await settle(tester);
    }

    /// Opens a new note for 11/11 and presses 「加上影片」.
    Future<Store> pressAddVideo(WidgetTester tester) async {
      final store = await pumpApp(tester, overrides: [videosWith()]);
      await tap(tester, find.byTooltip('新增筆記'));
      await tester.enterText(titleField(), '有影片的一天');
      await tapAddVideo(tester);
      return store;
    }

    Future<String> savedBody(WidgetTester tester, Store store) async =>
        (await onlyNote(tester, store)).body;

    appTest('a video of two minutes or less is shrunk right away and shows as its cover with its length', (tester) async {
      phone.picked = short;
      final store = await pressAddVideo(tester);
      expect(find.byType(VideoTrimPage), findsNothing);
      expect(find.text('正在處理影片'), findsNothing, reason: 'the dialog closes when the work is done');
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.text('1:23'), findsOneWidget);
      expect((phone.startMs, phone.endMs, phone.height), (null, null, 608));

      await tester.tap(find.text('儲存'));
      await settle(tester);
      expect(find.text('編輯'), findsOneWidget);
      expect(find.text('1:23'), findsOneWidget, reason: 'still there when viewing');
      final body = await savedBody(tester, store);
      final files = NoteBody.media(body);
      expect([for (final f in files) f.kind], [MediaKind.video, MediaKind.image]);
      for (final f in files) {
        expect(await tester.runAsync(() => store.mediaFile(f).exists()), isTrue);
      }
    });

    appTest('a longer video goes through the trim screen; the chosen part is what gets stored', (tester) async {
      phone.picked = long;
      final store = await pumpApp(tester, overrides: [videosWith()]);
      await tap(tester, find.byTooltip('新增筆記'));
      await tester.enterText(titleField(), '長影片');
      await tapAddVideo(tester);

      expect(find.byType(VideoTrimPage), findsOneWidget);
      expect(find.textContaining('這段影片長 10:00，筆記裡的影片最長 2:00'), findsOneWidget);
      expect(find.text('留下的長度：2:00'), findsOneWidget);
      expect(phone.out, isNull, reason: 'nothing is shrunk before the part is chosen');
      expect(player.opened.single.uri, 'content://picker/long', reason: 'the preview plays the original where it is');

      // One second later at both ends: start first (the part gets shorter), then the end.
      await tester.tap(find.byTooltip('開始往後 1 秒'));
      await tester.pump();
      expect(find.text('留下的長度：1:59'), findsOneWidget);
      await tester.tap(find.byTooltip('結束往後 1 秒'));
      await tester.pump();
      expect(find.text('留下的長度：2:00'), findsOneWidget);
      await tester.tap(find.text('確定'));
      await settle(tester);

      expect(find.byType(VideoTrimPage), findsNothing);
      expect((phone.startMs, phone.endMs), (1000, 121000));
      expect(find.text('2:00'), findsOneWidget);
      await tester.tap(find.text('儲存'));
      await settle(tester);
      expect(NoteBody.media(await savedBody(tester, store)).where((f) => f.kind == MediaKind.video), hasLength(1));
    });

    appTest('backing out of the trim screen adds nothing', (tester) async {
      phone.picked = long;
      await pressAddVideo(tester);
      await tester.tap(find.descendant(of: find.byType(VideoTrimPage), matching: find.text('取消')));
      await settle(tester);
      expect(find.byType(VideoTrimPage), findsNothing);
      expect(phone.out, isNull);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(find.text('儲存'), findsOneWidget, reason: 'back in the editor');
    });

    appTest('the work can be cancelled from its dialog, and then nothing is added', (tester) async {
      phone
        ..picked = short
        ..hold = Completer<void>();
      final store = await pressAddVideo(tester);
      expect(find.text('正在處理影片'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      // The buttons behind the dialog are off while it works.
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, '儲存')).onPressed, isNull);

      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('取消')));
      await settle(tester);
      expect(phone.cancels, 1);
      expect(find.text('正在處理影片'), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(find.text('加入影片沒有成功，請再試一次'), findsNothing, reason: 'cancelling is not a failure');
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, '儲存')).onPressed, isNotNull);
      expect(await tester.runAsync(() async => (await store.mediaRows()).length), 0);
    });

    appTest('a video the phone can\'t shrink says so and adds nothing', (tester) async {
      phone
        ..picked = short
        ..failWith = const VideoProblem('ERROR_CODE_DECODING_FORMAT_UNSUPPORTED');
      await pressAddVideo(tester);
      expect(find.text('加入影片沒有成功，請再試一次'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, '儲存')).onPressed, isNotNull);
    });

    appTest('while an earlier video is still being shrunk, another can\'t be started', (tester) async {
      phone.picked = short;
      final store = await pumpApp(tester, overrides: [videosWith()]);
      final videos = ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false)
          .read(videoServiceProvider);
      // As if started from a screen that has since been left.
      phone.hold = Completer<void>();
      Future<VideoRef>? earlier;
      await tester.runAsync(() async {
        earlier = videos.add(short, const Size(1080, 2400));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tap(tester, find.byTooltip('新增筆記'));
      await tapAddVideo(tester);
      expect(find.text('上一段影片還在處理，請稍後再試'), findsOneWidget);
      expect(find.text('正在處理影片'), findsNothing);
      phone.hold!.complete();
      await tester.runAsync(() => earlier!);
      expect(await tester.runAsync(() async => (await store.mediaRows()).length), 2);
    });

    appTest('backing out of the picker does nothing', (tester) async {
      phone.picked = null;
      await pressAddVideo(tester);
      expect(phone.out, isNull);
      expect(find.text('正在處理影片'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, '儲存')).onPressed, isNotNull);
    });

    /// A saved note for 11/10 holding one video whose files are on the phone.
    Future<(Store, VideoRef)> pumpWithVideoNote(WidgetTester tester) async {
      const ref = VideoRef(id: 'v1', coverId: 'c1', width: 1080, height: 608, durationMs: 4000, bytes: 3);
      final body = bodyOf(['看影片\n', {NoteBody.videoType: ref.encode()}]);
      final store = await pumpApp(tester,
          overrides: [videosWith()], before: (s) async {
        for (final f in NoteBody.media(body)) {
          await s.mediaFile(f).create(recursive: true);
          await s.addMedia(f);
        }
        await addNote(s, '有影片', body: body);
      });
      await tap(tester, '有影片');
      return (store, ref);
    }

    appTest('tapping the cover plays the video over the whole screen; the screen may turn, and stays on', (tester) async {
      final orientations = <List<String>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientations.add((call.arguments as List).cast<String>());
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final (store, ref) = await pumpWithVideoNote(tester);
      expect(find.text('0:04'), findsOneWidget);
      orientations.clear();

      // The play mark lets touches through to the cover under it.
      await tester.tap(find.byIcon(Icons.play_arrow_rounded), warnIfMissed: false);
      await settle(tester);
      expect(find.byType(VideoPlayerPage), findsOneWidget);
      final sync = ProviderScope.containerOf(tester.element(find.byType(AllKnowNoteApp)), listen: false)
          .read(syncEngineProvider);
      expect(sync.playing, {ref.id}, reason: 'the sync must not delete the file under the player');
      expect(player.opened.single.uri, Uri.file(store.mediaFile(ref.file).path).toString());
      expect(player.playing.values.single, isTrue, reason: 'starts playing by itself');
      expect(orientations.last, contains('DeviceOrientation.landscapeLeft'));
      expect(phone.screenOn.last, isTrue);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.pause_rounded));
      await settle(tester);
      expect(player.playing.values.single, isFalse);
      expect(phone.screenOn.last, isFalse, reason: 'a paused video lets the screen switch off as usual');

      await tester.tap(find.byTooltip('返回'));
      await settle(tester);
      expect(find.byType(VideoPlayerPage), findsNothing);
      expect(orientations.last, ['DeviceOrientation.portraitUp']);
      expect(player.disposed, 1);
      expect(sync.playing, isEmpty);
      expect(find.text('編輯'), findsOneWidget, reason: 'back on the note');
    });

    appTest('a video that is only in the cloud says what it takes to play it', (tester) async {
      final (store, ref) = await pumpWithVideoNote(tester);
      await tester.runAsync(() => store.mediaFile(ref.file).delete());
      // The play mark lets touches through to the cover under it.
      await tester.tap(find.byIcon(Icons.play_arrow_rounded), warnIfMissed: false);
      await settle(tester);
      expect(find.textContaining('要先登入 Google 帳號才能顯示'), findsOneWidget);
      expect(player.opened, isEmpty);
      await tester.tap(find.byTooltip('返回'));
      await settle(tester);
    });
  });

  group('an image in a note', () {
    const id = 'i1';

    late FilesFrom files;

    /// How often the image's file was looked up.
    var asked = 0;

    /// The app on a saved note with one image. [lookUp] stands in for looking its file up, and [why] for
    /// the reason when there is none.
    Future<void> pumpWithImage(WidgetTester tester, Future<File?> Function(int time) lookUp, {Fetched? why}) async {
      asked = 0;
      final body = bodyOf(['有圖\n', {NoteBody.imageType: const ImageRef(id, 1080, 608).encode()}]);
      await pumpApp(tester, before: (s) => addNote(s, '圖片筆記', body: body), overrides: [
        (files = FilesFrom((_) => lookUp(++asked), why: why)).override,
      ]);
      await tap(tester, '圖片筆記');
    }

    Finder drawn() => find.byWidgetPredicate((w) => w is RawImage && w.image != null);

    // The sync deletes an uploaded image from the phone, and Android may clear the cache, at any moment.
    appTest('whose file was gone before it was drawn is looked up again by itself, under the same name too',
        (tester) async {
      final file = File('${dir.path}/shown.png');
      await pumpWithImage(tester, (time) async {
        if (time > 1) await file.writeAsBytes(FakeVideoPlatform.frameBytes);
        return file;
      });
      expect(asked, 2);
      expect(drawn(), findsOneWidget);
      expect(find.textContaining('無法顯示'), findsNothing);
    });

    appTest('that can\'t be drawn says so after one more look, and a tap tries again', (tester) async {
      final file = File('${dir.path}/broken.png');
      await pumpWithImage(tester, (_) async => file..writeAsStringSync('not an image'));
      expect(asked, 2);
      expect(find.textContaining('無法顯示這張圖片'), findsOneWidget);
      file.writeAsBytesSync(FakeVideoPlatform.frameBytes);
      // Not through the lookup above, which would break the file again.
      files.find = (_) async => file;
      await tester.tap(find.textContaining('無法顯示這張圖片'));
      await settle(tester);
      expect(drawn(), findsOneWidget);
    });

    // The sync may have deleted the file since: it is still in memory, and needs no network.
    appTest('opens full screen as it is shown, even when its file is gone by now', (tester) async {
      final file = File('${dir.path}/shown.png')..writeAsBytesSync(FakeVideoPlatform.frameBytes);
      await pumpWithImage(tester, (time) async => time == 1 ? file : null);
      file.deleteSync();
      await tester.tap(drawn());
      await settle(tester);
      expect(find.widgetWithText(AppBar, '圖片'), findsOneWidget);
      expect(find.descendant(of: find.byType(InteractiveViewer), matching: drawn()), findsOneWidget);
      expect(asked, 1);
      // A tap there is for zooming: it opens nothing more.
      await tester.tap(find.descendant(of: find.byType(InteractiveViewer), matching: drawn()));
      await settle(tester);
      expect(find.widgetWithText(AppBar, '圖片'), findsOneWidget);
      await tester.tap(find.byTooltip('關閉'));
      await settle(tester);
      expect(find.text('編輯'), findsOneWidget);
    });

    for (final (why, says) in const [
      (null, '需要網路才能顯示'),
      (Fetched.unreachable, '需要網路才能顯示'),
      (Fetched.gone, '雲端硬碟裡找不到這個檔案'),
      (Fetched.signedOut, '要先登入 Google 帳號才能顯示'),
      (Fetched.otherAccount, '存在另一個 Google 帳號的雲端硬碟'),
      (Fetched.noPermission, '需要雲端硬碟的權限'),
      (Fetched.noRoom, '手機的空間不足'),
    ]) {
      appTest('that can\'t be had (${why?.name}) says what would help', (tester) async {
        await pumpWithImage(tester, (_) async => null, why: why);
        expect(find.textContaining(says), findsOneWidget);
      });
    }

    appTest('opened full screen when neither memory nor the cloud has it: says what would help', (tester) async {
      final file = File('${dir.path}/shown.png')..writeAsBytesSync(FakeVideoPlatform.frameBytes);
      await pumpWithImage(tester, (time) async => time == 1 ? file : null);
      final page = tester.widget<RawImage>(drawn());
      expect(page.image, isNotNull);
      file.deleteSync();
      imageCache
        ..clear()
        ..clearLiveImages();
      await tester.tap(drawn());
      await settle(tester);
      expect(find.descendant(of: find.byType(InteractiveViewer), matching: find.textContaining('需要網路才能顯示')),
          findsOneWidget);
    });

    appTest('taken out while editing: the one after it goes on showing its own picture', (tester) async {
      final files = {
        for (final name in ['i1', 'i2'])
          name: File('${dir.path}/$name.png')..writeAsBytesSync(FakeVideoPlatform.frameBytes),
      };
      Map<String, Object> image(String name) => {NoteBody.imageType: ImageRef(name, 1080, 608).encode()};
      await pumpApp(tester, before: (s) => addNote(s, '圖片筆記', body: bodyOf([image('i1'), image('i2')])), overrides: [
        FilesFrom((f) async => files[f.id]).override,
      ]);
      await tap(tester, '圖片筆記');
      await tester.tap(find.text('編輯'));
      await settle(tester);
      List<String> shown() => [
            for (final w in tester.widgetList<Image>(find.descendant(of: find.byType(QuillEditor), matching: find.byType(Image))))
              (w.image as FileImage).file.uri.pathSegments.last,
          ];
      expect(shown(), ['i1.png', 'i2.png']);
      tester.widget<QuillEditor>(find.byType(QuillEditor)).controller
          .replaceText(0, 1, '', const TextSelection.collapsed(offset: 0));
      await settle(tester);
      expect(shown(), ['i2.png']);
    });
  });

  group('a GIF in a note', () {
    const ref = AnimationRef(id: 'g1', ext: 'gif', coverId: 'c1', width: 480, height: 360, bytes: 9);

    Future<List<String>> pumpWithGif(WidgetTester tester, {required bool here}) async {
      final asked = <String>[];
      final file = File('${dir.path}/any.png')..writeAsBytesSync(FakeVideoPlatform.frameBytes);
      await pumpApp(tester, before: (s) => addNote(s, '圖片筆記', body: bodyOf([{NoteBody.animationType: ref.encode()}])), overrides: [
        FilesFrom((f) async {
          asked.add(f.id);
          return file;
        }, have: (f) async => here ? file : null).override,
      ]);
      await tap(tester, '圖片筆記');
      return asked;
    }

    appTest('that is on the phone plays by itself', (tester) async {
      await pumpWithGif(tester, here: true);
      expect(find.text('GIF'), findsNothing);
    });

    appTest('that is only in the cloud shows its cover, and is fetched on a tap, not before', (tester) async {
      final asked = await pumpWithGif(tester, here: false);
      expect(asked, isNot(contains('g1')));
      expect(find.textContaining('GIF'), findsWidgets);
      await tester.tap(find.textContaining('GIF').last, warnIfMissed: false);
      await settle(tester);
      expect(asked, contains('g1'));
    });
  });

  // 「存到手機相簿」: what the screen shows goes to the phone's album, while viewing.
  group('saving to the phone\'s album', () {
    final button = find.byTooltip('存到手機相簿');
    bool enabled(WidgetTester tester) =>
        tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.save_alt_rounded), matching: find.byType(IconButton)).first).onPressed != null;
    File shown(String name) => File('${dir.path}/$name')..writeAsBytesSync(FakeVideoPlatform.frameBytes);
    Finder drawn() => find.byWidgetPredicate((w) => w is RawImage && w.image != null);

    Future<void> open(WidgetTester tester, Object embed, Future<File?> Function(MediaFile f) find_, {bool here = false}) async {
      await pumpApp(tester, before: (s) => addNote(s, '圖片筆記', body: bodyOf([embed])),
          overrides: [FilesFrom(find_, have: here ? find_ : null).override]);
      await tap(tester, '圖片筆記');
    }

    const small = ImageRef('i1', 1080, 608);
    const whole = ImageRef('i1', 1080, 608, original: OriginalRef(id: 'o1', ext: 'png', bytes: 9));

    appTest('a picture without an original: the picture itself', (tester) async {
      final given = albumOf(tester);
      await open(tester, {NoteBody.imageType: small.encode()}, (f) async => shown(f.name));
      await tester.tap(drawn());
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(given.single, containsPair('path', '${dir.path}/i1.jpg'));
      expect(given.single, containsPair('mime', 'image/jpeg'));
      expect(find.text('已存到手機相簿'), findsOneWidget);
    });

    appTest('with an original: the original, and not before it is there', (tester) async {
      final given = albumOf(tester), coming = Completer<File?>();
      await open(tester, {NoteBody.imageType: whole.encode()}, (f) async => f.id == 'o1' ? coming.future : shown(f.name));
      await tester.tap(drawn());
      await settle(tester);
      expect(enabled(tester), isFalse);
      coming.complete(shown('o1.png'));
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(given.single, containsPair('path', '${dir.path}/o1.png'));
      expect(given.single, containsPair('mime', 'image/png'));
    });

    appTest('an original that can\'t be had: the shrunk one, and it says so', (tester) async {
      final given = albumOf(tester);
      await open(tester, {NoteBody.imageType: whole.encode()}, (f) async => f.id == 'o1' ? null : shown(f.name));
      await tester.tap(drawn());
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(given.single, containsPair('path', '${dir.path}/i1.jpg'));
      expect(find.text('原圖現在拿不到，已把縮小的圖片存到手機相簿'), findsOneWidget);
    });

    appTest('a GIF, and a phone that is full', (tester) async {
      final given = albumOf(tester, code: 'no_room');
      const gif = AnimationRef(id: 'g1', ext: 'gif', coverId: 'c1', width: 480, height: 360, bytes: 9);
      await open(tester, {NoteBody.animationType: gif.encode()}, (f) async => shown('any.png'), here: true);
      await tester.tap(drawn());
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(given.single, containsPair('mime', 'image/gif'));
      expect(find.text('手機的空間不足，沒有存到相簿'), findsOneWidget);
    });

    appTest('a video', (tester) async {
      VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
      final given = albumOf(tester);
      const video = VideoRef(id: 'v1', coverId: 'c1', width: 1080, height: 608, durationMs: 4000, bytes: 3);
      await open(tester, {NoteBody.videoType: video.encode()}, (f) async => shown(f.name));
      await tester.tap(find.byIcon(Icons.play_arrow_rounded), warnIfMissed: false);
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(given.single, containsPair('path', '${dir.path}/v1.mp4'));
      expect(given.single, containsPair('mime', 'video/mp4'));
    });

    appTest('not while editing', (tester) async {
      await open(tester, {NoteBody.imageType: small.encode()}, (f) async => shown(f.name));
      await tap(tester, '編輯');
      await tester.tap(drawn());
      await settle(tester);
      expect(find.widgetWithText(AppBar, '圖片'), findsOneWidget);
      expect(button, findsNothing);
    });
  });
}
