import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/design.dart' show StudioScrollBehavior;
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/lyric_artwork.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

final lyrics = parseLyrics(
  '[00:00]春日来信\n[00:02]遥远星球\n[00:04]看见岛屿\n[00:06]你听\n[00:08]这是归途\n[00:10]风不停\n[00:12]终点站',
);

void main() {
  late StudioController studio;
  late TestStudio backend;
  void setupStudio() {
    backend = TestStudio();
    studio = StudioController(backend);
    addTearDown(studio.dispose);
  }

  Widget view(LyricDensity mode, {bool calm = false, List<LyricLine>? rows}) =>
      CupertinoApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: calm),
            child: LyricView(
              lines: rows ?? lyrics,
              studio: studio,
              density: mode,
            ),
          ),
        ),
      );
  void at(int ms) => backend.output.positions.add(Duration(milliseconds: ms));
  Finder plane(int i) => find.byKey(ValueKey(('orbit-plane', i)));
  Finder message(int i) => find.byKey(ValueKey(('bubble', i)));
  final ink = find.byKey(const ValueKey('chat-ink'));
  final mesh = find.byKey(const ValueKey('orbit-mesh'));
  for (final mode in [
    LyricDensity.focus,
    LyricDensity.orbit,
    LyricDensity.chat,
  ]) {
    testWidgets('long intro waits for the first timestamp in $mode', (
      tester,
    ) async {
      setupStudio();
      final rows = parseLyrics('[00:45.700]海风吹来');
      await tester.pumpWidget(view(mode, rows: rows));
      at(45699);
      await tester.pumpAndSettle();
      expect(
        find.text('海风吹来'),
        mode == LyricDensity.orbit ? findsOneWidget : findsNothing,
      );
      expect(find.byKey(const ValueKey('word-timed-lyric')), findsNothing);
      if (mode == LyricDensity.orbit) expect(mesh, findsOneWidget);
      if (mode == LyricDensity.chat) {
        expect(message(0), findsOneWidget);
        expect(find.bySemanticsLabel('正在输入'), findsOneWidget);
      }
      at(45700);
      await tester.pumpAndSettle();
      expect(find.text('海风吹来'), findsOneWidget);
      at(1000);
      await tester.pumpAndSettle();
      expect(
        find.text('海风吹来'),
        mode == LyricDensity.orbit ? findsOneWidget : findsNothing,
      );
      expect(find.byKey(const ValueKey('word-timed-lyric')), findsNothing);
      if (mode == LyricDensity.orbit) expect(mesh, findsOneWidget);
      if (mode == LyricDensity.chat) {
        expect(message(0), findsOneWidget);
        expect(find.bySemanticsLabel('正在输入'), findsOneWidget);
      }
    });
  }
  testWidgets('orbit sheen never invents timing or adds duplicate previews', (
    tester,
  ) async {
    setupStudio();
    final look = Appearance();
    addTearDown(look.dispose);
    final sheen = find.byKey(const ValueKey('orbit-line-sheen'));
    final blur = find.byKey(const ValueKey(('orbit-blur', 1)));
    Future<void> render() => tester.pumpWidget(
      AppearanceScope(appearance: look, child: view(LyricDensity.orbit)),
    );
    await render();
    expect(sheen, findsOneWidget);
    expect(blur, findsOneWidget);
    expect(find.text('遥远星球'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-timed-lyric')), findsNothing);
    look.orbitBlur = look.orbitSweep = look.orbitGlow = look.orbitEcho = false;
    await render();
    expect(sheen, findsNothing);
    expect(blur, findsNothing);
    expect(find.byKey(const ValueKey(('orbit-echo', 0))), findsNothing);
    expect(
      tester
          .widget<DefaultTextStyle>(
            find
                .descendant(
                  of: plane(0),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style
          .shadows,
      isNull,
    );
  });

  testWidgets(
    'orbit retains a zero duration word onset and releases on rests',
    (tester) async {
      setupStudio();
      final rows = parseLyrics('[0,2000](0,0,0)星(1200,300,0)河');
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      Iterable<String> highlighted() =>
          (tester
                      .widget<Text>(
                        find.byKey(const ValueKey('word-timed-lyric')),
                      )
                      .textSpan!
                  as TextSpan)
              .children!
              .where((s) => s.style?.shadows?.isNotEmpty == true)
              .map((s) => s.toPlainText());
      expect(highlighted(), ['星']);
      at(120);
      await tester.pump();
      expect(highlighted(), isEmpty);
      at(1210);
      await tester.pump();
      expect(highlighted(), ['河']);
    },
  );

  testWidgets('chat gradient and typing hint follow playback', (tester) async {
    setupStudio();
    await studio.play(fixtureTracks.first, fixtureTracks);
    await tester.pumpWidget(view(LyricDensity.chat));
    final hint = find.byKey(const ValueKey(('chat-typing', 1)));
    final bubble = find.byKey(const ValueKey(('chat-gradient', 0)));
    LinearGradient gradient() =>
        (tester.widget<DecoratedBox>(bubble).decoration as BoxDecoration)
                .gradient!
            as LinearGradient;
    final before = gradient();
    expect(hint, findsNothing);
    at(1300);
    await tester.pump(const Duration(milliseconds: 550));
    expect(gradient(), isNot(before));
    expect(hint, findsOneWidget);
    final holder = tester.element(message(1));
    expect(find.descendant(of: message(1), matching: hint), findsOneWidget);
    expect(find.text('遥远星球'), findsNothing);
    await backend.output.pause();
    await tester.pump();
    final paused = gradient();
    await tester.pump(const Duration(seconds: 1));
    // Ambient motion stays gently alive when paused while lyric progress waits.
    expect(gradient(), isNot(paused));
    expect(hint, findsOneWidget);
    expect(find.text('遥远星球'), findsNothing);
    at(2040);
    await tester.pumpAndSettle();
    expect(message(1), findsOneWidget);
    expect(tester.element(message(1)), same(holder));
    expect(find.text('遥远星球'), findsOneWidget);
    expect(hint, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'orbit preserves the plane on advance and re-anchors a backward seek',
    (tester) async {
      setupStudio();
      await tester.pumpWidget(view(LyricDensity.orbit));
      Matrix4 projection(int i) => tester.widget<Transform>(plane(i)).transform;
      final original = projection(1);
      final element = tester.element(plane(1));
      expect(projection(0)[15], lessThan(original[15]));
      expect(original[3].abs(), greaterThan(0));
      at(2000);
      await tester.pump();
      expect(tester.element(plane(1)), same(element));
      expect(projection(1).storage, orderedEquals(original.storage));
      await tester.pump(const Duration(milliseconds: 195));
      final middle = projection(1);
      expect(middle[15], lessThan(original[15]));
      final before = MatrixUtils.transformPoint(original, Offset.zero);
      final after = MatrixUtils.transformPoint(middle, Offset.zero);
      expect((after.dx - before.dx).abs(), greaterThan(1));
      expect(middle[1], 0);
      expect(middle[7], 0);
      at(1600);
      await tester.pump();
      final seek = projection(1);
      expect(seek[15], greaterThan(middle[15]));
      await tester.pumpAndSettle();
      expect(projection(1).storage, orderedEquals(seek.storage));
      at(12500);
      await tester.pump();
      expect(plane(6), findsOneWidget);
      expect(plane(0), findsNothing);
      expect(plane(1), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'orbit resolves depth progressively with two readable future lines',
    (tester) async {
      setupStudio();
      await tester.pumpWidget(view(LyricDensity.orbit));
      ImageFiltered filter(int i) =>
          tester.widget<ImageFiltered>(find.byKey(ValueKey(('orbit-blur', i))));
      double opacity(int i) =>
          (tester.widget<Transform>(plane(i)).child! as Opacity).opacity;
      expect(opacity(1), greaterThan(.53));
      expect(opacity(2), greaterThan(.32));
      expect(filter(2).enabled, isTrue);
      final distant = filter(1);
      at(2000);
      await tester.pump();
      expect(filter(1).imageFilter, distant.imageFilter);
      await tester.pump(const Duration(milliseconds: 320));
      expect(filter(1).enabled, isTrue);
      expect(filter(1).imageFilter, isNot(distant.imageFilter));
      await tester.pumpAndSettle();
      expect(filter(1).enabled, isFalse);
    },
  );

  testWidgets(
    'orbit turns into the reading angle and hands off the light continuously',
    (tester) async {
      setupStudio();
      await tester.pumpWidget(view(LyricDensity.orbit));
      Matrix4 m(int i) => tester.widget<Transform>(plane(i)).transform;
      double light(int i) => tester
          .widget<Opacity>(find.byKey(ValueKey(('orbit-glow', i))))
          .opacity;
      final initial = m(1);
      final from = light(0), to = light(1);
      expect(from, 1);
      expect(to, 0);
      at(2000);
      await tester.pump();
      expect(light(0), from);
      expect(light(1), to);
      var overlap = false;
      var previous = light(1);
      for (var step = 0; step < 48; step++) {
        await tester.pump(const Duration(milliseconds: 16));
        final current = light(1);
        expect(current, greaterThanOrEqualTo(previous));
        expect(current - previous, lessThan(.14));
        if (plane(0).evaluate().isNotEmpty &&
            light(0) < 1 &&
            light(0) > .01 &&
            current > .01) {
          overlap = true;
        }
        previous = current;
      }
      expect(overlap, isTrue);
      expect(light(1), 1);
      expect(m(1)[15], lessThan(initial[15]));
      expect(m(1)[3].abs() * 800, lessThan(.95));
      expect(m(1)[7], 0);
    },
  );

  for (final size in const [Size(1280, 720), Size(390, 844)]) {
    testWidgets('orbit pans between upright, fixed lines at $size', (
      tester,
    ) async {
      setupStudio();
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final rows = List.generate(
        9,
        (i) => LyricLine(Duration(seconds: i * 2), '船在海面扬起了一面白色的帆'),
      );
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      Matrix4 matrix(int i) => tester.widget<Transform>(plane(i)).transform;
      double angle(Matrix4 m) => math.acos(m[0]) * m[3].sign;
      double opacity(int i) =>
          (tester.widget<Transform>(plane(i)).child! as Opacity).opacity;

      // Measure the actual projected sides, independent of font or viewport.
      // Wide horizontal lyrics intentionally extend past the screen width so
      // the camera pans left-to-right; tall vertical lyrics intentionally span
      // vertically so the camera glides top-to-bottom.
      double checkUpright(int i, {bool exiting = false}) {
        final m = matrix(i);
        expect(m[1], 0);
        expect(m[4], 0);
        expect(m[5], 1);
        expect(m[7], 0);
        final box = tester.getSize(find.byKey(ValueKey(('orbit-box', i))));
        final vertical = box.height > box.width;
        final bound = size.height * (exiting ? .62 : .50);
        double heightAt(double x) {
          final wProj = m[15] + x * m[3];
          expect(wProj, greaterThan(.42));
          final top = MatrixUtils.transformPoint(m, Offset(x, -box.height / 2));
          final bottom = MatrixUtils.transformPoint(
            m,
            Offset(x, box.height / 2),
          );
          expect(top.dx, closeTo(bottom.dx, 1e-6));
          if (!vertical) {
            expect(top.dy.abs(), lessThan(bound));
            expect(bottom.dy.abs(), lessThan(bound));
          } else {
            expect(top.dy, lessThan(size.height * .62));
            expect(bottom.dy, greaterThan(-size.height * .62));
          }
          return bottom.dy - top.dy;
        }

        return heightAt(-box.width / 2) / heightAt(box.width / 2) - 1;
      }

      final angles = <double>[];
      var sawWideSingle = false;
      var sawSplitRows = false;
      var sawVertical = false;
      var maxCameraTurn = 0.0;
      for (var i = 0; i < 7; i++) {
        angles.add(checkUpright(i));
        checkUpright(i + 1);
        final initial = matrix(i + 1);
        final initialAngle = angle(initial);
        final separation = initialAngle - angle(matrix(i + 2));
        at((i + 1) * 2000);
        await tester.pump();
        var lastAngle = initialAngle;
        var previousZ = initial[15];
        var alpha = opacity(i);
        var fading = false;
        for (var step = 0; step < 47; step++) {
          await tester.pump(const Duration(milliseconds: 16));
          final incoming = matrix(i + 1);
          expect((angle(incoming) - lastAngle).abs(), lessThan(.065));
          expect(incoming[15], lessThanOrEqualTo(previousZ + 1e-9));
          previousZ = incoming[15];
          lastAngle = angle(incoming);
          checkUpright(i + 1);
          // Both world-space angles are fixed. Only the common camera turns.
          expect(
            angle(incoming) - angle(matrix(i + 2)),
            closeTo(separation, 1e-8),
          );
          if (plane(i).evaluate().isEmpty) continue;
          checkUpright(i, exiting: true);
          expect(find.byKey(ValueKey(('orbit-edge', i))), findsNothing);
          final level = opacity(i);
          expect(level, lessThanOrEqualTo(alpha));
          if (level < .98) fading = true;
          alpha = level;
        }
        expect(fading, isTrue);
        expect(plane(i), findsNothing);
        final target = matrix(i + 1);
        maxCameraTurn = math.max(
          maxCameraTurn,
          (angle(target) - initialAngle).abs(),
        );
        final box = tester.getSize(find.byKey(ValueKey(('orbit-box', i + 1))));
        final baseH = math.min(size.height * .211, size.width * .148);
        if (box.height > box.width) {
          sawVertical = true;
          final topEdge = MatrixUtils.transformPoint(
            target,
            Offset(0, -box.height / 2),
          );
          expect(topEdge.dy, greaterThan(-size.height * .48));
          expect(topEdge.dy, lessThan(size.height * .15));
          // Vertical columns stack characters top-to-bottom with newlines.
          final verticalTexts = tester
              .widgetList<Text>(
                find.descendant(of: plane(i + 1), matching: find.byType(Text)),
              )
              .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '');
          expect(verticalTexts.any((t) => t.contains('\n')), isTrue);
        } else if (box.height > baseH * 1.35) {
          sawSplitRows = true;
          final leftEdge = MatrixUtils.transformPoint(
            target,
            Offset(-box.width / 2, 0),
          );
          expect(leftEdge.dx, greaterThan(-size.width * .48));
          expect(leftEdge.dx, lessThan(size.width * .15));
        } else {
          sawWideSingle = true;
          // Wide single lines expand past the viewport width instead of
          // shrinking tiny, and open comfortably framed on the left edge.
          expect(box.width, greaterThan(size.width * .95));
          final leftEdge = MatrixUtils.transformPoint(
            target,
            Offset(-box.width / 2, 0),
          );
          expect(leftEdge.dx, greaterThan(-size.width * .48));
          expect(leftEdge.dx, lessThan(size.width * .15));
        }
        expect(target[15], lessThan(initial[15]));
      }
      // Long CJK lyrics probabilistically showcase varied typography styles.
      expect(sawWideSingle, isTrue);
      expect(sawSplitRows, isTrue);
      expect(sawVertical, isTrue);
      // Camera visibly turns partway to face tilted 3D lyrics while keeping a
      // deliberate residual 3D slant on both sides plus level lines.
      expect(maxCameraTurn, greaterThan(.16));
      expect(angles.any((a) => a > .18), isTrue);
      expect(angles.any((a) => a < -.15), isTrue);
      expect(angles.any((a) => a.abs() < .12), isTrue);
    });
  }

  testWidgets('orbit maintains perspective from the horizon to the lens', (
    tester,
  ) async {
    setupStudio();
    final rows = List.generate(
      12,
      (i) => LyricLine(Duration(seconds: i * 2), '从远处望过来'),
    );
    await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
    double height(int i) {
      final m = tester.widget<Transform>(plane(i)).transform;
      return m[5] / m[15];
    }

    final start = height(1);
    expect(start / height(0), inInclusiveRange(.35, .49));
    expect(height(2) / height(0), inInclusiveRange(.23, .33));
    at(2000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    final mid = height(1);
    await tester.pumpAndSettle();
    expect(mid, greaterThan(start));
    expect(mid, lessThan(height(1)));
    expect(height(1) / start, greaterThan(2));
  });

  testWidgets('orbit always approaches each plane across fast and slow lines', (
    tester,
  ) async {
    setupStudio();
    await studio.play(fixtureTracks.first, fixtureTracks);
    var time = 0;
    final rows = List.generate(14, (i) {
      final line = LyricLine(Duration(milliseconds: time), '来信$i');
      time += [750, 1800, 320, 4900][i % 4];
      return line;
    });
    await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
    final depth = <int, double>{};
    final heights = <int, double>{};
    for (var ms = 0; ms < time; ms += 32) {
      if (ms % 128 == 0) at(ms);
      await tester.pump(const Duration(milliseconds: 32));
      final index = activeLyric(rows, studio.lyricTimeline.value.position);
      expect(find.byKey(ValueKey(('orbit-preview', index))), findsNothing);
      for (final i in [index, index + 1, index + 2]) {
        if (i >= rows.length || plane(i).evaluate().isEmpty) continue;
        final matrix = tester.widget<Transform>(plane(i)).transform;
        final z = matrix[15];
        final height = matrix[5] / z;
        expect(
          z,
          lessThanOrEqualTo((depth[i] ?? z) + 1e-9),
          reason: 'line $i at $ms',
        );
        expect(
          height,
          greaterThanOrEqualTo((heights[i] ?? height) - 1e-9),
          reason: 'line $i at $ms',
        );
        depth[i] = z;
        heights[i] = height;
      }
    }
    // The 320 ms cues share the following line's depth.
    expect(depth.keys, unorderedEquals([0, 1, 3, 4, 5, 7, 8, 9, 11, 12, 13]));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'orbit spreads its advance across the phrase and anticipates the turn',
    (tester) async {
      setupStudio();
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(view(LyricDensity.orbit));
      double depth() => tester.widget<Transform>(plane(1)).transform[15];
      Future<double> advance(int begin, int end) async {
        for (var ms = begin + 40; ms <= end; ms += 40) {
          at(ms);
          await tester.pump(const Duration(milliseconds: 40));
        }
        return depth();
      }

      final early = await advance(0, 1200);
      final middle = await advance(1200, 1600);
      final turn = await advance(1600, 2000);
      expect(middle - turn, greaterThan(early - middle));
      final entering = await advance(2000, 2160);
      final crossing = await advance(2160, 2680);
      final settled = await advance(2680, 3600);
      expect(turn - entering, inInclusiveRange(.005, .32));
      expect(entering - crossing, greaterThan(turn - entering));
      expect(crossing - settled, greaterThan(.23));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'orbit pans consistently left-to-right with calm yaw and keeps the same path after a seek',
    (tester) async {
      setupStudio();
      final lines = List.generate(
        15,
        (i) => LyricLine(Duration(seconds: i * 3), '低头看时间 $i'),
      );
      Matrix4 m(int i) => tester.widget<Transform>(plane(i)).transform;
      final moves = <double>[];
      final angles = <double>{};
      List<double>? saved;
      // Step through each reading pass from opening to end. Camera moves
      // left-to-right across every phrase (never backwards right-to-left)
      // while turning the shared 3D lens smoothly across the stars and planes.
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(view(LyricDensity.orbit, rows: lines));
      for (var i = 0; i < 14; i++) {
        at(i * 3000);
        await tester.pump();
        for (var s = 0; s < (i == 3 ? 28 : 16); s++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final begin = m(i);
        final far = m(i + 1);
        if (i == 3) saved = begin.storage.toList();
        at(i * 3000 + 2890);
        await tester.pump();
        for (var s = 0; s < 12; s++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final end = m(i);
        expect(end[15], lessThan(begin[15]));
        final delta = (end[12] / end[15] - begin[12] / begin[15]) / 800;
        moves.add(delta);
        angles.add(begin[3]);
        // Both planes are fixed in one world. Check that the same lens
        // turns smoothly rightward across the phrase without reversing.
        double angle(Matrix4 matrix) => math.acos(matrix[0]) * matrix[3].sign;
        final turn = angle(end) - angle(begin);
        expect(turn, greaterThan(.025));
        expect(turn, lessThan(.16));
        expect(angle(m(i + 1)) - angle(far), closeTo(turn, 1e-7));
      }
      expect(angles.length, greaterThan(8));
      // Every single phrase pans left-to-right (projected text sweeps left).
      expect(moves.every((motion) => motion < -.06), isTrue);
      // Seeking back to line 3 reproduces the exact deterministic camera pose.
      at(9000);
      await tester.pump();
      final atSeek = m(3).storage.toList();
      at(15000);
      await tester.pump();
      at(9000);
      await tester.pump();
      expect(m(3).storage, orderedEquals(atSeek));
      expect((m(3)[12] / m(3)[15] - saved![12] / saved[15]).abs(), lessThan(2));
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final skipped in [false, true]) {
    testWidgets(
      'orbit passes a singer cue without cutting the shot (skipped=$skipped)',
      (tester) async {
        setupStudio();
        await studio.play(fixtureTracks.first, fixtureTracks);
        final lines = parseLyrics(
          '[0,2000](0,2000,0)第一句\n'
          '[2000,80](2000,80,0)南枝\n'
          '[2080,2200](2080,900,0)潮声(2980,1300,0)来了\n'
          '[4280,2000](4280,2000,0)下一句',
        );
        await tester.pumpWidget(view(LyricDensity.orbit, rows: lines));
        Matrix4 projected() => tester.widget<Transform>(plane(2)).transform;
        final holder = tester.element(plane(2));
        final active = find.byKey(const ValueKey('word-timed-lyric'));
        String current() => tester.widget<Text>(active).textSpan!.toPlainText();
        expect(plane(1), findsNothing);
        expect(
          find.descendant(of: plane(2), matching: find.text('南枝')),
          findsOneWidget,
        );
        at(1940);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 140));
        final before = projected();
        if (!skipped) {
          at(2000);
          await tester.pump();
          expect(current(), '南枝');
          expect(projected().storage, orderedEquals(before.storage));
          await tester.pump(const Duration(milliseconds: 64));
        }
        at(2090);
        await tester.pump();
        expect(current(), '潮声来了');
        expect(tester.element(plane(2)), same(holder));
        expect(plane(1), findsNothing);
        expect(projected()[15], closeTo(before[15], .15));
        expect(
          find.descendant(of: plane(2), matching: find.text('南枝')),
          findsOneWidget,
        );
        var prev = projected()[15];
        for (var i = 1; i <= 100; i++) {
          at(2090 + 16 * i);
          await tester.pump(const Duration(milliseconds: 16));
          final z = projected()[15];
          expect(prev - z, inInclusiveRange(-1e-8, .075));
          prev = z;
        }
        expect(prev, lessThan(before[15] - .95));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'orbit groups dense timestamps without losing words, even at a tie',
    (tester) async {
      setupStudio();
      final rows = parseLyrics(
        '[00:00.000]甲\n[00:00.100]乙\n[00:00.200]丙\n[00:00.200]丁\n[00:00.310]走吧\n[00:02]启程',
      );
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      expect(plane(4), findsOneWidget);
      final hold = tester.widget<Transform>(plane(4)).transform;
      final top = tester.getRect(find.text('乙'));
      final bottom = tester.getRect(find.text('走吧'));
      expect(top.bottom, lessThan(bottom.top));
      // The left and right ends have different depths. Compare the
      // allocated row heights before the shared perspective projection.
      final boxes = find.descendant(
        of: plane(4),
        matching: find.byType(FittedBox),
      );
      expect(
        tester.getSize(boxes.first).height,
        tester.getSize(boxes.last).height,
      );
      for (final t in [100, 220, 325]) {
        at(t);
        await tester.pumpAndSettle();
        for (final line in rows.take(5)) {
          expect(
            find.descendant(of: plane(4), matching: find.text(line.text)),
            findsOneWidget,
          );
        }
        expect(
          tester.widget<Transform>(plane(4)).transform.storage,
          orderedEquals(hold.storage),
        );
      }
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows, calm: true));
      await tester.pumpAndSettle();
      expect(mesh, findsNothing);
      expect(find.text('走吧'), findsOneWidget);
      expect(find.text('甲'), findsNothing);
    },
  );

  testWidgets('orbit freezes mid-flight, then resumes from the same frame', (
    tester,
  ) async {
    setupStudio();
    await studio.play(fixtureTracks.first, fixtureTracks);
    await tester.pumpWidget(view(LyricDensity.orbit));
    Matrix4 projection() => tester.widget<Transform>(plane(1)).transform;
    at(2010);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 175));
    await backend.output.pause();
    await tester.pump();
    final frozen = projection();
    await tester.pump(const Duration(seconds: 2));
    // Forward lyric depth stays locked on pause while gentle idle camera sway
    // keeps the scene subtly alive without advancing to the next line.
    final idling = projection();
    expect(idling[15], closeTo(frozen[15], .015));
    expect(
      (idling[12] / idling[15] - frozen[12] / frozen[15]).abs() +
          (idling[13] / idling[15] - frozen[13] / frozen[15]).abs(),
      greaterThan(.5),
    );
    await backend.output.resume();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(projection()[15], lessThan(frozen[15]));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one echo per onset, preserving graphemes and respecting seeks', (
    tester,
  ) async {
    setupStudio();
    const label = '🎶 e\u0301lan风起';
    final rows = List.generate(12, (i) {
      final t = i * 1800;
      return LyricLine(
        Duration(milliseconds: t),
        label,
        words: [
          LyricWord('🎶 e\u0301lan', t + 150, 180),
          LyricWord('风', t + 150, 180),
          LyricWord('起', t + 330, 280),
        ],
      );
    });
    await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
    final ghost = find.byKey(const ValueKey(('echo-glyph', 3)));
    final last = find.byKey(ValueKey(('echo-glyph', label.length - 1)));
    var found = false;
    for (var i = 0; i < rows.length; i++) {
      final time = i * 1800;
      at(time + 145);
      await tester.pump();
      if (find.byKey(ValueKey(('orbit-echo', i))).evaluate().isEmpty) continue;
      expect(ghost, findsNothing);
      at(time + 214);
      await tester.pump();
      expect(ghost, findsOneWidget);
      expect(find.text('e\u0301'), findsOneWidget);
      expect(last, findsNothing);
      expect(
        find.byKey(ValueKey(('echo-glyph', label.length - 2))),
        findsNothing,
      );
      at(time + 418);
      await tester.pump();
      expect(ghost, findsOneWidget);
      expect(last, findsOneWidget);
      at(time + 1150);
      await tester.pump();
      expect(ghost, findsNothing);
      expect(last, findsNothing);
      at(time + 235);
      await tester.pump();
      expect(ghost, findsOneWidget);
      expect(last, findsNothing);
      found = true;
      break;
    }
    expect(found, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('echo advances between audio samples without firing on a rest', (
    tester,
  ) async {
    setupStudio();
    await studio.play(fixtureTracks.first, fixtureTracks);
    final rows = List.generate(12, (i) {
      final time = i * 2000;
      return LyricLine(
        Duration(milliseconds: time),
        '风来',
        words: [
          LyricWord('风', time + 300, 180),
          LyricWord('来', time + 510, 240),
        ],
      );
    });
    await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
    final ghost = find.byKey(const ValueKey(('echo-glyph', 0)));
    final next = find.byKey(const ValueKey(('echo-glyph', 1)));
    var found = false;
    for (var i = 0; i < rows.length; i++) {
      final time = i * 2000;
      at(time + 298);
      await tester.pump();
      if (find.byKey(ValueKey(('orbit-echo', i))).evaluate().isEmpty) continue;
      expect(ghost, findsNothing);
      at(time + 300);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      double angle() => tester.widget<Transform>(ghost).transform[1].abs();
      final start = angle();
      await tester.pump(const Duration(milliseconds: 16));
      expect(angle(), greaterThan(start));
      at(time + 345);
      await tester.pump();
      await backend.output.pause();
      await tester.pump();
      final still = angle();
      await tester.pump(const Duration(seconds: 1));
      expect(angle(), still);
      expect(next, findsNothing);
      at(time + 1950);
      await tester.pump();
      expect(ghost, findsNothing);
      expect(next, findsNothing);
      found = true;
      break;
    }
    expect(found, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'overlapping echoes follow adjacent real onsets with distinct angles',
    (tester) async {
      setupStudio();
      const label = '天光渐渐照亮远山';
      final rows = List.generate(
        10,
        (i) => LyricLine(
          Duration(seconds: i * 2),
          label,
          words: List.generate(
            label.length,
            (j) => LyricWord(label[j], i * 2000 + j * 125, 125),
          ),
        ),
      );
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      var found = false;
      for (var i = 0; i < rows.length && !found; i++) {
        for (var j = 0; j < label.length; j++) {
          at(i * 2000 + j * 125 + 55);
          await tester.pump();
          final angles = <double>[];
          for (var k = 0; k < label.length; k++) {
            final ghost = find.byKey(ValueKey(('echo-glyph', k)));
            if (k > j) expect(ghost, findsNothing);
            if (ghost.evaluate().isNotEmpty) {
              angles.add(tester.widget<Transform>(ghost).transform[1]);
            }
          }
          if (angles.length > 1) {
            expect(angles[0] * angles[1], lessThan(0));
            found = true;
            break;
          }
        }
      }
      expect(found, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('orbit tracks held notes and comes to rest on pause', (
    tester,
  ) async {
    setupStudio();
    await studio.play(fixtureTracks.first, fixtureTracks);
    await tester.pumpWidget(view(LyricDensity.orbit));
    Matrix4 projected() => tester.widget<Transform>(plane(0)).transform;
    final start = projected();
    at(1700);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 235));
    expect(projected()[15], lessThan(start[15] - .04));
    await backend.output.pause();
    await tester.pump();
    final stopped = projected();
    await tester.pump(const Duration(seconds: 1));
    // Forward lyric depth stays parked on pause while gentle idle sway lives.
    final idling = projected();
    expect(idling[15], closeTo(stopped[15], .015));
    expect(
      (idling[12] / idling[15] - stopped[12] / stopped[15]).abs() +
          (idling[13] / idling[15] - stopped[13] / stopped[15]).abs(),
      greaterThan(.5),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'chat ink grows continuously, reverses on seek and reuses the previous bubble',
    (tester) async {
      setupStudio();
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(
        view(
          LyricDensity.chat,
          rows: [
            parseLyrics(
              '[0,2000](0,500,0)春(500,500,0)日(1000,500,0)来(1500,500,0)信',
            ).single,
            ...lyrics.skip(1),
          ],
        ),
      );
      await tester.pumpAndSettle();
      double amount() => tester.widget<Align>(ink).widthFactor!;
      final initial = amount();
      at(550);
      await tester.pump();
      expect(amount(), initial);
      await tester.pump(const Duration(milliseconds: 95));
      final mid = amount();
      expect(mid, greaterThan(initial));
      await tester.pumpAndSettle();
      expect(amount(), greaterThan(mid));
      at(100);
      await tester.pump();
      expect(amount(), initial);
      final old = tester.element(message(0));
      final start = tester.getBottomLeft(message(0)).dy;
      at(2010);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final y = tester.getBottomLeft(message(0)).dy;
      expect(y, lessThan(start));
      expect(tester.element(message(0)), same(old));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(message(0)).dy, lessThan(y));
      final slots = tester
          .widgetList<LyricArtwork>(find.byType(LyricArtwork))
          .map((a) => a.slot);
      expect(slots, containsAll([LyricArt.leftAvatar, LyricArt.rightAvatar]));
      await tester.tap(message(0));
      await tester.pumpAndSettle();
      expect(backend.output.calls, contains('seek:0'));
    },
  );

  testWidgets('a pending YRC syllable stays hidden until the first timestamp', (
    tester,
  ) async {
    setupStudio();
    await tester.pumpWidget(
      view(
        LyricDensity.chat,
        rows: parseLyrics('[0,2000](650,320,0)Snow (1280,660,0)falls'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Align>(ink).widthFactor, 0);
    at(650);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 135));
    expect(tester.widget<Align>(ink).widthFactor, inExclusiveRange(0, 1));
    at(1420);
    await tester.pumpAndSettle();
    expect(tester.widget<Align>(ink).widthFactor, 1);
  });

  testWidgets('small windows support long words, seeking and reduced motion', (
    tester,
  ) async {
    setupStudio();
    await tester.binding.setSurfaceSize(const Size(314, 364));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final long = parseLyrics(
      '[00:00]里程碑 🌅 走过漫长的黑夜 直到天亮\n[00:02]This is a long wide line with words in it, for a small screen',
    );
    await tester.pumpWidget(view(LyricDensity.chat, rows: long));
    at(2320);
    await tester.pumpAndSettle();
    expect(tester.getSize(message(1)).width, lessThan(294));
    await tester.pumpWidget(view(LyricDensity.chat, calm: true));
    await tester.pumpAndSettle();
    expect(ink, findsNothing);
    await tester.pumpWidget(view(LyricDensity.orbit, calm: true));
    await tester.pumpAndSettle();
    expect(mesh, findsNothing);
    expect(plane(1), findsNothing);
    expect(find.text('遥远星球'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'orbit glides smoothly left-to-right without stalling or shaking on 蝶恋 (LRC)',
    (tester) async {
      setupStudio();
      await studio.play(fixtureTracks.first, fixtureTracks);
      final dieLian = parseLyrics('''
{"t":0,"c":[{"tx":"作词: "},{"tx":"梶"}]}
{"t":1000,"c":[{"tx":"作曲: "},{"tx":"梶"}]}
[00:22.230]想跟你听着歌追着风看北海边的落日
[00:25.380]我拍了几百次晚霞却远不及见你那次
[00:28.080]向神明诉说我的心事刻在我心里的字
[00:31.080]在东京樱花树下大声喊出你的名字
''');
      expect(dieLian, hasLength(4));
      await tester.pumpWidget(view(LyricDensity.orbit, rows: dieLian));
      at(22230);
      await tester.pump();

      double centerX(int i) {
        final m = tester.widget<Transform>(plane(i)).transform;
        return m[12] / m[15];
      }

      final startX = centerX(0);
      final prevZ = <int, double>{};
      final zSteps = <double>[];
      double? lastZ0;
      double? lastYaw;
      var maxYawStep = 0.0;

      for (var ms = 22230; ms <= 30500; ms += 40) {
        if ((ms - 22230) % 80 == 0) at(ms);
        await tester.pump(const Duration(milliseconds: 40));
        final active = activeLyric(
          dieLian,
          studio.lyricTimeline.value.position,
        );
        for (final i in [active, active + 1]) {
          if (i < 0 || i >= dieLian.length || plane(i).evaluate().isEmpty) {
            continue;
          }
          final m = tester.widget<Transform>(plane(i)).transform;
          final z = m[15];
          expect(z, lessThanOrEqualTo((prevZ[i] ?? z) + 1e-9));
          expect(m[1], 0);
          prevZ[i] = z;
          if (i == active) {
            final yaw = math.acos(m[0].clamp(-1.0, 1.0)) * m[3].sign;
            if (lastYaw != null &&
                ms > 22230 &&
                active ==
                    activeLyric(dieLian, Duration(milliseconds: ms - 40))) {
              maxYawStep = math.max(maxYawStep, (yaw - lastYaw).abs());
            }
            lastYaw = yaw;
          }
        }
        if (ms >= 22230 && ms <= 25200 && plane(0).evaluate().isNotEmpty) {
          final z0 = tester.widget<Transform>(plane(0)).transform[15];
          if (lastZ0 != null) zSteps.add((lastZ0 - z0).abs());
          lastZ0 = z0;
        }
        if (ms == 25150) {
          final endX = centerX(0);
          // Camera pans left-to-right across the lyric, so projected text center
          // glides clearly leftward across the viewport.
          expect(startX - endX, greaterThan(72));
        }
      }
      expect(maxYawStep, lessThan(.025));
      expect(zSteps.where((step) => step > 1e-4).length, greaterThan(45));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Let Go (Beau Young Prince) crossfades word highlights smoothly and tracks left-to-right in orbit',
    (tester) async {
      setupStudio();
      await studio.play(fixtureTracks.first, fixtureTracks);
      final letGo = parseLyrics('''
{"t":0,"c":[{"tx":"作词: "},{"tx":"Beau Young"},{"tx":"/"},{"tx":"Jaimy Lageweg"}]}
{"t":1000,"c":[{"tx":"作曲: "},{"tx":"Beau Young"},{"tx":"/"},{"tx":"Jaimy Lageweg"}]}
[18550,2490](18550,780,0)Sometimes (19330,120,0)I (19450,120,0)don't (19570,270,0)really (19840,240,0)know (20080,960,0)myself
[21040,2310](21040,300,0)Devil (21340,120,0)on (21460,90,0)my (21550,360,0)back(21910,0,0), (21910,270,0)pray (22180,180,0)for (22360,150,0)me(22510,0,0), (22510,360,0)need (22870,480,0)help
''');
      expect(letGo, hasLength(2));
      expect(letGo.first.words, hasLength(6));
      await tester.pumpWidget(view(LyricDensity.orbit, rows: letGo));

      double shadowAlphaFor(String token) {
        for (final widget in tester.widgetList<Text>(
          find.byKey(const ValueKey('word-timed-lyric')),
        )) {
          final span = widget.textSpan! as TextSpan;
          for (final child in span.children ?? const <InlineSpan>[]) {
            if (child.toPlainText() == token) {
              final shadows = child.style?.shadows;
              if (shadows == null || shadows.isEmpty) return 0;
              return shadows.first.color.a;
            }
          }
        }
        return 0;
      }

      double centerX(int i) {
        final m = tester.widget<Transform>(plane(i)).transform;
        return m[12] / m[15];
      }

      at(18550);
      await tester.pump();
      final xStart = centerX(0);
      final paint = find.byKey(const ValueKey('karaoke-sweep-paint'));
      for (final widget in tester.widgetList<CustomPaint>(paint)) {
        final dynamic painter = widget.painter;
        final LyricLine line = painter.line;
        expect(line.words.map((word) => word.text).join(), line.text);
        expect(painter.playMs(), 18550);
      }
      expect(paint, findsWidgets);
      // First word begins softly rather than snapping instantly to peak glow.
      final onsetAlpha = shadowAlphaFor('Sometimes ');
      for (var t = 0; t < 240; t += 30) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      // When samples stop, the glow can settle but the wipe must not
      // extrapolate a second time beyond the shared lyric clock.
      final dynamic firstSweep = tester
          .widget<CustomPaint>(paint.first)
          .painter;
      expect(firstSweep.playMs(), 18550);
      final peakAlpha = shadowAlphaFor('Sometimes ');
      expect(onsetAlpha, greaterThan(0));
      expect(peakAlpha, greaterThan(onsetAlpha));

      // Advance smoothly to the next word ("I ") and verify crossfade overlap:
      // "Sometimes " decays smoothly instead of vanishing in 1 frame, while
      // "I " enters softly instead of snapping straight to peak glow.
      for (var ms = 18850; ms < 19330; ms += 60) {
        at(ms);
        await tester.pump(const Duration(milliseconds: 60));
      }
      at(19330);
      await tester.pump(const Duration(milliseconds: 16));
      final afterHandoffPrev = shadowAlphaFor('Sometimes ');
      final afterHandoffNext = shadowAlphaFor('I ');
      expect(afterHandoffPrev, greaterThan(0));
      expect(afterHandoffNext, greaterThan(0));
      expect(afterHandoffNext, lessThan(peakAlpha));

      // Continue across the rest of the phrase and verify left-to-right pan.
      for (var ms = 19400; ms <= 20900; ms += 60) {
        at(ms);
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(xStart - centerX(0), greaterThan(64));

      // Across zero-duration comma ", " between "back" and "pray ", the
      // handoff still crossfades smoothly instead of hard-cutting, and split
      // rows keep whole English words intact without mid-word breaks.
      for (var ms = 21040; ms <= 21910; ms += 45) {
        at(ms);
        await tester.pump(const Duration(milliseconds: 45));
      }
      expect(shadowAlphaFor('back'), greaterThan(0));
      expect(shadowAlphaFor('pray '), greaterThan(0));
      for (final widget in tester.widgetList<CustomPaint>(paint)) {
        final dynamic painter = widget.painter;
        final LyricLine part = painter.line;
        expect(part.words.map((word) => word.text).join(), part.text);
        expect(
          painter.playMs(),
          studio.lyricTimeline.value.position.inMicroseconds / 1000,
        );
      }
      final renderedRows = tester
          .widgetList<Text>(find.byKey(const ValueKey('word-timed-lyric')))
          .map((w) => w.textSpan!.toPlainText().trim())
          .toList();
      expect(renderedRows.join(' '), contains('Devil on my back,'));
      expect(renderedRows.join(' '), contains('pray for me,'));
      expect(renderedRows.join(' '), contains('need help'));
      for (final rowText in renderedRows) {
        expect(rowText.startsWith(','), isFalse);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'orbit vertical reading tracks smoothly top-to-bottom across vertical columns',
    (tester) async {
      setupStudio();
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await studio.play(fixtureTracks.first, fixtureTracks);
      final rows = List.generate(
        8,
        (i) => LyricLine(Duration(seconds: i * 3), '月光落在长街尽头的旧屋檐'),
      );
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      var verifiedVerticalPan = false;
      for (var i = 0; i < rows.length; i++) {
        at(i * 3000);
        await tester.pump();
        for (var s = 0; s < 14; s++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final box = tester.getSize(find.byKey(ValueKey(('orbit-box', i))));
        if (box.height <= box.width) continue;
        final mStart = tester.widget<Transform>(plane(i)).transform;
        final startY = mStart[13] / mStart[15];
        for (var ms = i * 3000 + 200; ms <= i * 3000 + 2700; ms += 120) {
          at(ms);
          await tester.pump(const Duration(milliseconds: 120));
        }
        final mEnd = tester.widget<Transform>(plane(i)).transform;
        final endY = mEnd[13] / mEnd[15];
        // As the camera tracks top-to-bottom down a vertical lyric column,
        // projected text center glides cleanly upward in screen Y.
        expect(startY - endY, greaterThan(45));
        verifiedVerticalPan = true;
        break;
      }
      expect(verifiedVerticalPan, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'orbit echoes whole English words instead of only initial letters',
    (tester) async {
      setupStudio();
      final rows = List.generate(12, (i) {
        final t = i * 2400;
        return LyricLine(
          Duration(milliseconds: t),
          "Sometimes don't know",
          words: [
            LyricWord('Sometimes ', t + 100, 320),
            LyricWord("don't ", t + 420, 260),
            LyricWord('know', t + 680, 320),
          ],
        );
      });
      await tester.pumpWidget(view(LyricDensity.orbit, rows: rows));
      var checked = false;
      for (var i = 0; i < rows.length; i++) {
        final t = i * 2400;
        at(t + 160);
        await tester.pump();
        if (find.byKey(ValueKey(('orbit-echo', i))).evaluate().isEmpty) {
          continue;
        }
        // Advance through word onsets so echoes spawn for full words.
        final spawned = <String>{};
        for (final delta in [180, 500, 760]) {
          at(t + delta);
          await tester.pump();
          for (final text in tester.widgetList<Text>(
            find.descendant(
              of: find.byKey(ValueKey(('orbit-echo', i))),
              matching: find.byType(Text),
            ),
          )) {
            if (text.data != null) spawned.add(text.data!);
          }
        }
        expect(spawned, isNotEmpty);
        expect(
          spawned.any((w) => w == 'Sometimes' || w == "don't" || w == 'know'),
          isTrue,
        );
        expect(spawned.contains('S'), isFalse);
        expect(spawned.contains('d'), isFalse);
        expect(spawned.contains('k'), isFalse);
        checked = true;
        break;
      }
      expect(checked, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dialogue gently shifts camera toward active speaker while keeping context',
    (tester) async {
      setupStudio();
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(view(LyricDensity.chat));
      await tester.pump();

      Matrix4 cameraMatrix() => tester
          .widget<Transform>(find.byKey(const ValueKey('chat-camera')))
          .transform;

      // Line 0 is on the left speaker side -> camera zooms in cleanly and
      // shifts clearly right (+X) with zero heavy 3D skew.
      at(0);
      await tester.pump();
      final leftM = cameraMatrix();
      expect(leftM.storage[12], greaterThan(80));
      expect(leftM.storage[0], greaterThan(1.12));
      expect(leftM.storage[8], 0);

      // Line 1 is on the right speaker side -> camera glides smoothly left (-X)
      // while keeping line 0 still mounted and visible in the conversation.
      at(2000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final midX = cameraMatrix().storage[12];
      expect(midX, lessThan(leftM.storage[12]));
      for (var step = 0; step < 26; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final rightM = cameraMatrix();
      expect(rightM.storage[12], lessThan(-80));
      expect(leftM.storage[12] - rightM.storage[12], greaterThan(200));
      expect(rightM.storage[8], 0);
      expect(message(0), findsOneWidget);
      expect(message(1), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desktop scrollbar stays slim at rest, animates smoothly on edge hover, and drags cleanly',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          theme: const CupertinoThemeData(brightness: Brightness.dark),
          scrollBehavior: const StudioScrollBehavior(),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(800, 600)),
            child: ListView.builder(
              controller: controller,
              itemExtent: 50,
              itemCount: 80,
              itemBuilder: (_, i) => Text('Track $i'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ScrollbarPainter painter() {
        final cp = tester.widget<CustomPaint>(
          find
              .descendant(
                of: find.bySubtype<RawScrollbar>(),
                matching: find.byType(CustomPaint),
              )
              .first,
        );
        return cp.foregroundPainter! as ScrollbarPainter;
      }

      // Trackless & slim at rest so it blends cleanly into the surface.
      expect(painter().thickness, closeTo(4.5, .05));
      expect(painter().trackColor.a, 0);

      // Hovering over page content away from the right edge does NOT expand it.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 200));
      await tester.pump(const Duration(milliseconds: 100));
      expect(painter().thickness, closeTo(4.5, .05));

      // Moving into the right-edge scrollbar strip smoothly animates expansion.
      await mouse.moveTo(const Offset(791, 40));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final midThickness = painter().thickness;
      expect(midThickness, greaterThan(4.6));
      expect(midThickness, lessThan(9.4));
      await tester.pumpAndSettle();
      expect(painter().thickness, closeTo(9.5, .1));
      expect(painter().trackColor.a, 0);

      // Mouse dragging scrolls smoothly and cleanly.
      await mouse.down(const Offset(791, 40));
      await tester.pump();
      await mouse.moveBy(const Offset(0, 180));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(400));
      await mouse.removePointer();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
