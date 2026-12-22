import 'dart:ui' as ui;

import 'package:aonia/features/social.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/cloud_pages.dart';
import 'package:aonia/ui/profile_card.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

const _surface = ValueKey('color-test-surface');

/// Sample the composited frame (including viewport, projection and clipping),
/// not just the gradient or the card's own paint layer.
Future<List<int>> _samples(
  WidgetTester tester,
  Finder target,
  List<Offset> points,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_surface),
  );
  final card = tester.renderObject<RenderBox>(target);
  final coords = points
      .map((p) => card.localToGlobal(p, ancestor: boundary))
      .toList();
  final frame = boundary.toImageSync();
  try {
    final pixels = await tester.runAsync(
      () => frame.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    return [
      for (final p in coords)
        for (var channel = 0; channel < 3; channel++)
          pixels!.getUint8(
            (p.dy.floor() * frame.width + p.dx.floor()) * 4 + channel,
          ),
    ];
  } finally {
    frame.dispose();
  }
}

Future<void> _render(WidgetTester tester, Widget child) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1120, 650);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CupertinoApp(
      theme: const CupertinoThemeData(brightness: Brightness.light),
      home: RepaintBoundary(
        key: _surface,
        child: ColoredBox(color: const Color(0xfff6f7fa), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'both ends of the FM gradient retain their color as the mouse crosses the card',
    (tester) async {
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await _render(
        tester,
        RecommendationPage(studio: studio, showHeading: false),
      );
      final surface = find.byKey(const ValueKey('mix-moving-card'));
      final rect = tester.getRect(surface);
      final offsets = [
        Offset(12, rect.height / 2),
        Offset(rect.width - 12, rect.height / 2),
      ];
      final original = await _samples(tester, surface, offsets);
      expect(original[3], greaterThan(original[0] + 20));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final dest in [
        rect.centerLeft + const Offset(2, 0),
        rect.centerRight - const Offset(2, 0),
        Offset.zero,
      ]) {
        await mouse.moveTo(dest);
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final actual = await _samples(tester, surface, offsets);
          for (var j = 0; j < actual.length; j++) {
            expect(
              actual[j],
              closeTo(original[j], 3),
              reason: 'pointer $dest frame $i channel $j',
            );
          }
        }
      }
      await mouse.removePointer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'scrolling a partially clipped avatar banner never tints profile details',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _render(
        tester,
        SingleChildScrollView(
          controller: scroll,
          child: const Column(
            children: [
              SizedBox(height: 48),
              ProfileCard(
                user: SocialUser(
                  '7',
                  '听众',
                  avatar: 'https://p3.music.126.net/fixture/avatar.jpg',
                  signature: '清晨的路',
                ),
                onArchive: null,
              ),
              SizedBox(height: 900),
            ],
          ),
        ),
      );
      final card = find.byKey(const ValueKey('profile-card-surface'));
      final width = tester.getSize(card).width;
      final samples = [Offset(width / 2, 142), Offset(width / 2, 200)];
      final baseline = await _samples(tester, card, samples);
      expect(baseline.skip(3), [255, 255, 255]);
      for (final y in [16.0, 48.0, 59.5, 98.0, 128.0, 175.0, 32.0, 0.0]) {
        scroll.jumpTo(y);
        await tester.pump();
        expect(
          await _samples(tester, card, samples),
          baseline,
          reason: 'scroll $y',
        );
      }
    },
  );
}
