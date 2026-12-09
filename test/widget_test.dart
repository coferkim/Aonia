import 'dart:async';

import 'package:aonia/main.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import 'support/studio_fixture.dart';

Finder keyed(String id) => find.byKey(ValueKey(id));
Future<void> tapKey(WidgetTester tester, String id) async {
  await tester.tap(keyed(id));
  await tester.pumpAndSettle();
}

Future<void> launch(
  WidgetTester tester,
  TestStudio studio, {
  Size size = const Size(390, 844),
  bool reduced = false,
  double scale = 1,
  bool isolateHome = true,
}) async {
  final feature = studio.featureCall;
  if (isolateHome) studio.featureCall = fixtureDiscovery;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MediaQuery.fromView(
      view: tester.view,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: AoniaApp(connect: () async => studio),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  studio.featureCall = feature;
}

void main() {
  testWidgets(
    'portrait artwork still covers wide cards during and after its fade',
    (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 600,
              height: 180,
              child: Builder(
                builder: (context) => artworkFrame(
                  context,
                  const SizedBox(
                    key: ValueKey('photo-pixels'),
                    width: 90,
                    height: 160,
                  ),
                  0,
                  false,
                  const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(keyed('photo-pixels')), const Size(600, 180));
    },
  );
  testWidgets(
    'shared button hover fades in and out and an outgoing overlay yields input',
    (tester) async {
      final focus = FocusManager.instance,
          strategy = FocusManager.instance.highlightStrategy;
      focus.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => focus.highlightStrategy = strategy);
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: visible,
              builder: (context, shown, _) => reveal(
                context,
                !shown
                    ? null
                    : SpringTap(
                        key: const ValueKey('test-hover'),
                        label: '选择',
                        hint: false,
                        onTap: () => visible.value = false,
                        child: const SizedBox(
                          width: 120,
                          height: 48,
                          child: Center(child: Text('选择')),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      final button = keyed('test-hover');
      await tester.pumpAndSettle();
      double highlight() {
        final decoration =
            tester
                    .widgetList<DecoratedBox>(
                      find.descendant(
                        of: button,
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .firstWhere(
                      (box) => box.position == DecorationPosition.foreground,
                    )
                    .decoration
                as BoxDecoration;
        return decoration.color!.a;
      }

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(button));
      await tester.pump();
      expect(highlight(), 0);
      await tester.pump(const Duration(milliseconds: 110));
      final middle = highlight();
      expect(middle, inExclusiveRange(.012, .045));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(highlight(), closeTo(middle, .003));
      await tester.pump(const Duration(milliseconds: 100));
      expect(highlight(), inExclusiveRange(0, middle));
      await mouse.removePointer();
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(button, findsOneWidget);
      expect(button.hitTestable(), findsNothing);
      expect(
        tester
            .widgetList<SizeTransition>(find.byType(SizeTransition))
            .any(
              (transition) =>
                  transition.sizeFactor.value > 0 &&
                  transition.sizeFactor.value < 1,
            ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(button, findsNothing);
    },
  );
  testWidgets(
    'a cancelled droplet drag stays on the current page and a later swipe can still select',
    (tester) async {
      final studio = TestStudio();
      await launch(tester, studio);
      final start = tester.getCenter(keyed('nav-0'));
      final cancelled = await tester.startGesture(start);
      await cancelled.moveBy(const Offset(150, 0));
      await tester.pump();
      expect(find.text('推荐新歌'), findsOneWidget);
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(find.text('推荐新歌'), findsOneWidget);
      final swipe = await tester.startGesture(start);
      await swipe.moveBy(const Offset(160, 0));
      await tester.pump();
      await swipe.up();
      await tester.pumpAndSettle();
      expect(find.text('朋友圈'), findsOneWidget);
    },
  );
  testWidgets(
    'mini player opens controls, can pause, seek, inspect lyrics and select another track',
    (tester) async {
      final studio = TestStudio();
      await launch(tester, studio);
      await tapKey(tester, 'track-cloud:101');
      expect(studio.played, [fixtureTracks.first.id]);
      await tapKey(tester, 'open-player');
      expect(find.text('正在播放'), findsOneWidget);
      await tapKey(tester, 'sheet-play');
      expect(studio.output.calls.last, 'pause');
      await tapKey(tester, 'sheet-play');
      expect(studio.output.calls.last, 'resume');
      await tester.drag(keyed('playback-track'), const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(studio.output.calls.last, startsWith('seek:'));
      await tester.tap(keyed('sheet-cover'));
      await tester.pumpAndSettle();
      expect(find.text('海岸'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);
      expect(keyed('sheet-play'), findsOneWidget);
      await tapKey(tester, 'sheet-play');
      expect(studio.output.calls.last, 'pause');
      await tapKey(tester, 'sheet-play');
      expect(studio.output.calls.last, 'resume');

      await tapKey(tester, 'player-comments');
      expect(find.text('歌曲评论'), findsOneWidget);
      expect(keyed('comment-draft').hitTestable(), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('海岸'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);

      await tester.tap(keyed('sheet-queue'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('track-cloud:103').hitTestable().last);
      await tester.pumpAndSettle();
      expect(studio.played.last, fixtureTracks.last.id);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(keyed('mini-glass'), findsNothing);
      await tester.pumpAndSettle();
      expect(keyed('open-player'), findsOneWidget);
    },
  );

  testWidgets(
    'online requires an explicit submit; stale, empty and failed requests do not replace a newer search',
    (tester) async {
      final first = Completer<List<StudioTrack>>();
      final studio = TestStudio()
        ..remoteSearch = (term) async {
          if (term == 'A') return first.future;
          if (term == 'B') throw StateError('offline');
          return [fixtureTracks.last];
        };
      await launch(tester, studio);
      await tapKey(tester, 'search');

      await tester.enterText(keyed('search-input'), 'A');
      await tester.pump();
      expect(studio.terms, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.enterText(keyed('search-input'), 'B');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('搜索失败，请重试'), findsOneWidget);
      await tester.enterText(keyed('search-input'), 'C');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      first.complete([]);
      await tester.pumpAndSettle();
      expect(keyed('track-cloud:103').hitTestable(), findsOneWidget);
      expect(studio.terms, ['A', 'B', 'C']);
    },
  );

  testWidgets('reduced motion, narrow layout and large text remain usable', (
    tester,
  ) async {
    final studio = TestStudio();
    await launch(
      tester,
      studio,
      size: const Size(320, 568),
      reduced: true,
      scale: 1.7,
    );
    expect(quiet(tester.element(keyed('nav-1'))), true);
    final gesture = await tester.startGesture(
      tester.getCenter(keyed('track-cloud:101')),
    );
    await tester.pump(const Duration(milliseconds: 65));
    expect(
      tester
          .widget<ScaleTransition>(
            find
                .descendant(
                  of: keyed('track-cloud:101'),
                  matching: find.byType(ScaleTransition),
                )
                .first,
          )
          .scale
          .value,
      1,
    );
    await gesture.cancel();
    await tester.tap(keyed('nav-1'));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<RoundTool>(keyed('open-charts')).label, '排行榜');
    await tapKey(tester, 'nav-0');
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -270),
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'track-cloud:101');
    await tapKey(tester, 'open-player');
    expect(find.text('正在播放'), findsOneWidget);
  });

  testWidgets(
    'touch feedback starts on contact, can reverse before settling and cancels without playing',
    (tester) async {
      final studio = TestStudio();
      await launch(tester, studio);
      final button = keyed('track-cloud:101');
      double scale() => tester
          .widget<ScaleTransition>(
            find
                .descendant(of: button, matching: find.byType(ScaleTransition))
                .first,
          )
          .scale
          .value;
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final pressed = scale();
      expect(pressed, inExclusiveRange(.97, 1));
      await gesture.cancel();
      expect(scale(), closeTo(pressed, .001));
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(studio.played, isEmpty);
    },
  );

  testWidgets(
    'lyric loading, error, retry and lines crossfade without exposing the outgoing action',
    (tester) async {
      var request = Completer<String>();
      final studio = TestStudio()..readLyrics = (_) => request.future;
      await launch(tester, studio);
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'open-player');
      await tester.tap(keyed('sheet-cover'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(keyed('lyrics-loading'), findsOneWidget);
      request.completeError(StateError('network unavailable'));
      await tester.pumpAndSettle();
      expect(keyed('lyrics-error'), findsOneWidget);
      request = Completer<String>();
      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));
      expect(find.text('重试').hitTestable(), findsNothing);
      request.complete('[ar:歌手]\n[00:00.50]海岸');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final fades = tester.widgetList<FadeTransition>(
        find.ancestor(
          of: keyed('lyrics-lines'),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(
        fades.map((fade) => fade.opacity.value),
        contains(inExclusiveRange(0.0, 1.0)),
      );
      await tester.pumpAndSettle();
      expect(find.text('海岸'), findsOneWidget);
      expect(keyed('lyrics-loading'), findsNothing);
    },
  );
}
