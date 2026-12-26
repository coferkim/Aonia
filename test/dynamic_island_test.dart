import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/dynamic_island.dart';
import 'package:aonia/ui/floating_wire.dart';
import 'package:aonia/ui/record_sleeve.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

Finder keyed(String key) => find.byKey(ValueKey(key));

void main() {
  late ValueNotifier<Timeline> timeline;
  late List<bool> expanded;
  late List<IslandRegion> regions;
  late List<(String, int?)> controls;
  late bool closed;

  setUp(() {
    timeline = ValueNotifier((
      position: const Duration(seconds: 170),
      total: const Duration(seconds: 221),
    ));
    expanded = [];
    regions = [];
    controls = [];
    closed = false;
  });
  tearDown(() => timeline.dispose());

  Future<void> show(
    WidgetTester tester, {
    bool playing = true,
    bool closing = false,
    bool calm = false,
    bool active = true,
    double width = 400,
  }) async {
    await tester.pumpWidget(
      CupertinoApp(
        theme: const CupertinoThemeData(brightness: Brightness.dark),
        home: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: 206,
            child: MediaQuery(
              data: MediaQueryData(
                disableAnimations: calm,
                textScaler: TextScaler.linear(width < 400 ? 2 : 1),
              ),
              child: DynamicIslandSurface(
                data: FloatingState(
                  title: 'Entropy' * 12,
                  artist: 'Beach Bunny' * 9,
                  track: 'track-a',
                  previous: true,
                  next: true,
                  playing: playing,
                ),
                timeline: timeline,
                shown: true,
                active: active,
                closing: closing,
                onClosed: () => closed = true,
                onExpanded: expanded.add,
                onRegion: regions.add,
                onControl: (action, ms) => controls.add((action, ms)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Path silhouette(WidgetTester tester) {
    final clip = keyed('island-silhouette');
    return tester.widget<ClipPath>(clip).clipper!.getClip(tester.getSize(clip));
  }

  testWidgets('panel clears the edge without moving its content or shrinking', (
    tester,
  ) async {
    await show(tester);
    await tester.pumpAndSettle();
    expect(
      silhouette(tester).getBounds(),
      const Rect.fromLTWH(0, 12, 400, 194),
    );
    expect(silhouette(tester).contains(const Offset(390, 180)), isTrue);
    expect(silhouette(tester).contains(const Offset(399, 180)), isFalse);
    expect(silhouette(tester).contains(const Offset(10, 180)), isTrue);
    expect(silhouette(tester).contains(const Offset(1, 180)), isFalse);
    final panel = tester.getRect(keyed('desktop-dynamic-island-expanded'));
    expect(panel, const Rect.fromLTWH(200, 12, 400, 194));
    expect(
      tester.getRect(keyed('island-cover')).shift(-panel.topLeft),
      const Rect.fromLTWH(24, 22, 64, 64),
    );
    expect(
      tester.getRect(keyed('island-progress')).shift(-panel.topLeft),
      const Rect.fromLTWH(60, 94, 275, 30),
    );
    for (final (key, x) in [
      ('previous', 122.0),
      ('toggle', 200.0),
      ('next', 278.0),
    ]) {
      expect(
        tester.getCenter(keyed('island-$key')) - panel.topLeft,
        Offset(x, 152),
      );
    }
    await tester.tapAt(panel.topLeft + const Offset(357, 152));
    expect(controls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('round ends, stationary edge hover and a continuous top gap', (
    tester,
  ) async {
    await show(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pumpAndSettle();
    final handle = silhouette(tester);
    expect(handle.getBounds(), const Rect.fromLTWH(134, 0, 132, 15));
    expect(handle.contains(const Offset(200, 0)), isTrue);
    expect(handle.contains(const Offset(200, 14.5)), isTrue);
    expect(handle.contains(const Offset(134, 14)), isFalse);
    expect(handle.contains(const Offset(150, 14)), isTrue);
    expect(handle.contains(const Offset(141, 12)), isTrue);
    expect(handle.contains(const Offset(136, 13)), isFalse);
    expect(handle.contains(const Offset(134.5, 14.5)), isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(0, 100));
    await mouse.moveTo(const Offset(50, 100));
    await mouse.moveTo(const Offset(465, 100));
    await tester.pump();
    expect(expanded.last, isFalse);
    await mouse.moveTo(const Offset(400, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(silhouette(tester).getBounds().top, inExclusiveRange(0, 12));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(expanded, [true, false, true]);
    expect(regions.last, IslandRegion.expanded);
    await mouse.moveTo(const Offset(400, 10));
    await mouse.moveTo(const Offset(400, 164));
    await tester.pump(const Duration(seconds: 1));
    expect(expanded.last, isTrue);
    await mouse.moveTo(const Offset(300, 6));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(regions.last, IslandRegion.compact);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'top edge opens, 500 ms leave delay, re-entry interrupts collapse',
    (tester) async {
      await show(tester);
      await tester.pump(const Duration(milliseconds: 380));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      const top = Offset(400, 1), outside = Offset(650, 330);
      await mouse.addPointer(location: top);
      await mouse.moveTo(const Offset(400, 72));
      await tester.pump(const Duration(seconds: 1));
      expect(expanded, [true]);
      await mouse.moveTo(outside);
      await tester.pump(const Duration(milliseconds: 499));
      expect(expanded, [true]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(expanded, [true, false]);
      await tester.pump(const Duration(milliseconds: 80));
      await mouse.moveTo(top);
      await tester.pumpAndSettle();
      expect(expanded, [true, false, true]);
      expect(regions, isNot(contains(IslandRegion.compact)));
      expect(regions.last, IslandRegion.expanded);
      expect(keyed('island-toggle').hitTestable(), findsOneWidget);
      await mouse.moveTo(outside);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(regions.last, IslandRegion.compact);
      expect(keyed('desktop-dynamic-island-collapsed'), findsOneWidget);
      expect(keyed('island-toggle'), findsNothing);
      await mouse.moveTo(const Offset(400, 50));
      expect(expanded.last, isFalse);
      await mouse.moveTo(top);
      await tester.pumpAndSettle();
      expect(expanded.last, isTrue);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'fullscreen suppression hides an expanded island at compact size',
    (tester) async {
      await show(tester);
      await tester.pumpAndSettle();
      expect(expanded, [true]);
      await show(tester, active: false);
      await tester.pumpAndSettle();
      expect(expanded, [true, false]);
      expect(regions.last, IslandRegion.compact);
      expect(
        silhouette(tester).getBounds(),
        const Rect.fromLTWH(134, 0, 132, 15),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'narrow panel, labels, scrub, transport, animated icon swap and close',
    (tester) async {
      await show(tester, width: 270);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('2:50'), findsOneWidget);
      expect(find.text('-0:51'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.pause_fill), findsOneWidget);
      final track = tester.getRect(keyed('island-progress'));
      await tester.tapAt(track.center);
      await tester.pump();
      expect(controls.single, ('seek', 110500));
      final drag = await tester.startGesture(
        track.centerLeft + const Offset(2, 0),
      );
      await drag.moveTo(track.center);
      await drag.moveTo(track.centerRight + const Offset(65, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(expanded.last, isTrue);
      await drag.up();
      await tester.pump();
      expect(controls.last, ('seek', 221000));
      expect(keyed('island-output'), findsNothing);
      expect(find.bySemanticsLabel('音频输出设置'), findsNothing);
      for (final name in ['previous', 'toggle', 'next']) {
        await tester.tap(keyed('island-$name'));
        await tester.pump();
        expect(controls.last, (name, null));
      }
      await show(tester, playing: false, width: 270);
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byIcon(CupertinoIcons.play_fill), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.pause_fill), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 130));
      expect(find.byIcon(CupertinoIcons.pause_fill), findsNothing);
      await show(tester, closing: true, width: 270);
      expect(closed, isFalse);
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'auto compact after opening, reduced motion and fresh progress on re-entry',
    (tester) async {
      await show(tester, calm: true);
      await tester.pump(const Duration(milliseconds: 501));
      await tester.pump();
      expect(regions.last, IslandRegion.compact);
      expect(keyed('island-progress'), findsNothing);
      timeline.value = (
        position: const Duration(seconds: 42),
        total: const Duration(minutes: 2),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(700, 500));
      await mouse.moveTo(const Offset(400, 2));
      await tester.pump();
      expect(find.text('0:42'), findsOneWidget);
      expect(find.text('-1:18'), findsOneWidget);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('caption arrow stays down while compact and can close', (
    tester,
  ) async {
    final bridge = DynamicIslandBridge.instance;
    addTearDown(bridge.close);
    await tester.pumpWidget(
      const CupertinoApp(home: Center(child: IslandButton())),
    );
    expect(find.byIcon(CupertinoIcons.arrowtriangle_up_fill), findsOneWidget);
    bridge.enabled.value = true;
    await tester.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.arrowtriangle_down_fill), findsOneWidget);
    await tester.tap(keyed('dynamic-island-button'));
    await tester.pumpAndSettle();
    expect(bridge.enabled.value, isFalse);
    expect(find.byIcon(CupertinoIcons.arrowtriangle_up_fill), findsOneWidget);
  });

  testWidgets(
    'sample-driven dock disc stops scheduling frames between decoder samples',
    (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: RecordRotation(
            playing: true,
            timeline: timeline,
            periodMs: 18000,
            followSamples: true,
            child: const SizedBox.square(dimension: 44),
          ),
        ),
      );
      await tester.pumpAndSettle();
      timeline.value = (
        position: const Duration(milliseconds: 170120),
        total: timeline.value.total,
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(
        tester.widget<Transform>(keyed('vinyl-rotation')).transform[1],
        closeTo(.04188, .001),
      );
    },
  );
}
