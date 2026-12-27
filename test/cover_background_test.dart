import 'dart:ui' as ui;

import 'package:aonia/ui/album_backdrop.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/glass_nav.dart';
import 'package:aonia/ui/liquid_surface.dart';
import 'package:aonia/ui/water_scene.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as bitmap;

Future<Uint8List> pixels(WidgetTester tester, GlobalKey key) async {
  final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final data = await tester.runAsync(() async {
    final image = await box.toImage();
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List();
    } finally {
      image.dispose();
    }
  });
  return data!;
}

void main() {
  testWidgets(
    'attached player and navigation glass react to all three finishes',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final look = Appearance();
      final scene = WaterSceneLink();
      final shot = GlobalKey();
      addTearDown(look.dispose);
      addTearDown(scene.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Center(
              child: RepaintBoundary(
                key: shot,
                child: SizedBox(
                  width: 360,
                  height: 170,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: WaterScene(
                          link: scene,
                          child: const ColoredBox(color: Color(0xff134276)),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        left: 40,
                        right: 40,
                        height: 74,
                        child: LiquidSurface.player(
                          scene: scene,
                          bottomFlat: true,
                          radius: 40,
                          child: const SizedBox.expand(),
                        ),
                      ),
                      Positioned(
                        top: 68,
                        left: 10,
                        right: 10,
                        child: GlassNav(
                          index: 0,
                          onSelect: (_) {},
                          scene: scene,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      final player = <int>[], rail = <int>[];
      for (final finish in GlassFinish.values) {
        look.change(Brightness.light, look.tint, material: finish);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        final bytes = await pixels(tester, shot);
        player.add(bytes[(42 * 360 + 180) * 4]);
        rail.add(bytes[(113 * 360 + 180) * 4]);
      }
      for (final values in [player, rail]) {
        expect(
          values[1] - values[0],
          greaterThan(10),
          reason: values.toString(),
        );
        expect(
          values[2] - values[1],
          greaterThan(10),
          reason: values.toString(),
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('light orbit keeps the original veil over busy artwork', (
    tester,
  ) async {
    final shot = GlobalKey();
    await tester.pumpWidget(
      CupertinoApp(
        theme: const CupertinoThemeData(brightness: Brightness.light),
        home: RepaintBoundary(
          key: shot,
          child: const AlbumBackdrop(
            art: null,
            focus: true,
            classicOrbit: true,
            illustrated: true,
            artwork: ColoredBox(color: Color(0xff000000)),
          ),
        ),
      ),
    );
    final data = await pixels(tester, shot);
    // The middle stop of the 1.7.8 veil is 78% paper over the cover.
    final paper = palette(tester.element(find.byType(AlbumBackdrop))).paper;
    final center = (300 * 800 + 400) * 4;
    for (final (index, channel) in [paper.r, paper.g, paper.b].indexed) {
      expect(data[center + index], closeTo(channel * 255 * .78, 2));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('light stage keeps a saturated cover free from white film', (
    tester,
  ) async {
    final shot = GlobalKey();
    await tester.pumpWidget(
      CupertinoApp(
        home: RepaintBoundary(
          key: shot,
          child: const AlbumBackdrop(
            art: null,
            focus: true,
            illustrated: true,
            artwork: ColoredBox(color: Color(0xff00bbff)),
          ),
        ),
      ),
    );
    final data = await pixels(tester, shot);
    expect(data[(300 * 800 + 400) * 4], lessThan(12));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'changing covers keeps the old pixels until decode, without notifying theme',
    (tester) async {
      final look = Appearance()..appBackgroundMode = AppBackgroundMode.cover;
      addTearDown(look.dispose);
      var themeChanges = 0;
      look.addListener(() => themeChanges++);
      MemoryImage art(int red, int blue) => MemoryImage(
        bitmap.encodePng(
          bitmap.Image(width: 24, height: 24)
            ..clear(bitmap.ColorRgb8(red, 0, blue)),
        ),
      );
      final a = art(255, 0), b = art(0, 255);
      look.setTrackCoverBackground('a', a);
      final shot = GlobalKey();
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Center(
              child: RepaintBoundary(
                key: shot,
                child: const SizedBox.square(
                  dimension: 140,
                  child: AppWallpaper(),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> waitForImage(int count) async {
        for (var i = 0; i < 80; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          if (find.byType(RawImage).evaluate().length == count) return;
        }
        fail('image did not become visible');
      }

      await waitForImage(1);
      await tester.pumpAndSettle();
      final center = (70 * 140 + 70) * 4;
      final original = await pixels(tester, shot);
      expect(original[center], greaterThan(240));
      expect(original[center + 1], lessThan(12));
      look.setTrackCoverBackground('b', b);
      await tester.pump();
      final pending = await pixels(tester, shot);
      expect(pending[center], greaterThan(240));
      await waitForImage(2);
      await tester.pump(const Duration(milliseconds: 150));
      final blend = await pixels(tester, shot);
      expect(blend[center], greaterThan(40));
      expect(blend[center + 2], greaterThan(40));
      expect(blend[center + 1], lessThan(12));
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsOneWidget);
      final end = await pixels(tester, shot);
      expect(end[center + 2], greaterThan(240));
      expect(end[center], lessThan(12));
      expect(themeChanges, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
