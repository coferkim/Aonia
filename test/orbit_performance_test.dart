import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/lyric_artwork.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

final _yrcLines = parseLyrics(
  '[0,2400](0,400,0)Devil (400,300,0)on (700,300,0)my (1000,500,0)back, '
  '(1500,450,0)pray (1950,450,0)for me\n'
  '[2400,2600](2400,400,0)丰(2800,400,0)富(3200,400,0)地(3600,400,0)过'
  '(4000,400,0)每(4400,600,0)一天\n'
  '[5000,2600](5000,500,0)遥(5500,500,0)远(6000,500,0)星(6500,500,0)球'
  '(7000,600,0)发光\n'
  '[7600,2600](7600,500,0)这(8100,500,0)是(8600,500,0)归(9100,500,0)途\n'
  '[10200,2600](10200,500,0)风(10700,500,0)不(11200,500,0)停\n',
);

void main() {
  testWidgets(
    'orbit decouples glow planes from blurred text planes and skips glow on distant stops',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks[1], fixtureTracks);
      final look = Appearance()
        ..brightness = Brightness.dark
        ..lyricScene = LyricScene.orbit;
      addTearDown(look.dispose);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.dark),
            home: LyricView(
              lines: _yrcLines,
              studio: studio,
              density: LyricDensity.orbit,
            ),
          ),
        ),
      );
      backend.output.positions.add(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 32));

      // Timed syllables own their glow. A whole-line overlay would make dark
      // mode look fully sung as soon as the first word starts.
      final plane0 = find.byKey(const ValueKey(('orbit-plane', 0)));
      expect(plane0, findsOneWidget);
      expect(find.byKey(const ValueKey(('orbit-glow-plane', 0))), findsNothing);
      // Verify Orbit preserves the exact v1.7.4 base fontSize (100) so
      // Align + FittedBox fills split/stacked rows without shrinking gaps.
      final orbitBox0 = find.byKey(const ValueKey(('orbit-box', 0)));
      expect(orbitBox0, findsOneWidget);
      final textStyleWidget = tester.widget<DefaultTextStyle>(
        find
            .descendant(of: orbitBox0, matching: find.byType(DefaultTextStyle))
            .first,
      );
      expect(textStyleWidget.style.fontSize, 100);
      // The plane Opacity wraps a single RepaintBoundary directly (no Stack FBO).
      final opacity0 = tester.widget<Transform>(plane0).child! as Opacity;
      expect(opacity0.child, isA<RepaintBoundary>());
      expect(
        (opacity0.child! as RepaintBoundary).key,
        const ValueKey(('orbit-blur-cache', 0)),
      );

      // Distant stops (2 and 3) mount blurred text planes but skip glow planes.
      expect(find.byKey(const ValueKey(('orbit-plane', 2))), findsOneWidget);
      expect(find.byKey(const ValueKey(('orbit-glow-plane', 2))), findsNothing);
      expect(find.byKey(const ValueKey(('orbit-glow-plane', 3))), findsNothing);

      // Switching lines keeps permanent RepaintBoundary caches and handles
      // rapid seeks + async texture bake cancellation cleanly on dispose.
      for (final ms in [2600, 5200, 7800, 1200, 6100]) {
        backend.output.positions.add(Duration(milliseconds: ms));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'synced software background blur in LyricArtwork stays isolated in a RepaintBoundary',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('aonia-orbit-perf-');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        try {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final imgFile = File('${dir.path}/bg.png');
      // Minimal valid 1x1 PNG.
      imgFile.writeAsBytesSync(const <int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);

      final look = Appearance(directory: dir);
      addTearDown(look.dispose);
      await tester.runAsync(
        () => look.importAppBackground(imgFile.readAsBytesSync()),
      );
      look.setAppBackgroundBlur(16, persist: false);
      look.setLyricSyncAppBackground(LyricArt.orbitBackground, true);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: const CupertinoApp(
            home: LyricArtwork(
              slot: LyricArt.orbitBackground,
              fallback: ColoredBox(color: Color(0xff111827)),
            ),
          ),
        ),
      );
      await tester.pump();

      final blurFinder = find.byType(ImageFiltered);
      expect(blurFinder, findsOneWidget);
      final boundaryAncestor = find.ancestor(
        of: blurFinder,
        matching: find.byType(RepaintBoundary),
      );
      expect(boundaryAncestor, findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
