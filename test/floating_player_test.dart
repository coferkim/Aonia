import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/floating_layout.dart';
import 'package:aonia/ui/floating_player.dart';
import 'package:aonia/ui/floating_wire.dart';
import 'package:aonia/ui/liquid_surface.dart';
import 'package:aonia/ui/player_presence.dart';
import 'package:aonia/ui/window_chrome.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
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
  testWidgets(
    'caption fades into a fixed slot without resizing the library per frame',
    (tester) async {
      final scrim = WindowScrim();
      addTearDown(scrim.dispose);
      var mode = 1;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        windowChannel,
        (call) async => call.method == 'state' ? mode : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(windowChannel, null),
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        CupertinoApp(
          navigatorKey: navigator,
          navigatorObservers: [scrim],
          builder: (_, child) => WindowChrome(scrim: scrim, child: child!),
          home: const SizedBox.expand(),
        ),
      );
      await tester.pumpAndSettle();
      double top() => tester.getTopLeft(keyed('window-content')).dy;
      double alpha() =>
          tester.widget<Opacity>(keyed('window-caption-reveal')).opacity;
      expect(top(), 36);
      for (final restore in [0, 1]) {
        mode = 2;
        WindowChrome.syncState();
        unawaited(
          navigator.currentState!.push(
            PageRouteBuilder<void>(
              settings: const RouteSettings(name: 'aonia/full-player'),
              pageBuilder: (_, _, _) => const SizedBox.expand(),
              reverseTransitionDuration: const Duration(milliseconds: 240),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(top(), 0);
        navigator.currentState!.pop();
        await tester.pump();
        expect(top(), 36);
        expect(alpha(), 0);
        if (restore == 1) {
          mode = restore;
          WindowChrome.syncState();
        }
        await tester.pump(const Duration(milliseconds: 120));
        expect(top(), 36);
        expect(alpha(), inExclusiveRange(0, 1));
        await tester.pump(const Duration(milliseconds: 120));
        expect(top(), 36);
        expect(alpha(), 1);
        mode = restore;
        WindowChrome.syncState();
        await tester.pumpAndSettle();
        expect(top(), 36);
      }
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'floating captions separate the lead and following line without clipping',
    (tester) async {
      for (final size in [
        const Size(520, 192),
        const Size(700, 88),
        const Size(416, 340),
      ]) {
        await showLayout(tester, size: size);
        await tester.pumpAndSettle();
        final lead = tester.getRect(find.text(words.first.text));
        final next = tester.getRect(find.text(words[1].text));
        expect(next.top - lead.bottom, greaterThanOrEqualTo(10));
        expect(
          next.bottom,
          lessThanOrEqualTo(
            tester.getRect(keyed('float-lyrics-cell')).bottom + .01,
          ),
        );
      }
    },
  );

  testWidgets('expanded floating window gives each lyric a clear baseline', (
    tester,
  ) async {
    final lines = List.generate(
      12,
      (i) => LyricLine(Duration(seconds: i), '歌词 $i'),
    );
    await showLayout(
      tester,
      size: const Size(720, 360),
      active: 4,
      lines: lines,
      onSeek: (_) {},
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(keyed('lyric-5')).dy -
          tester.getCenter(keyed('lyric-4')).dy,
      greaterThan(53),
    );
  });

  testWidgets(
    'compact lead-in waits for the first line instead of singing it early',
    (tester) async {
      await showLayout(
        tester,
        size: const Size(260, 96),
        active: -1,
        lines: words.sublist(1),
      );
      await tester.pumpAndSettle();
      expect(find.text('前奏'), findsOneWidget);
      expect(find.text(words[1].text), findsNothing);
    },
  );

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
        await tester.pump(const Duration(milliseconds: 299));
        expect(playKey.hitTestable(), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        expect(playKey.hitTestable(), findsNothing);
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

  testWidgets(
    'floating controls leave the lyric and title clear during hover and resize',
    (tester) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final stage = find.byType(FloatingStage);
      final glass = keyed('float-transport-glass');
      Finder button(String label) => find.byWidgetPredicate(
        (widget) => widget is RoundTool && widget.label == label,
      );
      for (final size in const [
        Size(236, 88),
        Size(236, 148),
        Size(236, 196),
        Size(254, 283),
        Size(326, 216),
        Size(364, 88),
        Size(414, 110),
        Size(520, 88),
        Size(700, 112),
        Size(416, 324),
        Size(520, 192),
        Size(560, 212),
        Size(525, 275),
        Size(740, 380),
      ]) {
        for (final scale in [1.0, 1.6]) {
          await tester.pumpWidget(
            CupertinoApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: Center(
                    child: SizedBox.fromSize(
                      size: size,
                      child: FloatingStage(
                        data: const FloatingState(
                          track: 'cloud:1',
                          title: 'Long title / 一首非常长的歌',
                          artist: '很长很长的歌手名字',
                          lines: words,
                          active: 1,
                          loaded: true,
                          previous: true,
                          next: true,
                        ),
                        control: (_, [index]) {},
                        close: () {},
                        dock: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          void check() {
            expect(tester.takeException(), isNull, reason: '$size at $scale');
            final visible = tester
                .widget<Opacity>(
                  find
                      .ancestor(of: glass, matching: find.byType(Opacity))
                      .first,
                )
                .opacity;
            if (visible == 0) return;
            for (final key in ['float-lyrics-cell', 'float-meta-cell']) {
              final cell = keyed(key);
              final child = tester.widget<Positioned>(cell).child;
              if (child is Opacity && child.opacity == 0) continue;
              for (final item in [
                glass,
                button('继续播放'),
                button('下一首'),
                button('上一首'),
                button('关闭悬浮窗'),
                button('返回主窗口'),
                keyed('float-resize-grip'),
                find.byWidgetPredicate((w) => w is PlayerGrip && !w.resize),
              ]) {
                final rect = tester.getRect(item);
                final text = tester.getRect(cell);
                expect(
                  text.overlaps(rect),
                  isFalse,
                  reason: '$size at $scale, $key $text vs $item $rect',
                );
              }
            }
          }

          await mouse.moveTo(tester.getCenter(stage));
          await tester.pump();
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 25));
            check();
          }
          await tester.pumpAndSettle();
          check();
          expect(button('继续播放').hitTestable(), findsOneWidget);
          await mouse.moveTo(Offset.zero);
          await tester.pump(const Duration(milliseconds: 300));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 25));
            check();
          }
          await tester.pumpAndSettle();
          expect(button('继续播放').hitTestable(), findsNothing);
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('minimum window hands off from text to playable controls', (
    tester,
  ) async {
    const size = Size(236, 88);
    final actions = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(windowChannel, (call) async {
      if (call.method == 'resize') actions.add('resize');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(windowChannel, null));
    final playing = ValueNotifier(true);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: SizedBox.fromSize(
            size: size,
            child: ValueListenableBuilder(
              valueListenable: playing,
              builder: (_, value, _) => FloatingStage(
                data: FloatingState(
                  track: 'cloud:1',
                  title: '很长的歌曲名称',
                  artist: '歌手',
                  lines: words,
                  active: 1,
                  loaded: true,
                  playing: value,
                  previous: true,
                  next: true,
                ),
                control: (action, [index]) {
                  actions.add(action);
                  if (action == 'toggle') playing.value = !playing.value;
                },
                close: () {},
                dock: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final stage = find.byType(FloatingStage);
    final glass = keyed('float-transport-glass');
    Finder button(String label) => find.byWidgetPredicate(
      (widget) => widget is RoundTool && widget.label == label,
    );
    double opacityOf(Finder finder, {bool descendant = false}) => tester
        .widget<Opacity>(
          (descendant
                  ? find.descendant(of: finder, matching: find.byType(Opacity))
                  : find.ancestor(of: finder, matching: find.byType(Opacity)))
              .first,
        )
        .opacity;
    double metaOpacity() =>
        opacityOf(keyed('float-meta-cell'), descendant: true);
    double lyricOpacity() =>
        opacityOf(keyed('float-lyrics-cell'), descendant: true);
    expect(metaOpacity(), 1);
    expect(lyricOpacity(), 1);
    expect(button('暂停').hitTestable(), findsNothing);
    final cover = tester.getRect(keyed('floating-cover'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(stage));
    await tester.pump();
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (opacityOf(glass) > 0) {
        expect(metaOpacity(), 0);
        expect(lyricOpacity(), 0);
      }
    }
    await tester.pumpAndSettle();
    expect(tester.getRect(keyed('floating-cover')), cover);
    final resize = keyed('float-resize-grip');
    expect(tester.getRect(resize).left, greaterThan(cover.right));
    expect(resize.hitTestable(), findsOneWidget);
    expect(tester.getRect(glass).left, greaterThan(cover.right));
    expect(
      tester.getRect(glass).bottom,
      lessThan(tester.getRect(stage).bottom),
    );
    expect(
      tester.getRect(glass).top,
      greaterThan(tester.getRect(button('关闭悬浮窗')).bottom),
    );
    for (final label in ['上一首', '暂停', '下一首']) {
      expect(button(label).hitTestable(), findsOneWidget);
      await tester.tap(button(label));
      await tester.pumpAndSettle();
    }
    expect(actions, ['previous', 'toggle', 'next']);
    expect(button('继续播放').hitTestable(), findsOneWidget);
    await tester.drag(resize, const Offset(-25, 12));
    expect(actions.last, 'resize');

    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(button('继续播放').hitTestable(), findsNothing);
    expect(metaOpacity(), 1);
    expect(lyricOpacity(), 1);
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });

  testWidgets('widening at minimum height gives lyrics their own column', (
    tester,
  ) async {
    Future<void> show(Size size, {bool moving = false}) => tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: SizedBox.fromSize(
            size: size,
            child: FloatingStage(
              moving: moving,
              data: const FloatingState(
                track: 'cloud:1',
                title: '曲名',
                artist: '歌手',
                lines: words,
                active: 0,
                loaded: true,
              ),
              control: (_, [index]) {},
              close: () {},
              dock: () {},
            ),
          ),
        ),
      ),
    );
    await show(const Size(236, 88));
    await tester.pumpAndSettle();
    await show(const Size(700, 88), moving: true);
    await tester.pumpAndSettle();
    final meta = tester.getRect(keyed('float-meta-cell'));
    final lyric = tester.getRect(keyed('float-lyrics-cell'));
    final glass = tester.getRect(keyed('float-transport-glass'));
    final current = find.descendant(
      of: keyed('float-lyrics-cell'),
      matching: find.text(words.first.text),
    );
    expect(lyric.left, greaterThan(meta.right));
    expect(lyric.center.dy, closeTo(meta.center.dy, .5));
    expect(glass.left, greaterThan(lyric.right));
    expect(current.hitTestable(), findsOneWidget);
    expect(find.text(words[1].text), findsOneWidget);
    expect(tester.widget<Text>(current).style!.shadows, hasLength(2));
    expect(tester.takeException(), isNull);
  });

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

  testWidgets(
    'FloatingStage uses translucent liquid glass window frame and semicircle corners at min height',
    (tester) async {
      Widget buildStage(Size size) => CupertinoApp(
        home: Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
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
      );

      await tester.pumpWidget(buildStage(const Size(520, 192)));
      await tester.pumpAndSettle();
      final glass = tester.widget<LiquidSurface>(find.byType(LiquidSurface));
      expect(glass.windowFrame, isTrue);
      expect(glass.density, lessThanOrEqualTo(.22));
      expect(glass.radius, 44);
      expect(tester.takeException(), isNull);

      // At minimum height (88dip), radius equals height / 2 (44dip) forming exact semicircles.
      await tester.pumpWidget(buildStage(const Size(236, 88)));
      await tester.pumpAndSettle();
      final clip = tester.widget<ClipRRect>(keyed('floating-glass-clip'));
      expect(clip.borderRadius, BorderRadius.circular(44));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'FloatingPlayerApp root preserves per-pixel alpha outside capsule and translucent glass inside',
    (tester) async {
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(520, 192);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: CupertinoApp(
            debugShowCheckedModeBanner: false,
            theme: const CupertinoThemeData(
              brightness: Brightness.light,
              scaffoldBackgroundColor: Color(0x00000000),
            ),
            builder: (context, _) => FloatingStage(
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
      );
      await tester.pumpAndSettle();

      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.0);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      expect(bytes, isNotNull);
      int alphaAt(int x, int y) => bytes![(y * 520 + x) * 4 + 3];
      // Outside the 44px corner arc must be completely transparent (alpha == 0).
      expect(alphaAt(2, 2), 0);
      expect(alphaAt(517, 2), 0);
      expect(alphaAt(2, 189), 0);
      expect(alphaAt(517, 189), 0);
      // Inside the glass panel (open background area) must stay genuinely translucent.
      expect(alphaAt(450, 145), inInclusiveRange(12, 110));
      // Cover art region must render visible opaque content.
      expect(alphaAt(70, 96), greaterThan(200));
    },
  );
}
