import 'dart:async';
import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/window_chrome.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAnimatedOpacity;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

Finder _key(String name) => find.byKey(ValueKey(name));
Finder _tool(IconData icon) =>
    find.byWidgetPredicate((w) => w is RoundTool && w.icon == icon);

Future<StudioController> _show(
  WidgetTester tester,
  LyricScene scene, {
  TargetPlatform platform = TargetPlatform.windows,
  Size size = const Size(1120, 720),
  TestStudio? backend,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final appearance = Appearance()..lyricScene = scene;
  addTearDown(appearance.dispose);
  final studio = StudioController(backend ?? TestStudio());
  addTearDown(studio.dispose);
  await studio.play(fixtureTracks[1], fixtureTracks);
  late BuildContext host;
  await tester.pumpWidget(
    AppearanceScope(
      appearance: appearance,
      child: CupertinoApp(
        home: Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  unawaited(openFullPlayer(host, studio));
  await tester.pumpAndSettle();
  return studio;
}

// Inspect the paint-time value, which changes throughout the tween even
// when AnimatedOpacity.opacity already equals the destination.
double _opacity(WidgetTester tester, Finder control) {
  var value = 1.0;
  for (
    var node = tester.renderObject(control).parent;
    node != null;
    node = node.parent
  ) {
    if (node is RenderAnimatedOpacity) value *= node.opacity.value;
  }
  return value;
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform landscape sleeve centers after the transport fades',
      (tester) async {
        await _show(
          tester,
          LyricScene.classic,
          platform: platform,
          size: const Size(844, 390),
        );
        final sleeve = _key('landscape-cover');
        final progress = _key('full-progress');
        for (final size in const [Size(844, 390), Size(568, 320)]) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
          final top = tester.getCenter(sleeve).dy;
          final pane = tester.getRect(_key('lyrics-lines'));
          expect(top, lessThan(size.height / 2));
          await tester.pump(const Duration(milliseconds: 2600));
          await tester.pump(const Duration(milliseconds: 540));
          expect(_opacity(tester, progress), 0);
          expect(tester.getCenter(sleeve).dy, closeTo(top, .2));
          await tester.pump(const Duration(milliseconds: 160));
          expect(
            tester.getCenter(sleeve).dy,
            inExclusiveRange(top, size.height / 2),
          );
          await tester.pump(const Duration(milliseconds: 160));
          expect(tester.getCenter(sleeve).dy, closeTo(size.height / 2, .5));
          // The ambient drift uses a paint transform. Layout must stay fixed.
          final after = tester.getRect(_key('lyrics-lines'));
          expect(after.size, pane.size);
          expect((after.center - pane.center).distance, lessThan(2.2));
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
          expect(tester.getCenter(sleeve).dy, closeTo(top, .5));
          expect(progress.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'timing controls on a narrow screen target only the track shown',
    (tester) async {
      final studio = await _show(
        tester,
        LyricScene.orbit,
        size: const Size(320, 640),
      );
      Future<void> tap(String id) async {
        await tester.tap(_key(id));
        await tester.pumpAndSettle();
      }

      await tap('theme-rail-button');
      await tap('theme-timing');
      await tap('timing-advance');
      expect(find.text('提前 0.1 秒'), findsWidgets);
      expect(studio.lyricOffsetMs, 100);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
      await tester.pumpAndSettle();
      expect(find.text('提前 0.2 秒'), findsOneWidget);
      await tap('timing-reset');
      expect(studio.lyricOffsetMs, 0);
      await tap('timing-delay');
      expect(studio.lyricOffsetMs, -100);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_key('theme-orbit'), findsOneWidget);
      await tap('theme-timing');
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpAndSettle();
      expect(_key('timing-delay'), findsNothing);
      expect(studio.lyricOffsetMs, 0);
      await tap('theme-close');
      await tap('exit-fullscreen');
    },
  );
  for (final size in [const Size(320, 640), const Size(1536, 960)]) {
    testWidgets(
      'dynamic stage has live track credits and a usable queue at $size',
      (tester) async {
        final studio = await _show(tester, LyricScene.orbit, size: size);
        final title = _key('stage-title'),
            artist = _key('stage-artist'),
            queue = _key('full-queue');
        expect(tester.widget<Text>(title).data, studio.current!.title);
        expect(tester.widget<Text>(artist).data, studio.current!.credit);
        expect(tester.getTopLeft(title).dy, lessThan(60));
        expect(tester.getTopLeft(title).dx, lessThan(50));
        expect(tester.getCenter(_key('theme-rail-button')).dy, lessThan(60));
        expect(
          tester.getRect(queue).overlaps(tester.getRect(_key('theatre-glass'))),
          isFalse,
        );
        await tester.tap(queue);
        await tester.pumpAndSettle();
        expect(find.textContaining('播放队列 · '), findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
        expect(_opacity(tester, title), 1);
        await tester.tapAt(const Offset(3, 3));
        await tester.pumpAndSettle();
        await studio.play(fixtureTracks.first, fixtureTracks);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(title).data, studio.current!.title);
        expect(tester.widget<Text>(artist).data, studio.current!.credit);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 560));
        expect(_opacity(tester, title), 0);
        expect(_opacity(tester, artist), 0);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  for (final scene in LyricScene.values) {
    testWidgets(
      'Windows ${scene.name} controls fade on idle, wake and stay visible during interaction',
      (tester) async {
        await _show(tester, scene);
        final theme = _key('theme-rail-button');
        final progress = _key('full-progress');
        final exit = _key('exit-fullscreen');
        final controls = [
          theme,
          progress,
          _tool(CupertinoIcons.pause_fill),
          _key('full-queue'),
          exit,
        ];
        expect(_key('full-focus-toggle'), findsNothing);
        expect(_key('full-theme-toggle'), findsNothing);
        void visible() {
          for (final control in controls) {
            expect(control.hitTestable(), findsOneWidget);
            expect(_opacity(tester, control), 1);
          }
        }

        visible();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(const Offset(15, 140));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 2599));
        visible();
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 240));
        for (final control in controls) {
          expect(_opacity(tester, control), inExclusiveRange(0, 1));
        }
        await tester.pump(const Duration(milliseconds: 320));
        for (final control in controls) {
          expect(_opacity(tester, control), 0);
          expect(control.hitTestable(), findsNothing);
        }
        await mouse.moveTo(const Offset(25, 145));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        for (final control in controls) {
          expect(_opacity(tester, control), inExclusiveRange(0, 1));
        }
        await tester.pump(const Duration(milliseconds: 160));
        visible();
        await mouse.down(tester.getCenter(progress));
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 400));
        visible();
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
        await tester.tap(theme);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_key('lyric-theme-panel'), findsOneWidget);
        for (final control in controls) {
          expect(_opacity(tester, control), 1);
        }
        await tester.tap(_key('theme-close'));
        await tester.pumpAndSettle();
        visible();
        await tester.tap(exit);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'small screens keep ${scene.name} playback clear of the theme control',
      (tester) async {
        await _show(
          tester,
          scene,
          platform: TargetPlatform.android,
          size: const Size(320, 640),
        );
        for (final size in const [
          Size(320, 640),
          Size(414, 720),
          Size(415, 720),
          Size(568, 320),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          final theme = _key('theme-rail-button');
          final button = tester.getRect(theme);
          expect(theme.hitTestable(), findsOneWidget);
          final minimal =
              (scene == LyricScene.orbit || scene == LyricScene.chat) &&
              size.width < 415;
          for (final control in [
            _tool(CupertinoIcons.pause_fill),
            _key('full-progress'),
            if (!minimal) _tool(CupertinoIcons.forward_end_fill),
          ]) {
            final bounds = tester.getRect(control);
            expect(
              bounds.overlaps(button),
              isFalse,
              reason: '$size $bounds $button',
            );
            expect(control.hitTestable(), findsOneWidget);
          }
          await tester.tap(_tool(CupertinoIcons.pause_fill));
          await tester.pumpAndSettle();
          expect(_tool(CupertinoIcons.play_fill).hitTestable(), findsOneWidget);
          await tester.tap(_tool(CupertinoIcons.play_fill));
          await tester.pumpAndSettle();
        }
        await tester.tap(_key('exit-fullscreen'));
        await tester.pumpAndSettle();
      },
    );
  }

  for (final scene in [LyricScene.orbit, LyricScene.chat]) {
    for (final size in const [Size(390, 844), Size(844, 390)]) {
      testWidgets(
        'Android ${scene.name} $size fades controls and protects wake, translation, drag and theme interactions',
        (tester) async {
          final backend = TestStudio()
            ..readLyrics = (_) async => encodeLyricSource(
              '[00:00.00]Tide\n[00:20.00]Shore',
              '[00:00.00]潮汐\n[00:20.00]海岸',
            );
          final studio = await _show(
            tester,
            scene,
            platform: TargetPlatform.android,
            size: size,
            backend: backend,
          );
          final theme = _key('theme-rail-button');
          final translate = _key('full-player-translate');
          final progress = _key('full-progress');
          final exit = _key('exit-fullscreen');
          final controls = [
            theme,
            _key('stage-title'),
            _key('stage-artist'),
            _key('full-queue'),
            translate,
            progress,
            exit,
            _tool(CupertinoIcons.pause_fill),
          ];
          Future<void> idle() async {
            await tester.pump(const Duration(seconds: 3));
            await tester.pump(const Duration(milliseconds: 560));
          }

          expect(studio.lyricTranslation, isTrue);
          final glassRect = tester.getRect(_key('theatre-glass'));
          final playRect = tester.getRect(_tool(CupertinoIcons.pause_fill));
          expect(playRect.top - glassRect.top, greaterThanOrEqualTo(6));
          expect(glassRect.bottom - playRect.bottom, greaterThanOrEqualTo(6));
          await tester.pump(const Duration(seconds: 3));
          await tester.pump(const Duration(milliseconds: 240));
          for (final control in controls) {
            expect(_opacity(tester, control), inExclusiveRange(0, 1));
          }
          await tester.pump(const Duration(milliseconds: 320));
          for (final control in controls) {
            expect(_opacity(tester, control), 0);
            expect(control.hitTestable(), findsNothing);
          }
          expect(find.text('潮汐'), findsOneWidget);
          await tester.tapAt(tester.getCenter(translate));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(_opacity(tester, translate), inExclusiveRange(0, 1));
          await tester.pumpAndSettle();
          expect(studio.lyricTranslation, isTrue);
          await tester.tap(translate);
          await tester.pumpAndSettle();
          expect(studio.lyricTranslation, isFalse);
          expect(find.text('潮汐'), findsNothing);
          await tester.tap(theme);
          await tester.pumpAndSettle();
          await idle();
          expect(_key('lyric-theme-panel'), findsOneWidget);
          expect(_opacity(tester, progress), 1);
          await tester.tap(_key('theme-close'));
          await tester.pumpAndSettle();
          final drag = await tester.startGesture(tester.getCenter(progress));
          await drag.moveBy(const Offset(23, 0));
          await idle();
          for (final control in controls) {
            expect(_opacity(tester, control), 1);
          }
          await drag.up();
          await tester.pumpAndSettle();
          expect(
            backend.output.calls.any((c) => c.startsWith('seek:')),
            isTrue,
          );
          await idle();
          expect(_opacity(tester, exit), 0);
          final before = List.of(backend.output.calls);
          await tester.tapAt(size.center(Offset.zero));
          await tester.pumpAndSettle();
          expect(backend.output.calls, before);
          expect(_opacity(tester, exit), 1);
          await tester.tap(exit);
          await tester.pumpAndSettle();
          expect(exit, findsNothing);
        },
      );
    }
  }
  testWidgets(
    'Windows restores once under the opaque player and preserves its layout while fading',
    (tester) async {
      final calls = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(windowChannel, (call) async {
        if (call.method == 'fullscreen') calls.add(call.arguments as bool);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(windowChannel, null),
      );
      await _show(tester, LyricScene.orbit);
      expect(calls, [true]);
      final stage = _key('focus-stage');
      final size = tester.getSize(stage);
      final element = tester.element(stage);
      await tester.tap(_key('exit-fullscreen'));
      await tester.pump();
      expect(calls, [true, false]);
      tester.view.physicalSize = const Size(510, 680);
      await tester.pump(const Duration(milliseconds: 32));
      expect(tester.getSize(stage), size);
      expect(tester.element(stage), same(element));
      expect(_opacity(tester, stage), 1);
      await tester.pump(const Duration(milliseconds: 88));
      expect(_opacity(tester, stage), inExclusiveRange(0, 1));
      expect(tester.getSize(stage), size);
      await tester.pumpAndSettle();
      expect(_key('theme-rail-button'), findsNothing);
      expect(calls, [true, false]);
    },
    skip: !Platform.isWindows,
  );
}
