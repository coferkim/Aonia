import 'package:aonia/ui/cover_shelf.dart';
import 'package:aonia/ui/tilt_surface.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _cell(int column, {int row = 0}) =>
    find.byKey(ValueKey('cover-cell-$row-$column'));

Matrix4 _transform(WidgetTester tester, int column, {int row = 0}) => tester
    .widget<Transform>(
      find
          .descendant(
            of: _cell(column, row: row),
            matching: find.byType(Transform),
          )
          .first,
    )
    .transform;

Future<void> _grid(WidgetTester tester, {bool reduced = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1000, 695);
  await tester.pumpWidget(
    CupertinoApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: CupertinoPageScaffold(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(32),
              sliver: CoverGrid(
                count: 30,
                item: (_, index) =>
                    ShelfTile(name: '歌单 $index', image: null, onOpen: () {}),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Five covers and the next row converge toward the cursor, then settle',
    (tester) async {
      addTearDown(tester.view.reset);
      await _grid(tester);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      final center = tester.getCenter(_cell(2));
      await pointer.moveTo(center);
      await tester.pumpAndSettle();
      final near = _transform(tester, 1);
      final far = _transform(tester, 0);
      final right = _transform(tester, 3);
      final below = _transform(tester, 2, row: 1);
      expect(near.entry(0, 3), greaterThan(5));
      expect(far.entry(0, 3), inExclusiveRange(1, near.entry(0, 3)));
      expect(near.entry(0, 2), lessThan(-.16));
      expect(right.entry(0, 2), closeTo(-near.entry(0, 2), .001));
      expect(
        _transform(tester, 4).entry(0, 3),
        closeTo(-far.entry(0, 3), .001),
      );
      expect(_transform(tester, 2).entry(1, 3), lessThan(-8));
      expect(below.entry(1, 2), greaterThan(.12));
      expect(below.entry(1, 3), lessThan(-6));
      expect(tester.getCenter(_cell(2)), center);
      expect(tester.hasRunningAnimations, isFalse);

      await pointer.moveTo(tester.getCenter(_cell(4)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 44));
      final inTransit = _transform(tester, 2).entry(0, 3);
      expect(inTransit, greaterThan(0));
      await pointer.moveTo(tester.getCenter(_cell(0)));
      await tester.pump();
      expect(_transform(tester, 2).entry(0, 3), closeTo(inTransit, .001));
      await tester.pumpAndSettle();
      expect(_transform(tester, 2).entry(0, 3), lessThan(-1));

      await pointer.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      for (var column = 0; column < 5; column++) {
        expect(_transform(tester, column), Matrix4.identity());
      }
      expect(tester.hasRunningAnimations, isFalse);
      await pointer.removePointer();
    },
  );

  testWidgets(
    'Reducing motion while tilted resets every neighbor and keeps it flat',
    (tester) async {
      addTearDown(tester.view.reset);
      await _grid(tester);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      await pointer.moveTo(tester.getCenter(_cell(1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(_transform(tester, 2), isNot(Matrix4.identity()));
      await _grid(tester, reduced: true);
      await pointer.moveTo(tester.getCenter(_cell(2)));
      await tester.pumpAndSettle();
      for (var column = 0; column < 5; column++) {
        expect(_transform(tester, column), Matrix4.identity());
      }
      expect(tester.hasRunningAnimations, isFalse);
      await pointer.removePointer();
    },
  );

  test(
    'Spring duration is independent of sampling rate and preserves velocity',
    () {
      final fast = TiltSpring()..target = 1;
      final slow = TiltSpring()..target = 1;
      for (var i = 0; i < 12; i++) {
        fast.advance(1 / 120, 26);
      }
      for (var i = 0; i < 6; i++) {
        slow.advance(1 / 60, 26);
      }
      expect(fast.value, closeTo(slow.value, 1e-6));
      final position = fast.value;
      fast.target = -1;
      fast.advance(.0001, 26);
      expect(fast.value, greaterThan(position));
      fast.advance(1, 26);
      expect(fast.value, -1);
    },
  );
}
