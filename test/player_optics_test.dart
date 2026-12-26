import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/liquid_surface.dart';
import 'package:aonia/ui/water_scene.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScenePattern extends CustomPainter {
  const _ScenePattern(this.phase);
  final int phase;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffeef2f5), BlendMode.src);
    if (phase < 0) return;
    final blue = Paint()..color = const Color(0xff224281);
    for (int left = phase; left < size.width; left += 14) {
      canvas.drawRect(Rect.fromLTWH(left.toDouble(), 0, 6, size.height), blue);
    }
  }

  @override
  bool shouldRepaint(_ScenePattern old) => old.phase != phase;
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'opaque player keeps the same pixels over black and white in ${brightness.name}',
      (tester) async {
        final frame = GlobalKey();
        const width = 340;
        Future<ByteData> render(Color underlay) async {
          await tester.pumpWidget(
            CupertinoApp(
              theme: CupertinoThemeData(brightness: brightness),
              home: Center(
                child: RepaintBoundary(
                  key: frame,
                  child: SizedBox(
                    width: width.toDouble(),
                    height: 72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: underlay),
                        const LiquidSurface.opaque(
                          radius: 999,
                          child: SizedBox.expand(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          return (await tester.runAsync(() async {
            final boundary =
                frame.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage();
            try {
              return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
            } finally {
              image.dispose();
            }
          }))!;
        }

        final white = await render(const Color(0xffffffff));
        final black = await render(const Color(0xff000000));
        expect(white.getUint32(0), isNot(black.getUint32(0)));
        for (final y in [2, 16, 36, 56, 69]) {
          for (int x = 36; x < width - 36; x += 7) {
            final offset = (y * width + x) * 4;
            expect(white.getUint32(offset), black.getUint32(offset));
          }
        }
        expect(
          white.getUint8((36 * width + width ~/ 2) * 4),
          brightness == Brightness.light ? greaterThan(220) : lessThan(65),
        );
      },
    );

    testWidgets(
      'native window paints up to its clip without an outline in ${brightness.name}',
      (tester) async {
        final frame = GlobalKey();
        const width = 190.0;
        await tester.pumpWidget(
          CupertinoApp(
            theme: CupertinoThemeData(brightness: brightness),
            home: Center(
              child: RepaintBoundary(
                key: frame,
                child: SizedBox(
                  width: width,
                  height: 120,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Color(0xff121212)),
                      LiquidSurface(
                        radius: 36,
                        windowFrame: true,
                        panel: true,
                        density: .68,
                        child: const SizedBox.expand(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final data = (await tester.runAsync(() async {
          final boundary =
              frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final shot = await boundary.toImage();
          try {
            return (await shot.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          } finally {
            shot.dispose();
          }
        }))!;
        int red(int x, int y) => data.getUint8(4 * (width.toInt() * y + x));
        expect(
          (red(95, 0) - red(95, 4)).abs(),
          lessThan(4),
          reason: 'no white stroke at the straight top edge',
        );
        for (final y in [4, 115]) {
          expect(
            (red(6, y) - red(35, y)).abs(),
            lessThan(6),
            reason: 'glass bleeds beneath the native corner instead of exposing dark artwork',
          );
        }
      },
    );
  }
  for (final style in ['compact', 'large', 'mini-player']) {
    final panel = style == 'large';
    testWidgets(
      'the $style glass surface bends live edges, diffuses the center and has no rectangular shadow',
      (tester) async {
        final frame = GlobalKey(), link = WaterSceneLink();
        final phase = ValueNotifier(0), enabled = ValueNotifier(false);
        final original = debugDisableShadows;
        debugDisableShadows = false;
        addTearDown(() {
          debugDisableShadows = original;
          phase.dispose();
          enabled.dispose();
          link.dispose();
        });
        final height = panel ? 162.0 : 68.0;
        const width = 350;
        await tester.pumpWidget(
          CupertinoApp(
            home: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: frame,
                child: SizedBox(
                  width: width.toDouble(),
                  height: height + 68,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: WaterScene(
                          link: link,
                          child: ValueListenableBuilder(
                            valueListenable: phase,
                            builder: (_, value, _) =>
                                CustomPaint(painter: _ScenePattern(value)),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 28,
                        right: 28,
                        top: 26,
                        height: height,
                        child: ValueListenableBuilder(
                          valueListenable: enabled,
                          builder: (_, active, _) => style == 'mini-player'
                              ? LiquidSurface.player(
                                  scene: active ? link : null,
                                  radius: 999,
                                  child: const SizedBox.expand(),
                                )
                              : LiquidSurface(
                                  scene: active ? link : null,
                                  radius: panel ? 40 : 34,
                                  panel: panel,
                                  diffusion: panel ? 32 : 11,
                                  density: panel ? .62 : .28,
                                  child: const SizedBox.expand(),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        Future<Uint8List> read() async {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 45)),
          );
          for (var iteration = 0; iteration < 5; iteration++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          return (await tester.runAsync(() async {
            final boundary =
                frame.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final shot = await boundary.toImage();
            try {
              final data = (await shot.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              return data.buffer.asUint8List(
                data.offsetInBytes,
                data.lengthInBytes,
              );
            } finally {
              shot.dispose();
            }
          }))!;
        }

        int red(Uint8List data, int column, int row) =>
            data[(row * width + column) * 4];
        final diffused = await read();
        enabled.value = true;
        final refracted = await read();
        phase.value = 7;
        final shifted = await read();
        var changedRim = 0, changingWithScene = 0;
        for (int row = 28; row < 34; row++) {
          for (int column = 85; column < 265; column++) {
            if ((red(refracted, column, row) - red(diffused, column, row))
                    .abs() >
                20) {
              changedRim++;
            }
            if ((red(refracted, column, row) - red(shifted, column, row))
                    .abs() >
                28) {
              changingWithScene++;
            }
          }
        }
        if (style == 'mini-player') {
          expect(
            changedRim,
            0,
            reason: 'frosted mini-player rim omits the optical lens band',
          );
        } else {
          expect(changedRim, greaterThan(65));
          expect(changingWithScene, greaterThan(65));
        }
        final middle = 26 + height ~/ 2;
        final center = [
          for (int column = 120; column < 163; column++)
            red(refracted, column, middle),
        ]..sort();
        expect(
          center.last - center.first,
          lessThan(18),
          reason: 'fine text behind the glass should be diffused',
        );
        phase.value = -1;
        final shadow = await read();
        if (style == 'mini-player') {
          expect(
            (red(shadow, width ~/ 2, middle) -
                    red(refracted, width ~/ 2, middle))
                .abs(),
            greaterThan(20),
            reason: 'frosted mini-player still diffuses the live scene beneath',
          );
        }
        final outside = red(shadow, 2, 2);
        expect(
          (red(shadow, 29, 27) - outside).abs(),
          lessThan(5),
          reason: 'corners outside the silhouette stay clear',
        );
        expect(
          red(shadow, width ~/ 2, 26 + height.toInt() + 2),
          lessThan(outside - 2),
          reason: 'the contact shadow must extend below the widget bounds',
        );
        expect(
          (red(shadow, 27, middle) - red(shadow, 26, middle)).abs(),
          lessThan(8),
          reason: 'no hard rectangular cutoff',
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'stationary mini player has no dark cast shadow bleed, bevel banding, or shader centerline NaN',
    (tester) async {
      final original = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = original);
      await tester.binding.setSurfaceSize(const Size(600, 160));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.view.devicePixelRatio = 1.25;
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<(int, Uint8List)> render(GlassFinish finish, Color bg) async {
        final appearance = Appearance()..finish = finish;
        final frame = GlobalKey();
        final link = WaterSceneLink();
        await tester.pumpWidget(
          AppearanceScope(
            appearance: appearance,
            child: CupertinoApp(
              theme: const CupertinoThemeData(brightness: Brightness.light),
              home: Align(
                alignment: Alignment.topLeft,
                child: RepaintBoundary(
                  key: frame,
                  child: SizedBox(
                    width: 600,
                    height: 160,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: WaterScene(
                            link: link,
                            child: ColoredBox(color: bg),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          right: 20,
                          top: 50,
                          height: 86,
                          child: LiquidSurface.player(
                            scene: link,
                            radius: 999,
                            child: const SizedBox.expand(),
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
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final result = (await tester.runAsync(() async {
          final b =
              frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final shot = await b.toImage(pixelRatio: 1.25);
          try {
            final data = (await shot.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            return (
              shot.width,
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
          } finally {
            shot.dispose();
          }
        }))!;
        await tester.pumpWidget(const SizedBox.shrink());
        link.dispose();
        appearance.dispose();
        return result;
      }

      // 1. Balanced finish over #f6f7fa: no grey silhouette bleed and smooth top rim.
      final (w, balanced) = await render(
        GlassFinish.balanced,
        const Color(0xfff6f7fa),
      );
      int luma(Uint8List data, int x, int y) {
        final i = (y * w + x) * 4;
        return (0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2])
            .round();
      }

      final x = (w * 0.70).round();
      // Center of the capsule (y = (50 + 43) * 1.25 = 116) must not be darkened
      // by an unblurred BoxShadow.scale(0) silhouette.
      expect(luma(balanced, x, 116), greaterThan(235));
      // Inside the top edge (y = 63..74), no sharp inner dark trough or bevel step.
      final edgeProfile = [for (var y = 63; y <= 74; y++) luma(balanced, x, y)];
      for (var i = 1; i < edgeProfile.length - 1; i++) {
        final dip =
            ((edgeProfile[i - 1] + edgeProfile[i + 1]) / 2) - edgeProfile[i];
        expect(
          dip.abs(),
          lessThan(4),
          reason: 'unexpected banding/hairline around y=${63 + i}: $edgeProfile',
        );
      }

      // 2. Airy (liquid) finish over dark slate: centerline must not turn white from atan(0, 0).
      final (_, airy) = await render(
        GlassFinish.airy,
        const Color(0xff2a303c),
      );
      expect(luma(airy, (w * 0.5).round(), 116), lessThan(120));
    },
  );
}
