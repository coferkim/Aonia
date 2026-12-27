import 'dart:async';
import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/album_backdrop.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/lyric_artwork.dart';
import 'package:aonia/ui/window_chrome.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as bitmap;

import 'support/studio_fixture.dart';

Uint8List photo(int red, {int width = 40}) => bitmap.encodePng(
  bitmap.Image(width: width, height: 24)..clear(bitmap.ColorRgb8(red, 90, 124)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> pumpUntil(WidgetTester tester, bool Function() ready) async {
    // Real file I/O and image decoding can wait behind other worker isolates.
    for (var i = 0; i < 300 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(ready(), isTrue);
    await tester.pumpAndSettle();
  }

  test(
    'four local images survive restart, invalid edits and individual reset',
    () async {
      final root = await Directory.systemTemp.createTemp('studio-art-');
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      await Future.wait([
        for (final slot in LyricArt.values)
          look.importLyricArt(slot, photo(50 + slot.index, width: 600)),
      ]);
      final restored = Appearance(directory: root);
      addTearDown(restored.dispose);
      await restored.restore();
      for (final slot in LyricArt.values) {
        final decoded = bitmap.decodePng(
          await restored.lyricArt(slot)!.file.readAsBytes(),
        )!;
        expect(decoded.width, slot.avatar ? 384 : 600);
        expect(decoded.getPixel(0, 0).r, 50 + slot.index);
      }
      const slot = LyricArt.chatBackground;
      final old = restored.lyricArt(slot)!;
      final original = await old.file.readAsBytes();
      await expectLater(
        restored.importLyricArt(slot, Uint8List.fromList([0, 90])),
        throwsA(anything),
      );
      expect(restored.lyricArt(slot), same(old));
      expect(await old.file.readAsBytes(), orderedEquals(original));
      await restored.importLyricArt(slot, photo(204));
      expect(restored.lyricArt(slot), isNot(same(old)));
      await restored.resetLyricArt(LyricArt.leftAvatar);
      final last = Appearance(directory: root);
      addTearDown(last.dispose);
      await last.restore();
      expect(last.lyricArt(LyricArt.leftAvatar), isNull);
      expect(last.lyricArt(LyricArt.rightAvatar), isNotNull);
      expect(
        bitmap
            .decodePng(await last.lyricArt(slot)!.file.readAsBytes())!
            .getPixel(0, 0)
            .r,
        204,
      );
      expect(await old.file.parent.list().length, 3);
    },
  );

  testWidgets(
    'orbit blur is live, independent of depth, and saved on release',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('orbit-art-test-'),
      ))!;
      addTearDown(() async {
        if (directory.existsSync()) await directory.delete(recursive: true);
      });
      final look = Appearance(directory: directory)
        ..lyricScene = LyricScene.orbit
        ..lyricTone = Brightness.light
        ..orbitBlur = false;
      addTearDown(look.dispose);
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      tester.view.physicalSize = const Size(320, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Builder(
              builder: (context) {
                host = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();
      await tester.tap(key('theme-rail-button'));
      await tester.pumpAndSettle();
      final slider = key('orbit-background-blur-slider');
      final filter = key('orbit-background-blur');
      expect(look.orbitBackgroundBlur.value, 12);
      expect(filter, findsOneWidget);
      final backdrop = find.ancestor(
        of: filter,
        matching: find.byType(AlbumBackdrop),
      );
      expect(tester.widget<AlbumBackdrop>(backdrop).classicOrbit, isTrue);
      expect(
        find.descendant(
          of: backdrop,
          matching: key('dynamic-backdrop-motion'),
        ),
        findsOneWidget,
      );
      final initial = tester.widget<ImageFiltered>(filter).imageFilter;
      expect(look.orbitBlur, isFalse);
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      final rect = tester.getRect(slider);
      final thumb = Offset(
        rect.left + 20 + (rect.width - 40) / 3,
        rect.center.dy,
      );
      expect(rect.width, greaterThan(90));
      expect(tester.view.physicalSize.contains(thumb), isTrue);
      final gesture = await tester.startGesture(thumb);
      await gesture.moveBy(const Offset(24, 0));
      await tester.pump(const Duration(milliseconds: 24));
      await gesture.moveBy(Offset(rect.width * .22, 0));
      await tester.pump(const Duration(milliseconds: 24));
      await gesture.moveBy(Offset(rect.width * .08, 0));
      await tester.pump();
      expect(look.orbitBackgroundBlur.value, greaterThan(12));
      expect(tester.widget<ImageFiltered>(filter).imageFilter, isNot(initial));
      await gesture.up();
      await tester.pumpAndSettle();
      final changed = look.orbitBackgroundBlur.value;
      // The slider queues the write in the widget test's fake async zone.
      // Pump its callbacks while allowing the real file operations to finish.
      Future<void> waitForSave() async {
        var saved = false;
        unawaited(look.settled.then((_) => saved = true));
        await pumpUntil(tester, () => saved);
      }

      await waitForSave();
      expect(look.appBackgroundBlur, 14);
      expect(look.orbitBlur, isFalse);
      final restored = Appearance(directory: directory);
      addTearDown(restored.dispose);
      await tester.runAsync(restored.restore);
      expect(restored.orbitBackgroundBlur.value, changed);
      expect(restored.orbitBlur, isFalse);
      await tester.runAsync(() async {
        await look.importLyricArt(LyricArt.orbitBackground, photo(55));
      });
      await tester.pumpAndSettle();
      expect(filter, findsOneWidget);
      look.setOrbitBackgroundBlur(0, persist: false);
      await tester.pumpAndSettle();
      expect(tester.widget<ImageFiltered>(filter).enabled, isFalse);
      look.setOrbitBackgroundBlur(50, persist: false);
      await tester.pumpAndSettle();
      expect(look.orbitBackgroundBlur.value, 36);
      expect(tester.widget<ImageFiltered>(filter).enabled, isTrue);
      await tester.ensureVisible(key('lyric-sync-app-bg-orbitBackground'));
      await tester.pumpAndSettle();
      await tester.tap(key('lyric-sync-app-bg-orbitBackground').hitTestable());
      await tester.pumpAndSettle();
      expect(slider, findsNothing);
      expect(filter, findsNothing);
      await waitForSave();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('editor imports, replaces and restores an avatar', (
    tester,
  ) async {
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('studio-edit-'),
    ))!;
    addTearDown(() => root.delete(recursive: true));
    final look = Appearance(directory: root);
    addTearDown(look.dispose);
    var width = 60;
    await tester.pumpWidget(
      AppearanceScope(
        appearance: look,
        child: CupertinoApp(
          home: LyricArtworkEditor(
            scene: LyricScene.chat,
            pick: () async => XFile.fromData(photo(132, width: width)),
          ),
        ),
      ),
    );
    final pick = key('lyric-artwork-pick-rightAvatar');
    final reset = key('lyric-artwork-reset-rightAvatar');
    expect(reset, findsNothing);
    for (final size in [60, 72]) {
      width = size;
      await tester.tap(pick);
      await tester.pump();
      await pumpUntil(
        tester,
        () => tester
            .widgetList<RawImage>(find.byType(RawImage))
            .any((preview) => preview.image?.width == width),
      );
      expect(reset, findsOneWidget);
      expect(
        find.byKey(ObjectKey(look.lyricArt(LyricArt.rightAvatar))),
        findsOneWidget,
      );
      expect(look.lyricArt(LyricArt.leftAvatar), isNull);
      expect(look.lyricArt(LyricArt.rightAvatar), isNotNull);
    }
    await tester.tap(reset);
    await tester.pump();
    await pumpUntil(tester, () => look.lyricArt(LyricArt.rightAvatar) == null);
    expect(reset, findsNothing);
    expect(find.text('右侧头像'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cancel leaves artwork unchanged and a damaged file uses fallback',
    (tester) async {
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('studio-picker-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      await tester.runAsync(() async {
        await look.importLyricArt(LyricArt.orbitBackground, photo(72));
        await look.lyricArt(LyricArt.orbitBackground)!.file.writeAsBytes([
          0,
          1,
        ]);
      });
      int count = 0;
      await tester.binding.setSurfaceSize(const Size(320, 520));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Column(
              children: [
                const SizedBox.square(
                  dimension: 42,
                  child: LyricArtwork(
                    slot: LyricArt.orbitBackground,
                    fallback: Text('默认'),
                  ),
                ),
                Expanded(
                  child: LyricArtworkEditor(
                    scene: LyricScene.orbit,
                    pick: () async {
                      count++;
                      return null;
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await pumpUntil(tester, () => find.text('默认').evaluate().isNotEmpty);
      expect(find.text('默认'), findsOneWidget);
      final before = look.lyricArt(LyricArt.orbitBackground);
      await tester.tap(key('lyric-artwork-pick-orbitBackground'));
      await tester.pumpAndSettle();
      expect(count, 1);
      expect(look.lyricArt(LyricArt.orbitBackground), same(before));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'replacing a picture refreshes cached pixels without clearing the visible one',
    (tester) async {
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('studio-view-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      const slot = LyricArt.chatBackground;
      await tester.runAsync(() => look.importLyricArt(slot, photo(24)));
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: const CupertinoApp(
            home: LyricArtwork(slot: slot, fallback: Text('封面')),
          ),
        ),
      );
      Future<void> decode() async {
        final target = find.byKey(ObjectKey(look.lyricArt(slot)));
        final pixels = find.descendant(
          of: target,
          matching: find.byType(RawImage),
        );
        await pumpUntil(
          tester,
          () =>
              pixels.evaluate().isNotEmpty &&
              tester.widget<RawImage>(pixels).image != null,
        );
      }

      await decode();
      final first = look.lyricArt(slot)!;
      expect(find.byKey(ObjectKey(first)), findsOneWidget);
      await tester.runAsync(
        () => look.importLyricArt(slot, photo(120, width: 64)),
      );
      await tester.pump();
      expect(find.byKey(ObjectKey(first)), findsOneWidget);
      expect(find.text('封面'), findsNothing);
      await decode();
      expect(find.byKey(ObjectKey(first)), findsNothing);
      expect(find.byKey(ObjectKey(look.lyricArt(slot))), findsOneWidget);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 64);
      await tester.runAsync(() => look.resetLyricArt(slot));
      await tester.pumpAndSettle();
      expect(find.text('封面'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a new bubble shows the cached avatar on its first frame', (
    tester,
  ) async {
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('studio-avatar-'),
    ))!;
    addTearDown(() => root.delete(recursive: true));
    final look = Appearance(directory: root);
    addTearDown(look.dispose);
    const slot = LyricArt.leftAvatar;
    await tester.runAsync(() => look.importLyricArt(slot, photo(140)));
    Widget bubble(int index) => AppearanceScope(
      appearance: look,
      child: CupertinoApp(
        home: LyricArtwork(
          key: ValueKey(index),
          slot: slot,
          fallback: const Text('默认头像'),
        ),
      ),
    );
    final image = find.byType(RawImage);
    await tester.pumpWidget(bubble(0));
    expect(find.text('默认头像'), findsNothing);
    await pumpUntil(tester, () => tester.widget<RawImage>(image).image != null);
    await tester.pumpWidget(bubble(1));
    expect(find.text('默认头像'), findsNothing);
    expect(tester.widget<RawImage>(image).image?.width, 40);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 650), const Size(1240, 820)]) {
    testWidgets('editor accessible from settings and live themes at $size', (
      tester,
    ) async {
      final look = Appearance();
      addTearDown(look.dispose);
      final backend = TestStudio()
        ..readLyrics = (_) async => '[00:00]微光\n[00:02]穿过树林';
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late BuildContext home;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Builder(
              builder: (context) {
                home = context;
                return const AppearancePage();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String name) async {
        await tester.ensureVisible(key(name));
        await tester.pumpAndSettle();
        await tester.tap(key(name).hitTestable());
        await tester.pumpAndSettle();
      }

      if (key('lyric-stage-mode').evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          key('lyric-stage-mode'),
          220,
          scrollable: find
              .descendant(
                of: key('settings-scroll'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      void verify(LyricScene scene) {
        expect(look.lyricScene, scene);
        for (final slot in LyricArt.values) {
          final active =
              slot == scene.background ||
              (scene == LyricScene.chat && slot.avatar);
          expect(
            key('lyric-artwork-pick-${slot.name}'),
            active ? findsOneWidget : findsNothing,
          );
        }
      }

      for (final scene in LyricScene.values) {
        final option = find.descendant(
          of: key('lyric-stage-mode'),
          matching: find.text(scene.label),
        );
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option.hitTestable());
        await tester.pumpAndSettle();
        verify(scene);
      }
      unawaited(openFullPlayer(home, studio));
      await tester.pumpAndSettle();
      await tap('theme-rail-button');
      final orbitPosition = tester.getCenter(key('theme-orbit'));
      for (final scene in LyricScene.values) {
        await tap('theme-${scene.name}');
        verify(scene);
        expect(tester.getCenter(key('theme-orbit')), orbitPosition);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(key('lyric-theme-panel'), findsNothing);
      await tap('exit-fullscreen');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'custom app background imports, adjusts blur live, persists, and resets cleanly',
    (tester) async {
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('aonia-app-bg-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: ListenableBuilder(
            listenable: look,
            builder: (_, _) => CupertinoApp(
              home: WindowChrome(
                child: GlassPage(
                  color: const Color(0xfff6f7fa),
                  child: SafeArea(
                    child: SingleChildScrollView(
                      child: AppBackgroundEditor(
                        model: look,
                        pick: () async => XFile.fromData(
                          photo(160, width: 320),
                          name: 'wall.png',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('app-background-layer')), findsNothing);
      expect(
        find.byKey(const ValueKey('app-background-blur-slider')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('app-background-pick')));
      await tester.pump();
      await pumpUntil(tester, () => look.appBackground != null);

      // Wallpaper renders seamlessly across both WindowChrome (titlebar) and page.
      expect(
        find.byKey(const ValueKey('app-background-layer')),
        findsNWidgets(2),
      );
      expect(
        find.byKey(const ValueKey('app-background-blur')),
        findsNWidgets(2),
      );
      expect(
        find.byKey(const ValueKey('app-background-blur-slider')),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        look.setAppBackgroundBlur(26.0);
        await look.settled;
      });
      await tester.pumpAndSettle();
      expect(find.text('26'), findsOneWidget);

      final restored = Appearance(directory: root);
      addTearDown(restored.dispose);
      await tester.runAsync(restored.restore);
      expect(restored.appBackground, isNotNull);
      expect(restored.appBackgroundBlur, closeTo(26.0, .01));

      await tester.runAsync(() async {
        look.setAppBackgroundBlur(0.0);
        await look.settled;
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-background-blur')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('app-background-reset')));
      await tester.pump();
      await pumpUntil(tester, () => look.appBackground == null);
      expect(find.byKey(const ValueKey('app-background-layer')), findsNothing);
    },
  );
}
