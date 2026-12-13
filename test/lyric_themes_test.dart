import 'dart:async';
import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/design.dart' show palette;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

void main() {
  test('remembers the lyric theatre independently of app brightness', () async {
    final root = await Directory.systemTemp.createTemp('aonia-theatre-');
    addTearDown(() => root.delete(recursive: true));
    final look = Appearance(directory: root);
    addTearDown(look.dispose);
    look.setLyricScene(LyricScene.orbit);
    look.setLyricTone(Brightness.light);
    look.setOrbitEffects(glow: false, blur: false, echo: false, sweep: false);
    await look.settled;
    final restored = Appearance(directory: root);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.lyricScene, LyricScene.orbit);
    expect(restored.lyricTone, Brightness.light);
    expect(restored.brightness, isNull);
    expect([
      restored.orbitGlow,
      restored.orbitBlur,
      restored.orbitEcho,
      restored.orbitSweep,
    ], everyElement(false));
  });

  testWidgets(
    'automatic theatre inherits the app theme, scales lyrics and leaves controls in place',
    (tester) async {
      final look = Appearance()
        ..rgb = 0x3a67d4
        ..lyricScene = LyricScene.orbit;
      addTearDown(look.dispose);
      final backend = TestStudio()..readLyrics = (_) async => '[00:00]夜色中';
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.light),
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
      final context = tester.element(find.byKey(const ValueKey('orbit-stage')));
      expect(CupertinoTheme.brightnessOf(context), Brightness.light);
      expect(palette(context).accent, const Color(0xff3a67d4));
      final scale = find.byKey(const ValueKey('theatre-playback-scale'));
      final controls = find.byKey(const ValueKey('theatre-glass'));
      final rect = tester.getRect(controls);
      expect(tester.widget<AnimatedScale>(scale).scale, 1);
      await backend.output.pause();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.widget<AnimatedScale>(scale).scale, .965);
      expect(tester.getRect(controls), rect);
      await studio.togglePlayback();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(tester.widget<AnimatedScale>(scale).scale, 1);
      expect(tester.getRect(controls), rect);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final viewport in [const Size(360, 740), const Size(1120, 720)]) {
    testWidgets('live themes, seek, tone, and panel shortcuts at $viewport', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = viewport.width >= 960
          ? TargetPlatform.windows
          : TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);
      final backend = TestStudio()
        ..readLyrics = (_) async =>
            '[0,3000](0,1000,0)夜(1000,1000,0)色(2000,1000,0)中\n'
            '[00:03]我们穿过星河\n[00:05]向着远方\n[00:07]出发';
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(String id) async {
        await tester.tap(key(id).hitTestable());
        await tester.pumpAndSettle();
      }

      await tap('theme-rail-button');
      await tap('theme-orbit');
      await tap('tone-light');
      expect(
        CupertinoTheme.brightnessOf(tester.element(key('orbit-stage'))),
        Brightness.light,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(key('lyric-theme-panel'), findsNothing);
      expect(key('orbit-stage'), findsOneWidget);
      expect(key('word-timed-lyric'), findsOneWidget);
      backend.output.positions.add(const Duration(milliseconds: 3600));
      await tester.pumpAndSettle();
      expect(find.text('我们穿过星河'), findsOneWidget);
      await tap('theme-rail-button');
      await tap('theme-chat');
      await tap('tone-dark');
      if (viewport.width >= 960) {
        final bounds = tester.getRect(key('chat-stage'));
        final card = tester.getRect(key('theme-classic'));
        expect(bounds.right, lessThan(card.left - 12));
      }
      await tap('theme-close');
      expect(key('chat-stage'), findsOneWidget);
      expect(tester.getSize(key('chat-stage')).width, viewport.width);
      expect(
        CupertinoTheme.brightnessOf(tester.element(key('chat-stage'))),
        Brightness.dark,
      );
      expect(find.byKey(const ValueKey(('bubble', 1))), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tap('theme-classic');
      await tap('theme-close');
      expect(key('lyrics-lines'), findsOneWidget);
      await tap('exit-fullscreen');
      expect(tester.takeException(), isNull);
    });
  }
}
