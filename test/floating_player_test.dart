import 'dart:convert';

import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/floating_layout.dart';
import 'package:aonia/ui/floating_player.dart';
import 'package:aonia/ui/floating_wire.dart';
import 'package:aonia/ui/liquid_surface.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

const words = [
  LyricLine(Duration.zero, '雨'),
  LyricLine(Duration(seconds: 4), '窗外很长很长的一行歌词，风吹过去之后还有许多许多要唱的话'),
  LyricLine(Duration(seconds: 8), '雨'),
];

Finder keyed(String id) => find.byKey(ValueKey(id));

Future<void> showLayout(
  WidgetTester tester, {
  required Size size,
  int active = 0,
  List<LyricLine> lines = words,
  bool reduced = false,
  bool nativeMoving = false,
  double scale = 1,
  ValueChanged<int>? onSeek,
}) => tester.pumpWidget(
  CupertinoApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(scale),
        ),
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: FloatingLayout(
              trackId: 'cloud:1',
              title: '曲名',
              artist: '歌手',
              cover: const ColoredBox(color: Color(0xff345678)),
              active: active,
              lines: lines,
              nativeMoving: nativeMoving,
              onSeek: onSeek,
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'hover physically unfolds and retargets controls, reduced motion: $reduced',
      (tester) async {
        final actions = <String>[];
        await tester.pumpWidget(
          CupertinoApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduced),
                child: Center(
                  child: SizedBox(
                    width: 650,
                    height: 350,
                    child: FloatingStage(
                      data: const FloatingState(
                        track: 'cloud:1',
                        title: '曲名',
                        artist: '歌手',
                        lines: words,
                        active: 1,
                        loaded: true,
                        previous: true,
                        next: true,
                      ),
                      control: (action, [index]) => actions.add(action),
                      close: () {},
                      dock: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await tester.pumpAndSettle();
        double width() => tester.getSize(keyed('float-transport-glass')).width;
        expect(width(), closeTo(40, .01));
        final playKey = find.byWidgetPredicate(
          (widget) => widget is RoundTool && widget.label == '继续播放',
        );
        expect(playKey.hitTestable(), findsNothing);
        await mouse.moveTo(tester.getCenter(find.byType(FloatingStage)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          width(),
          reduced ? closeTo(150, .01) : inExclusiveRange(40, 150),
        );
        await tester.pumpAndSettle();
        expect(width(), closeTo(150, .01));
        final top = tester.getTopLeft(playKey).dy;
        await mouse.moveTo(tester.getCenter(playKey));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(playKey).dy,
          reduced ? closeTo(top, .01) : lessThan(top - 1),
        );
        await tester.tap(playKey);
        expect(actions, ['toggle']);
        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 2001));
        await tester.pump(const Duration(milliseconds: 70));
        final mid = width();
        expect(mid, reduced ? closeTo(40, .01) : inExclusiveRange(40, 150));
        await mouse.moveTo(tester.getCenter(find.byType(FloatingStage)));
        await tester.pump();
        if (!reduced) expect(width(), closeTo(mid, .02));
        await tester.pumpAndSettle();
        expect(width(), closeTo(150, .01));
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  test(
    'packets tolerate split UTF-8, unrelated output and malformed lines',
    () async {
      final data = {'type': 'state', 'title': '浮窗🎵\n第二行'};
      final bytes = utf8.encode(
        'engine log\r\n@aonia/player/1 {bad}\n${playerPacket(data)}\r\n',
      );
      expect(
        await playerPackets(Stream.fromIterable(bytes.map((byte) => [byte])))
            .toList(),
        [data],
      );
    },
  );

  test('line cursors preserve lyrics, ignore previous songs and distinguish repeated lines', () {
    final first = const FloatingState().merge({
      'type': 'state',
      'track': 'a',
      'title': '甲',
      'active': 0,
      'loaded': true,
      'lyrics': [
        [0, '一样'],
        [4000, '一样'],
      ],
    });
    final second = first.merge({'type': 'cursor', 'track': 'a', 'active': 1});
    expect(second.active, 1);
    expect(second.title, '甲');
    expect(second.lines, same(first.lines));
    final resumed = second.merge({
      'type': 'state',
      'track': 'a',
      'active': 1,
      'playing': true,
      'loaded': true,
    });
    expect(resumed.lines, same(first.lines));
    expect(resumed.playing, isTrue);
    final next = resumed.merge({'type': 'state', 'track': 'b'});
    expect(next.lines, isEmpty);
    expect(next.active, -1);
    expect(next.loaded, isFalse);
    expect(
      next.merge({'type': 'cursor', 'track': 'a', 'active': 0}),
      same(next),
    );
  });

  for (final size in [
    const Size(326, 216),
    const Size(416, 324),
    const Size(720, 400),
  ]) {
    testWidgets(
      'cover stays fixed throughout short, long and repeated lyrics at $size',
      (tester) async {
        await showLayout(tester, size: size);
        await tester.pumpAndSettle();
        final initial = tester.getRect(keyed('floating-cover'));
        for (final active in [1, 2, 0]) {
          await showLayout(tester, size: size, active: active);
          expect(tester.getRect(keyed('floating-cover')), initial);
          await tester.pump(const Duration(milliseconds: 85));
          expect(tester.getRect(keyed('floating-cover')), initial);
          await tester.pumpAndSettle();
          expect(tester.getRect(keyed('floating-cover')), initial);
        }
        final lyrics = tester.getRect(keyed('float-lyrics-cell'));
        if (size.width < 560) {
          expect(lyrics.top, greaterThan(initial.bottom));
          expect(
            find.text(words[1].text),
            size.height > 240 ? findsOneWidget : findsNothing,
          );
        } else {
          expect(lyrics.left, greaterThan(initial.right));
          expect(find.text('歌手'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'wide lyrics follow the current index, including reverse seeks; taps return the row index',
    (tester) async {
      const size = Size(720, 338);
      final lines = List.generate(
        36,
        (index) => LyricLine(Duration(seconds: index), '重复歌词 ${index % 3}'),
      );
      int? tapped;
      Future<void> show(int active) async {
        await showLayout(
          tester,
          size: size,
          active: active,
          lines: lines,
          onSeek: (index) => tapped = index,
        );
        await tester.pumpAndSettle();
      }

      await show(0);
      await show(28);
      final viewport = tester.getRect(keyed('lyrics-lines'));
      expect(viewport.contains(tester.getCenter(keyed('lyric-28'))), isTrue);
      expect(tester.widget<SpringTap>(keyed('lyric-28')).selected, isTrue);
      expect(tester.widget<SpringTap>(keyed('lyric-27')).selected, isFalse);
      await tester.tap(keyed('lyric-27'));
      expect(tapped, 27);
      await show(2);
      expect(viewport.contains(tester.getCenter(keyed('lyric-2'))), isTrue);
    },
  );

  testWidgets(
    'resizing across the breakpoint is interruptible and respects reduced motion',
    (tester) async {
      const small = Size(410, 318), wide = Size(675, 318);
      await showLayout(tester, size: small);
      await tester.pumpAndSettle();
      final smallCover = tester.getRect(keyed('floating-cover'));
      await showLayout(tester, size: wide);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      final middle = tester.getRect(keyed('floating-cover'));
      expect(middle, isNot(smallCover));
      await showLayout(tester, size: small);
      await tester.pumpAndSettle();
      expect(tester.getRect(keyed('floating-cover')), smallCover);
      await showLayout(tester, size: wide, reduced: true);
      await tester.pump();
      final end = tester.getRect(keyed('floating-cover'));
      expect(middle, isNot(end));
      expect(
        tester.getRect(keyed('float-lyrics-cell')).left,
        greaterThan(end.right),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('native resize tracks the pointer without a layout tween', (
    tester,
  ) async {
    const narrow = Size(410, 318), wide = Size(675, 318);
    await showLayout(tester, size: narrow);
    await tester.pumpAndSettle();
    final first = tester.getRect(keyed('floating-cover'));
    await showLayout(tester, size: wide, nativeMoving: true);
    final dragged = tester.getRect(keyed('floating-cover'));
    expect(dragged, isNot(first));
    expect(
      tester.getRect(keyed('float-lyrics-cell')).left,
      greaterThan(dragged.right),
    );
    await showLayout(tester, size: wide);
    await tester.pumpAndSettle();
    expect(tester.getRect(keyed('floating-cover')), dragged);
  });

  testWidgets(
    'short wide window pairs a stable sleeve with a lyric and its credit',
    (tester) async {
      const size = Size(560, 212);
      await showLayout(tester, size: size);
      await tester.pumpAndSettle();
      final cover = tester.getRect(keyed('floating-cover'));
      final lyric = tester.getRect(keyed('float-lyrics-cell'));
      final meta = tester.getRect(keyed('float-meta-cell'));
      expect(lyric.left, greaterThan(cover.right));
      expect(lyric.left, meta.left);
      expect(lyric.width, greaterThan(size.width * .55));
      expect(lyric.top, greaterThan(meta.bottom));
      await showLayout(tester, size: size, active: 1);
      await tester.pumpAndSettle();
      expect(tester.getRect(keyed('floating-cover')), cover);
    },
  );

  testWidgets('empty lyrics and large text fit a minimum window', (
    tester,
  ) async {
    await showLayout(tester, size: const Size(326, 208), lines: [], scale: 2.3);
    await tester.pumpAndSettle();
    expect(find.text('暂无歌词'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'micro floating window fits 236x88 cleanly with clear gap between song and lyrics',
    (tester) async {
      for (final size in [const Size(236, 88), const Size(300, 118)]) {
        await showLayout(tester, size: size, active: 0);
        await tester.pumpAndSettle();
        final cover = tester.getRect(keyed('floating-cover'));
        final meta = tester.getRect(keyed('float-meta-cell'));
        final lyric = tester.getRect(keyed('float-lyrics-cell'));
        expect(meta.left, greaterThanOrEqualTo(cover.right + 12));
        expect(lyric.left, closeTo(meta.left, 0.5));
        expect(lyric.top - meta.bottom, greaterThanOrEqualTo(7));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'ribbon floating layout gives generous spacing between cover, song meta, and lyrics',
    (tester) async {
      await showLayout(tester, size: const Size(520, 192), active: 1);
      await tester.pumpAndSettle();
      final cover = tester.getRect(keyed('floating-cover'));
      final meta = tester.getRect(keyed('float-meta-cell'));
      final lyric = tester.getRect(keyed('float-lyrics-cell'));
      expect(meta.left - cover.right, greaterThanOrEqualTo(20));
      expect(lyric.top - meta.bottom, greaterThanOrEqualTo(13));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('FloatingStage uses translucent liquid glass window frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: SizedBox(
            width: 520,
            height: 192,
            child: FloatingStage(
              data: const FloatingState(
                track: 'cloud:1',
                title: '蝶恋',
                artist: '梶',
                lines: words,
                active: 0,
                loaded: true,
              ),
              control: (action, [index]) {},
              dock: () {},
              close: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final glass = tester.widget<LiquidSurface>(find.byType(LiquidSurface));
    expect(glass.windowFrame, isTrue);
    expect(glass.density, lessThanOrEqualTo(.30));
    expect(tester.takeException(), isNull);
  });
}
