import 'dart:math' as math;

import 'package:aonia/ui/liquid_surface.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

const _parts = [
  'cover',
  'previous',
  'play',
  'next',
  'title',
  'artist',
  'volume',
  'progress',
  'queue',
  'fullscreen',
];

Future<TestStudio> _start(
  WidgetTester tester, {
  bool phone = false,
  bool reduced = false,
}) async {
  if (!phone) {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
  final backend = TestStudio();
  await launch(
    tester,
    backend,
    size: phone ? const Size(360, 760) : const Size(1240, 816),
    reduced: reduced,
  );
  await tapKey(tester, 'track-cloud:101');
  return backend;
}

Map<String, Rect> _frame(WidgetTester tester, [String prefix = 'flight']) => {
  for (final name in _parts) name: tester.getRect(keyed('$prefix-$name')),
};

Future<void> _open(WidgetTester tester) async {
  await tester.tap(keyed('open-player'));
  await tester.pump();
}

void main() {
  for (final phone in [false, true]) {
    testWidgets(
      'scrubbing a ${phone ? "slim" : "wide"} rail seeks without a floating timestamp',
      (tester) async {
        final backend = await _start(tester, phone: phone);
        final rail = tester.getRect(keyed('mini-rail'));
        final drag = await tester.startGesture(
          rail.centerLeft + Offset(rail.width * .2, 0),
        );
        await drag.moveTo(rail.center);
        await tester.pump();
        await drag.moveTo(rail.centerLeft + Offset(rail.width * .74, 0));
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.descendant(
            of: keyed('mini-progress'),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
        final paint =
            tester.widget<CustomPaint>(keyed('mini-rail')).painter
                as GlassTrackPaint;
        expect(paint.fraction, closeTo(.74, .002));
        expect(paint.presence, greaterThan(.5));
        await drag.up();
        await tester.pumpAndSettle();
        expect(
          backend.output.calls.where((s) => s.startsWith('seek:')),
          hasLength(1),
        );
      },
    );
  }

  testWidgets('single paint ownership at each end of the player flight', (
    tester,
  ) async {
    await _start(tester);
    final start = tester.getRect(keyed('mini-rail'));
    await _open(tester);
    expect(
      tester.getRect(keyed('flight-progress')).width,
      closeTo(start.width, .001),
    );
    double opacity(String name) =>
        tester.widget<FadeTransition>(keyed(name)).opacity.value;
    for (final reverse in [false, true]) {
      if (reverse) {
        await tester.tap(keyed('close-sheet'));
        await tester.pump();
      }
      var owner = reverse ? 1.0 : 0.0;
      var switches = 0;
      var fadingTimes = 0;
      var previous = owner;
      Map<String, Rect>? last;
      for (int ms = 8; ms < 455; ms += 8) {
        await tester.pump(const Duration(milliseconds: 8));
        final frames = _frame(tester);
        final native = opacity('arrival-play');
        final times = opacity('progress-times');
        if (times > 0 && times < 1) fadingTimes++;
        expect(
          times,
          reverse
              ? lessThanOrEqualTo(previous)
              : greaterThanOrEqualTo(previous),
        );
        previous = times;
        for (final id in _parts) {
          final moving =
              tester.widget<Positioned>(keyed('flight-$id')).child as Opacity;
          expect(opacity('arrival-$id'), native, reason: '$id at ${ms}ms');
          expect(moving.opacity, anyOf(0.0, 1.0));
          expect(moving.opacity + native, 1);
          if (owner != native) {
            final target = tester.getRect(keyed('arrival-$id'));
            final rect = frames[id]!;
            expect(
              rect.center,
              offsetMoreOrLessEquals(target.center, epsilon: .01),
              reason: id,
            );
            expect(rect.width, closeTo(target.width, .01), reason: id);
            expect(
              rect.center,
              offsetMoreOrLessEquals(last![id]!.center, epsilon: .1),
              reason: id,
            );
          }
        }
        if (owner != native) switches++;
        owner = native;
        last = frames;
      }
      expect(switches, 1);
      expect(fadingTimes, greaterThan(3));
      await tester.pumpAndSettle();
    }
    expect(tester.getRect(keyed('mini-rail')), start);
  });

  testWidgets('the progress rail clears the transport on its way above it', (
    tester,
  ) async {
    await _start(tester);
    await _open(tester);
    for (var ms = 0; ms < 450; ms += 12) {
      final bar = tester.getRect(keyed('flight-progress'));
      for (final name in ['previous', 'play', 'next', 'title', 'artist']) {
        final button = tester.getRect(keyed('flight-$name'));
        expect(
          bar.overlaps(button),
          isFalse,
          reason: '$name at ${ms}ms, $bar versus $button',
        );
      }
      await tester.pump(const Duration(milliseconds: 12));
    }
    await tester.pumpAndSettle();
    await tapKey(tester, 'close-sheet');
  });

  testWidgets('glass samples the page and settles into the solid player', (
    tester,
  ) async {
    await _start(tester);
    final dock = tester.widget<LiquidSurface>(keyed('mini-glass'));
    final rect = tester.getRect(keyed('mini-glass'));
    expect(dock.opaque, isFalse);
    expect(dock.scene, isNotNull);
    expect(
      find.descendant(
        of: keyed('mini-glass'),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    await _open(tester);
    expect(tester.getRect(keyed('flight-surface')), rect);
    final shell = tester.widget<LiquidSurface>(keyed('flight-surface'));
    expect(shell.density, dock.density);
    expect(shell.diffusion, dock.diffusion);
    expect(shell.radius, rect.height / 2);
    expect(shell.expansion, 0);
    for (final id in ['more', 'elapsed', 'duration']) {
      expect(keyed('flight-$id'), findsOneWidget);
    }
    await tester.pump(const Duration(milliseconds: 102));
    expect(
      tester.widget<LiquidSurface>(keyed('flight-surface')).expansion,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    final sheet = tester.widget<LiquidSurface>(keyed('player-glass'));
    expect(sheet.opaque, isTrue);
    expect(keyed('flight-surface'), findsNothing);
    await tapKey(tester, 'close-sheet');
    expect(tester.getRect(keyed('mini-glass')), rect);
  });

  double heading(WidgetTester tester, String key) {
    final m = tester.widget<Transform>(keyed(key)).transform;
    return math.atan2(m[1], m[0]);
  }

  testWidgets(
    'arbitrary disc pose reaches zero continuously, then returns to its paused angle',
    (tester) async {
      final backend = await _start(tester);
      for (int i = 1; i <= 39; i++) {
        backend.output.positions.add(Duration(milliseconds: i * 120));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
      }
      final angle = heading(tester, 'disc-angle');
      expect(angle, greaterThan(1.4));
      await _open(tester);
      double flight() => heading(tester, 'flight-disc-angle');
      expect(flight(), closeTo(angle, .001));
      await tester.pump(const Duration(milliseconds: 100));
      expect(flight(), inExclusiveRange(0, angle));
      for (int i = 0; i < 9; i++) {
        for (final key in ['flight-artist', 'flight-title']) {
          final label = tester.widget<Text>(
            find.descendant(of: keyed(key), matching: find.byType(Text)),
          );
          expect(label.overflow, TextOverflow.fade);
          expect(label.softWrap, isFalse);
        }
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(flight(), closeTo(0, .03));
      await tester.pumpAndSettle();
      for (int i = 40; i <= 49; i++) {
        backend.output.positions.add(Duration(milliseconds: i * 120));
        await tester.pump(const Duration(milliseconds: 120));
      }
      await tester.tap(keyed('close-sheet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 432));
      expect(flight(), closeTo(angle, .03));
      await tester.pumpAndSettle();
      expect(heading(tester, 'disc-angle'), closeTo(angle, .001));
    },
  );

  testWidgets('minimized window does not accumulate background turns', (
    tester,
  ) async {
    final backend = await _start(tester);
    double angle() => heading(tester, 'disc-angle');
    backend.output.positions.add(const Duration(milliseconds: 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final anchor = angle();
    expect(anchor, greaterThan(0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    for (var i = 2; i <= 301; i++) {
      backend.output.positions.add(Duration(milliseconds: 120 * i));
    }
    await tester.pump(const Duration(seconds: 36));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(angle(), closeTo(anchor, .001));
    backend.output.positions.add(const Duration(milliseconds: 36240));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(angle() - anchor, inExclusiveRange(.01, .05));
  });

  testWidgets('playback scale reverses quickly and keeps controls stationary', (
    tester,
  ) async {
    await _start(tester);
    final original = tester.getRect(keyed('mini-play'));
    double scale() {
      final box = tester.renderObject<RenderBox>(keyed('disc-angle'));
      return box.getTransformTo(tester.renderObject(keyed('mini-cover')))[0];
    }

    expect(scale(), 1);
    await tester.tap(keyed('mini-play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 48));
    expect(scale(), inExclusiveRange(.86, 1));
    await tester.pump(const Duration(milliseconds: 86));
    expect(scale(), closeTo(.86, .001));
    await tapKey(tester, 'open-player');
    await tapKey(tester, 'close-sheet');
    expect(scale(), closeTo(.86, .001));
    await tester.tap(keyed('mini-play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 155));
    expect(scale(), closeTo(1, .001));
    expect(tester.getRect(keyed('mini-play')), original);
  });

  testWidgets('each desktop control travels out from the dock and back', (
    tester,
  ) async {
    await _start(tester);
    final source = _frame(tester, 'mini');
    await _open(tester);
    expect(keyed('mini-glass'), findsNothing);
    final first = _frame(tester);
    for (final name in _parts) {
      expect(
        first[name]!.center,
        offsetMoreOrLessEquals(source[name]!.center, epsilon: 1),
        reason: name,
      );
    }
    await tester.pump(const Duration(milliseconds: 70));
    final early = _frame(tester);
    expect(keyed('sheet-play').hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 65));
    final later = _frame(tester);
    for (final name in _parts) {
      expect(
        (early[name]!.center - source[name]!.center).distance,
        greaterThan(2),
        reason: name,
      );
      expect(
        (later[name]!.center - early[name]!.center).distance,
        greaterThan(2),
        reason: name,
      );
    }
    // The sleeve grows independently of the pause button. A translating
    // or uniformly scaled screenshot cannot satisfy this geometry.
    expect(
      early['cover']!.width / source['cover']!.width,
      greaterThan(early['play']!.width / source['play']!.width),
    );
    expect(early['cover']!.width, lessThan(later['cover']!.width));
    expect(early['play']!.width, lessThan(later['play']!.width));
    await tester.pumpAndSettle();
    expect(keyed('flight-play'), findsNothing);
    expect(keyed('sheet-play').hitTestable(), findsOneWidget);
    final targets = {
      'cover': 'desk-art',
      'play': 'sheet-play',
      'progress': 'playback-track',
      'volume': 'sheet-volume',
      'queue': 'sheet-queue',
      'fullscreen': 'sheet-fullscreen',
    }.map((name, key) => MapEntry(name, tester.getCenter(keyed(key))));
    await tester.tap(keyed('close-sheet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 5));
    final departing = _frame(tester);
    for (final entry in targets.entries) {
      expect(
        departing[entry.key]!.center,
        offsetMoreOrLessEquals(entry.value, epsilon: 2),
        reason: entry.key,
      );
    }
    await tester.pump(const Duration(milliseconds: 120));
    final returning = _frame(tester);
    for (final name in _parts) {
      expect(
        (returning[name]!.center - source[name]!.center).distance,
        lessThan((departing[name]!.center - source[name]!.center).distance),
        reason: name,
      );
    }
    await tester.pumpAndSettle();
    expect(_frame(tester, 'mini'), source);
    expect(keyed('flight-cover'), findsNothing);
    expect(keyed('mini-play').hitTestable(), findsOneWidget);
  });

  testWidgets('back during opening reverses in place and releases the dock', (
    tester,
  ) async {
    await _start(tester);
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 85));
    final before = _frame(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(_frame(tester), before);
    await tester.pump(const Duration(milliseconds: 34));
    expect(
      tester.getSize(keyed('flight-cover')).width,
      lessThan(before['cover']!.width),
    );
    await tester.pumpAndSettle();
    expect(keyed('mini-play').hitTestable(), findsOneWidget);
    await tapKey(tester, 'open-player');
    expect(keyed('sheet-play').hitTestable(), findsOneWidget);
    await tapKey(tester, 'close-sheet');
  });

  testWidgets('a narrow dock transfers only its visible controls', (
    tester,
  ) async {
    await _start(tester, phone: true);
    final source = tester.getRect(keyed('mini-cover'));
    final pause = tester.getCenter(keyed('mini-play'));
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 70));
    for (final name in ['volume', 'fullscreen', 'previous', 'next']) {
      expect(keyed('flight-$name'), findsNothing);
    }
    final cover = tester.getRect(keyed('flight-cover'));
    expect(cover.width, greaterThan(source.width));
    expect(cover.left, greaterThanOrEqualTo(0));
    expect(cover.right, lessThanOrEqualTo(360));
    expect(tester.getCenter(keyed('flight-play')).dx, lessThan(pause.dx));
    await tester.pumpAndSettle();
    final destination = find.descendant(
      of: keyed('sheet-cover'),
      matching: find.byType(RecordArt),
    );
    expect(cover.width, lessThan(tester.getSize(destination).width));
    await tapKey(tester, 'close-sheet');
    expect(tester.getRect(keyed('mini-cover')), source);
  });

  testWidgets(
    'changing tracks during flight updates the art, title and transport',
    (tester) async {
      final backend = await _start(tester);
      await _open(tester);
      await tester.pump(const Duration(milliseconds: 54));
      final studio = tester
          .widget<PlayerSheet>(find.byType(PlayerSheet))
          .studio;
      await studio.skip(1);
      await studio.togglePlayback();
      await tester.pump(const Duration(milliseconds: 24));
      expect(backend.played.last, 'cloud:102');
      final art = find.descendant(
        of: keyed('flight-cover'),
        matching: find.byType(RecordArt),
      );
      expect(tester.widget<RecordArt>(art).track.id, 'cloud:102');
      expect(
        find.descendant(of: keyed('flight-title'), matching: find.text('岛屿')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: keyed('flight-play'),
          matching: find.byIcon(CupertinoIcons.play_fill),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'close-sheet');
      expect(tester.widget<Text>(keyed('mini-title')).data, '岛屿');
      await tapKey(tester, 'mini-play');
      expect(backend.output.calls, contains('resume'));
    },
  );

  testWidgets('reduced motion skips both flights and restores the controls', (
    tester,
  ) async {
    await _start(tester, reduced: true);
    await _open(tester);
    expect(keyed('flight-cover'), findsNothing);
    expect(keyed('sheet-play').hitTestable(), findsOneWidget);
    await tester.tap(keyed('close-sheet'));
    await tester.pump();
    expect(keyed('flight-play'), findsNothing);
    await tester.pumpAndSettle();
    expect(keyed('mini-play').hitTestable(), findsOneWidget);
  });
}
