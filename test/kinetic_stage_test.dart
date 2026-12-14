import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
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
    final frozen = gradient();
    await tester.pump(const Duration(seconds: 1));
    expect(gradient(), frozen);
    expect(hint, findsOneWidget);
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
      expect((middle[12] - original[12]).abs(), greaterThan(1));
      expect((middle[1] - original[1]).abs(), greaterThan(.001));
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
    expect(depth.length, rows.length);
    await tester.pumpWidget(const SizedBox());
  });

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
    expect(projection().storage, orderedEquals(frozen.storage));
    await backend.output.resume();
    await tester.pump();
    expect(projection().storage, orderedEquals(frozen.storage));
    await tester.pump(const Duration(milliseconds: 140));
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
    expect(projected().storage, orderedEquals(stopped.storage));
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
}
