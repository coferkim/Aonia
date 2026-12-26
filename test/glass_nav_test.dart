import 'package:aonia/ui/glass_nav.dart';
import 'package:aonia/ui/nav_geometry.dart';
import 'package:aonia/ui/water_scene.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const width = 350.0;
  final slot = NavGeometry.slot(width);
  final lens = find.byKey(const ValueKey('glass-lens'));
  final rail = find.byKey(const ValueKey('glass-rail'));
  Finder tab(int index) => find.byKey(ValueKey('nav-$index'));

  Future<ValueNotifier<int>> show(
    WidgetTester tester, {
    int initial = 0,
    bool reduced = false,
    bool high = false,
    ValueChanged<int>? onSelect,
  }) async {
    final selected = ValueNotifier(initial), scene = WaterSceneLink();
    addTearDown(selected.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced, highContrast: high),
          child: Center(
            child: SizedBox(
              width: width,
              child: ValueListenableBuilder<int>(
                valueListenable: selected,
                builder: (_, value, child) => GlassNav(
                  index: value,
                  onSelect: (index) {
                    selected.value = index;
                    onSelect?.call(index);
                  },
                  scene: scene,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return selected;
  }

  testWidgets(
    'each tab keeps its label; lens encloses both selected glyph and text',
    (tester) async {
      final selected = await show(tester);
      for (int index = 0; index < 4; index++) {
        await tester.tap(tab(index));
        await tester.pumpAndSettle();
        expect(selected.value, index);
        final rect = tester.getRect(lens);
        expect(tester.getRect(rail).top - rect.top, closeTo(6, .1));
        expect(rect.bottom - tester.getRect(rail).bottom, closeTo(6, .1));
        for (final finder in [
          find.byKey(ValueKey('nav-glyph-$index')),
          find.descendant(of: tab(index), matching: find.byType(Text)),
        ]) {
          final item = tester.getRect(finder);
          expect(
            rect.contains(item.topLeft) && rect.contains(item.bottomRight),
            isTrue,
          );
        }
        expect(
          tester.widget<Semantics>(tab(index)).properties.selected,
          isTrue,
        );
        expect(find.byType(Text), findsNWidgets(4));
      }
    },
  );
  for (final end in [0, 3]) {
    testWidgets(
      'edge $end compresses first, then drags the dock and springs home',
      (tester) async {
        final selected = await show(tester, initial: end);
        final sign = end == 0 ? -1.0 : 1.0,
            resting = tester.getRect(lens),
            home = tester.getCenter(tab(1));
        final finger = await tester.startGesture(tester.getCenter(tab(end)));
        await finger.moveBy(Offset(18 * sign, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 190));
        expect(tester.getSize(lens).height, greaterThan(resting.height));
        expect(tester.getSize(lens).width, lessThan(resting.width));
        expect(tester.getCenter(tab(1)), home);
        await finger.moveBy(Offset(130 * sign, 0));
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          (tester.getCenter(tab(1)).dx - home.dx) * sign,
          inExclusiveRange(0, 14),
        );
        expect(selected.value, end);
        await finger.up();
        await tester.pumpAndSettle();
        expect(tester.getCenter(tab(1)), home);
        expect(tester.getRect(lens), resting);
      },
    );
  }
  testWidgets(
    'the lens trails a mouse, catches it at rest, ignores a second finger and cancels',
    (tester) async {
      final commits = <int>[];
      await show(tester, onSelect: commits.add);
      final start = tester.getCenter(lens);
      final mouse = await tester.startGesture(
        start + const Offset(12, 0),
        kind: PointerDeviceKind.mouse,
        pointer: 4,
      );
      await mouse.moveBy(Offset(slot * 1.5, 0));
      await tester.pump();
      final target = start.dx + slot * 1.5;
      expect(tester.getCenter(lens).dx, closeTo(start.dx, .1));
      await tester.pump(const Duration(milliseconds: 32));
      final early = tester.getCenter(lens).dx;
      expect(early, inExclusiveRange(start.dx + 2, target - 20));
      await tester.pump(const Duration(milliseconds: 64));
      expect(tester.getCenter(lens).dx, inExclusiveRange(early, target - 4));
      await tester.pump(const Duration(milliseconds: 550));
      expect(tester.getCenter(lens).dx, closeTo(target, .1));
      final other = await tester.startGesture(
        tester.getCenter(tab(3)),
        pointer: 5,
      );
      await other.up();
      expect(commits, isEmpty);
      await mouse.cancel();
      await tester.pumpAndSettle();
      expect(tester.getCenter(lens), start);
      expect(commits, isEmpty);
    },
  );
  testWidgets(
    'a spring can be re-grabbed, reversed and retargeted externally',
    (tester) async {
      final selected = await show(tester);
      await tester.tap(tab(3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      final moving = tester.getCenter(lens);
      expect(moving.dx, lessThan(tester.getCenter(tab(3)).dx));
      final finger = await tester.startGesture(moving);
      await tester.pump();
      expect(tester.getCenter(lens).dx, closeTo(moving.dx, .1));
      await finger.moveBy(const Offset(-32, 0));
      await tester.pump();
      expect(tester.getCenter(lens).dx, closeTo(moving.dx, .1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getCenter(lens).dx, greaterThan(moving.dx));
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        tester.getCenter(lens).dx,
        inExclusiveRange(moving.dx - 32, moving.dx),
      );
      selected.value = 1;
      await tester.pumpAndSettle();
      await finger.up();
      await tester.pumpAndSettle();
      expect(selected.value, 1);
      expect(tester.getCenter(lens).dx, tester.getCenter(tab(1)).dx);
    },
  );
  testWidgets('a fast release picks the mouse target, not the lagging lens', (
    tester,
  ) async {
    final commits = <int>[];
    await show(tester, onSelect: commits.add);
    final start = tester.getCenter(lens);
    final mouse = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(Offset(slot * 2, 0));
    await mouse.up();
    expect(commits, [2]);
    expect(tester.getCenter(lens), start);
    await tester.pumpAndSettle();
    expect(tester.getCenter(lens), tester.getCenter(tab(2)));
  });
  testWidgets(
    'pressing the protruding portion inflates the lens without clipping',
    (tester) async {
      await show(tester);
      final resting = tester.getRect(lens), shell = tester.getRect(rail);
      final mouse = await tester.startGesture(
        Offset(resting.center.dx, shell.top - 3),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final pressed = tester.getRect(lens);
      expect(pressed.top, lessThan(resting.top - 2));
      expect(pressed.bottom, greaterThan(resting.bottom + 2));
      final hitArea = tester.getRect(tab(0));
      expect(
        hitArea.contains(pressed.topCenter) &&
            hitArea.contains(pressed.bottomCenter),
        isTrue,
      );
      await mouse.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(lens), resting);
    },
  );
  for (final reduced in [false, true]) {
    testWidgets('hover gives independent feedback, reduced motion: $reduced', (
      tester,
    ) async {
      final commits = <int>[];
      final selected = await show(
        tester,
        onSelect: commits.add,
        reduced: reduced,
      );
      double hover(int index) => tester
          .widget<Opacity>(find.byKey(ValueKey('nav-hover-$index')))
          .opacity;
      Rect glyph(int index) =>
          tester.getRect(find.byKey(ValueKey('nav-glyph-$index')));
      final glyphBefore = glyph(1), rest = tester.getRect(lens);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(tab(1)));
      await tester.pump();
      if (!reduced) expect(hover(1), 0);
      await tester.pump(const Duration(milliseconds: 45));
      expect(hover(1), reduced ? equals(1) : inExclusiveRange(0, .20));
      expect(glyph(1).size, glyphBefore.size);
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 80));
        expect(hover(1), inExclusiveRange(.4, .6));
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        final reversal = hover(1);
        expect(reversal, inExclusiveRange(.4, .6));
        await tester.pump(const Duration(milliseconds: 50));
        expect(hover(1), inExclusiveRange(.2, reversal));
        await mouse.moveTo(tester.getCenter(tab(1)));
      }
      await tester.pumpAndSettle();
      expect(hover(1), 1);
      expect(glyph(1).size, glyphBefore.size);
      expect(
        glyph(1).center.dy,
        reduced
            ? equals(glyphBefore.center.dy)
            : lessThan(glyphBefore.center.dy),
      );
      final glass = tester.getRect(rail);
      final caption = tester.getRect(
        find.descendant(of: tab(1), matching: find.byType(Text)),
      );
      expect(glyph(1).top - glass.top, greaterThanOrEqualTo(8));
      expect(glass.bottom - caption.bottom, greaterThanOrEqualTo(8));
      await mouse.moveTo(tester.getCenter(tab(2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 125));
      if (!reduced) {
        expect(hover(1), inExclusiveRange(.4, .6));
        expect(hover(2), inExclusiveRange(.4, .6));
      }
      await tester.pumpAndSettle();
      expect(hover(1), 0);
      expect(hover(2), 1);
      expect(glyph(1), glyphBefore);
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(hover(2), 0);
      expect(selected.value, 0);
      expect(commits, isEmpty);
      expect(tester.getRect(lens), rest);
    });
  }
  testWidgets(
    'reduced motion still tracks, but never deforms or pulls the bar',
    (tester) async {
      final selected = await show(tester, reduced: true, high: true);
      final rest = tester.getRect(lens),
          finger = await tester.startGesture(tester.getCenter(tab(0)));
      await finger.moveBy(const Offset(-70, 0));
      await tester.pump();
      expect(tester.getRect(lens), rest);
      await finger.moveBy(Offset(70 + 2 * slot, 0));
      await tester.pump();
      expect(selected.value, 0);
      await finger.up();
      await tester.pump();
      expect(selected.value, 2);
      expect(tester.getCenter(lens), tester.getCenter(tab(2)));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(selected.value, 1);
    },
  );

  testWidgets('tabs scale, lift, and pull subtly as the glass lens passes', (
    tester,
  ) async {
    await show(tester);
    Rect glyph(int index) =>
        tester.getRect(find.byKey(ValueKey('nav-glyph-$index')));
    final selectedRest = glyph(0);
    final inactiveRest = glyph(1);
    expect(selectedRest.width, greaterThan(inactiveRest.width + 2));

    final finger = await tester.startGesture(tester.getCenter(lens));
    await finger.moveBy(Offset(slot * 0.6, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    final passing = glyph(1);
    expect(passing.width, greaterThan(inactiveRest.width + 1));
    expect(passing.center.dx, lessThan(inactiveRest.center.dx));
    expect(passing.center.dy, lessThan(inactiveRest.center.dy));

    await finger.moveBy(Offset(-slot * 0.6, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(glyph(1).width, closeTo(inactiveRest.width, .05));
    expect(glyph(1).center.dx, closeTo(inactiveRest.center.dx, .05));
    expect(glyph(0).width, closeTo(selectedRest.width, .05));
  });
}
