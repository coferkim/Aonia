import 'dart:async';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

const timed =
    '[0,2200](0,500,0)Ocean (700,1500,0)light\n[2200,1400](2200,1400,0)Again';

void main() {
  testWidgets('YRC rests release the light without losing a word', (
    tester,
  ) async {
    final studio = StudioController(TestStudio());
    addTearDown(studio.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: LyricView(
          lines: parseLyrics(timed),
          studio: studio,
          density: LyricDensity.focus,
        ),
      ),
    );
    final key = find.byKey(const ValueKey('word-timed-lyric'));
    List<InlineSpan> spans() =>
        (tester.widget<Text>(key).textSpan! as TextSpan).children!;
    void at(int ms) => studio.timeline.value = (
      position: Duration(milliseconds: ms),
      total: Duration.zero,
    );
    at(540);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(spans().first.style!.shadows, isNull);
    expect(spans().last.style!.shadows, isNull);
    at(720);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    expect(spans().last.style!.shadows!.first.color.a, greaterThan(0));
    expect(find.text('Ocean light'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(spans().first.style!.shadows, isNull);
    at(554);
    await tester.pump();
    expect(spans().every((s) => s.style!.shadows == null), isTrue);
  });

  testWidgets('only the current YRC syllable is lit across rebuilds', (
    tester,
  ) async {
    final studio = StudioController(TestStudio());
    addTearDown(studio.dispose);
    Widget view() => CupertinoApp(
      theme: const CupertinoThemeData(brightness: Brightness.dark),
      home: LyricView(
        lines: parseLyrics(
          '[0,4000](0,1000,0)乘(1000,700,0)风(1700,300,0)而(2000,2000,0)行\n[00:04]轻舟',
        ),
        studio: studio,
        density: LyricDensity.focus,
      ),
    );
    await tester.pumpWidget(view());
    final key = find.byKey(const ValueKey('word-timed-lyric'));
    List<InlineSpan> spans() =>
        (tester.widget<Text>(key).textSpan! as TextSpan).children!;
    final highlight = palette(tester.element(key)).lyricInk;
    expect(spans().first.style!.color, highlight);
    studio.timeline.value = (
      position: const Duration(milliseconds: 1020),
      total: Duration.zero,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 84));
    final transfer = spans();
    expect(transfer[0].style!.shadows, isNull);
    expect(transfer[1].style!.shadows!.first.color.a, greaterThan(0));
    expect(transfer[0].style!.color, isNot(highlight));
    await tester.pumpWidget(view());
    expect(spans()[1].style!.color, transfer[1].style!.color);
    await tester.pumpAndSettle();
    expect(spans()[1].style!.color, highlight);
    studio.timeline.value = (position: Duration.zero, total: Duration.zero);
    await tester.pump();
    expect(spans().first.style!.color, highlight);
    expect(spans().last.style!.shadows, isNull);
  });

  testWidgets('focus lifts the old line and delays the next translation', (
    tester,
  ) async {
    final studio = StudioController(TestStudio());
    addTearDown(studio.dispose);
    final lines = parseLyrics(
      '[00:00]Let the sun rise\n[00:04]A new day\n[00:08]A new tide',
      translation: '[00:04]崭新的一天',
    );
    await tester.pumpWidget(
      CupertinoApp(
        home: LyricView(
          lines: lines,
          studio: studio,
          density: LyricDensity.focus,
        ),
      ),
    );
    Finder line(int i) => find.byKey(ValueKey(('focus-line', i)));
    final center = tester.getCenter(line(0)).dy;
    void at(int seconds) => studio.timeline.value = (
      position: Duration(seconds: seconds),
      total: Duration.zero,
    );
    at(4);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 134));
    expect(tester.getCenter(line(0)).dy, lessThan(center));
    expect(tester.getCenter(line(1)).dy, greaterThan(center));
    final caption = find.descendant(
      of: line(1),
      matching: find.byType(Opacity),
    );
    expect(tester.widget<Opacity>(caption).opacity, 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.widget<Opacity>(caption).opacity, greaterThan(0));
    at(8);
    await tester.pump();
    expect(line(0), findsNothing);
    expect(line(2), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 49));
    at(0);
    await tester.pumpAndSettle();
    expect(line(0), findsOneWidget);
    expect(line(1), findsNothing);
    expect(line(2), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion skips focus effects and keeps long lines scrollable',
    (tester) async {
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      final text = '浮云逐水，星河入梦。' * 15;
      await tester.pumpWidget(
        CupertinoApp(
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(1.7),
            ),
            child: Center(
              child: SizedBox(
                width: 244,
                height: 116,
                child: LyricView(
                  lines: parseLyrics('[00:00]First\n[00:01]$text'),
                  studio: studio,
                  density: LyricDensity.focus,
                ),
              ),
            ),
          ),
        ),
      );
      studio.timeline.value = (
        position: const Duration(seconds: 1),
        total: Duration.zero,
      );
      await tester.pump();
      expect(find.text('First'), findsNothing);
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const ValueKey('word-timed-lyric')), findsNothing);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .maxScrollExtent,
        greaterThan(0),
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'word timing survives translated lyrics and malformed lines fall back',
    () {
      final lines = parseLyrics(timed, translation: '[00:00]海上微光');
      expect(lines.first.translation, '海上微光');
      expect(lines.first.text, 'Ocean light');
      expect(lines.first.words.map((w) => w.text), ['Ocean ', 'light']);
      expect(lines.first.wordAt(-1), -1);
      expect(lines.first.wordAt(699), 0);
      expect(lines.first.wordAt(700), 1);
      expect(lines.first.words.last.durationMs, 1500);
      expect(parseLyrics('[0,100]foo(0,100,0)bar').single.words, isEmpty);
      expect(parseLyrics('[0,100](50,10,0)a(10,10,0)b').single.words, isEmpty);
      expect(parseLyrics('[00:10]Hello').single.words, isEmpty);
    },
  );

  for (final target in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('focus mode follows words, translation and seeks on $target', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = target;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const windows = TargetPlatform.windows;
      await tester.binding.setSurfaceSize(
        target == windows ? const Size(1320, 790) : const Size(350, 680),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final backend = TestStudio()
        ..readLyrics = (_) async => encodeLyricSource(timed, '[00:00]海上微光');
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();
      Finder key(String name) => find.byKey(ValueKey(name));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(key('focus-stage'), findsOneWidget);
      expect(find.text('海上微光'), findsOneWidget);
      List<InlineSpan> spans() =>
          (tester.widget<Text>(key('word-timed-lyric')).textSpan! as TextSpan)
              .children!;
      expect(
        spans().first.style!.color,
        palette(tester.element(key('word-timed-lyric'))).lyricInk,
      );
      backend.output.positions.add(const Duration(milliseconds: 1200));
      await tester.pumpAndSettle();
      expect(
        spans()[1].style!.color,
        palette(tester.element(key('word-timed-lyric'))).lyricInk,
      );
      await tester.tap(key('full-player-translate'));
      await tester.pumpAndSettle();
      expect(find.text('海上微光'), findsNothing);
      if (target != windows) {
        await tester.binding.setSurfaceSize(const Size(682, 320));
        await tester.pumpAndSettle();
      }
      backend.output.positions.add(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();
      expect(find.text('Again'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(key('lyrics-lines'), findsOneWidget);
      expect(key('focus-stage'), findsNothing);
      await tester.tap(key('exit-fullscreen'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
