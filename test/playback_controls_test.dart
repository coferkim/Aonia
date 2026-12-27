import 'dart:async';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/system_playback.dart';
import 'package:aonia/ui/cover_swipe.dart';
import 'package:aonia/ui/floating_player.dart';
import 'package:aonia/ui/floating_wire.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/playback_shortcuts.dart';
import 'package:aonia/ui/record_sleeve.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:audio_service/audio_service.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

void main() {
  test('swipe previews respect shuffle history and queued songs', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.play(fixtureTracks.first, fixtureTracks);
    expect(studio.peekSkip(-1), fixtureTracks.last);
    studio.setMode(QueueMode.shuffle);
    final next = studio.peekSkip(1);
    expect(next, isNotNull);
    expect(studio.peekSkip(1), next);
    expect(backend.played, hasLength(1));
    await studio.skip(1);
    expect(studio.current, next);
    expect(studio.peekSkip(-1), fixtureTracks.first);
    await studio.skip(-1);
    expect(studio.current, fixtureTracks.first);
    await studio.playNext(fixtureTracks.last);
    expect(studio.peekSkip(1), fixtureTracks.last);
    await studio.skip(1);
    expect(studio.current, fixtureTracks.last);
  });

  testWidgets(
    'desktop sleeve pages track the drag and survive delayed playback',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(CupertinoApp(home: PlayerSheet(studio: studio)));
      await tester.pumpAndSettle();
      final sleeve = keyed('desk-art');
      final frame = tester.getRect(sleeve);
      final lane = tester.getRect(keyed('desk-reading'));
      Finder art(int i) => find.descendant(
        of: sleeve,
        matching: find.byWidgetPredicate(
          (w) => w is RecordArt && w.track.id == fixtureTracks[i].id,
        ),
      );
      Finder record(int index) =>
          find.ancestor(of: art(index), matching: find.byType(RecordSleeve));
      final ready = Completer<void>();
      backend.beforePlay = (_) => ready.future;
      final drag = await tester.startGesture(
        frame.center,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-90, 0));
      await tester.pump();
      expect(tester.getCenter(art(0)).dx, closeTo(frame.center.dx - 90, 1));
      expect(
        (tester.getCenter(record(0)) - tester.getCenter(art(0))).distance,
        lessThan(2),
      );
      expect(
        (tester.getCenter(record(1)) - tester.getCenter(art(1))).distance,
        lessThan(2),
      );
      expect(
        tester.getRect(record(1)).left,
        greaterThan(tester.getRect(record(0)).right + frame.width * .25),
      );
      expect(
        find.descendant(of: sleeve, matching: find.byType(RecordRotation)),
        findsNWidgets(2),
      );
      expect(tester.getRect(keyed('desk-reading')), lane);
      expect(backend.played, hasLength(1));
      final preview = tester.element(art(1));
      final released = tester.getCenter(record(1)).dx;
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getCenter(record(1)).dx, lessThan(released));
      expect(studio.current, fixtureTracks.first);
      ready.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.element(art(1)), preview);
      expect(tester.getRect(record(1)), frame);
      expect(art(0), findsNothing);
      expect(studio.current, fixtureTracks[1]);
      backend.beforePlay = null;
      backend.denyPlayback = true;
      final back = await tester.startGesture(frame.center);
      await back.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(
        (tester.getCenter(record(0)) - tester.getCenter(art(0))).distance,
        lessThan(2),
      );
      expect(tester.getCenter(record(1)).dx, closeTo(frame.center.dx + 100, 1));
      expect(
        tester.getRect(record(0)).right,
        lessThan(tester.getRect(record(1)).left),
      );
      await back.up();
      await tester.pumpAndSettle();
      expect(art(0), findsNothing);
      expect(tester.getRect(record(1)), frame);
      expect(backend.played, hasLength(2));
      // A mouse still over the jacket tilts the art within the settled sleeve.
      await drag.moveTo(frame.topLeft + const Offset(35, 35));
      await tester.pumpAndSettle();
      expect(tester.getRect(record(1)), frame);
      await drag.moveTo(const Offset(2, 2));
      await drag.removePointer();
      await tester.pumpAndSettle();
      expect(tester.getRect(record(1)), frame);
      expect(tester.getRect(art(1)), frame);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'phone cover swipes switch tracks without turning over to lyrics',
    (tester) async {
      final backend = TestStudio();
      await launch(tester, backend);
      await tapKey(tester, 'track-cloud:101');
      final mini = find.descendant(
        of: keyed('open-player'),
        matching: find.byType(CoverSwipe),
      );
      await tester.drag(mini, const Offset(-66, 0));
      await tester.pumpAndSettle();
      expect(backend.played.last, fixtureTracks[1].id);
      expect(find.byType(PlayerSheet), findsNothing);
      await tapKey(tester, 'open-player');
      Finder cover() => find.descendant(
        of: keyed('sheet-cover'),
        matching: find.byType(CoverSwipe),
      );

      await tester.timedDrag(
        cover(),
        const Offset(-24, 0),
        const Duration(milliseconds: 350),
      );
      await tester.pumpAndSettle();
      expect(backend.played, [fixtureTracks[0].id, fixtureTracks[1].id]);
      expect(cover(), findsOneWidget);

      await tester.drag(cover(), const Offset(130, 0));
      await tester.pumpAndSettle();
      expect(backend.played.last, fixtureTracks[0].id);
      await tester.drag(cover(), const Offset(-130, 0));
      await tester.pumpAndSettle();
      expect(backend.played.last, fixtureTracks[1].id);
      expect(cover(), findsOneWidget);
      await tester.tap(cover());
      await tester.pumpAndSettle();
      expect(find.text('海岸'), findsOneWidget);
      expect(backend.played, [
        for (final i in [0, 1, 0, 1]) fixtureTracks[i].id,
      ]);
    },
  );

  testWidgets('cover feedback respects reduced motion and a second finger', (
    tester,
  ) async {
    final art = GlobalKey();
    int skips = 0;
    Future<void> show(bool reduced) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: Center(
                child: CoverSwipe(
                  trackId: 'song',
                  next: () async => skips++,
                  child: SizedBox.square(key: art, dimension: 220),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final cover = find.byType(CoverSwipe);
    for (final reduced in [false, true]) {
      await show(reduced);
      final start = tester.getCenter(find.byKey(art)).dx;
      final first = await tester.startGesture(tester.getCenter(cover));
      await first.moveBy(const Offset(-70, 0));
      await tester.pump();
      expect(
        tester.getCenter(find.byKey(art)).dx,
        reduced ? start : lessThan(start),
      );
      final second = await tester.startGesture(tester.getCenter(cover));
      await first.moveBy(const Offset(-40, 0));
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      expect(skips, 0);
      expect(tester.getCenter(find.byKey(art)).dx, closeTo(start, .01));
    }
    await tester.drag(cover, const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(skips, 1);
  });

  testWidgets('cover remains continuous while the next track loads', (
    tester,
  ) async {
    final current = ValueNotifier('first');
    final request = Completer<void>();
    addTearDown(current.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: ValueListenableBuilder<String>(
            valueListenable: current,
            builder: (context, track, _) => CoverSwipe(
              key: const ValueKey('transition-cover'),
              trackId: track,
              next: () => request.future,
              child: SizedBox.square(
                dimension: 220,
                child: ColoredBox(
                  key: ValueKey('cover-$track'),
                  color: track == 'first'
                      ? const Color(0xff176e52)
                      : const Color(0xff00649b),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final cover = find.byKey(const ValueKey('transition-cover'));
    await tester.drag(cover, const Offset(-100, 0));
    await tester.pump();
    final start = tester.getCenter(cover).dx;
    final released = tester.getCenter(keyed('cover-first')).dx;
    expect(released, lessThan(start));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getCenter(keyed('cover-first')).dx, closeTo(released, .01));
    expect(keyed('cover-second'), findsNothing);
    current.value = 'second';
    request.complete();
    await tester.pump();
    expect(keyed('cover-first'), findsOneWidget);
    expect(keyed('cover-second'), findsOneWidget);
    expect(tester.getCenter(keyed('cover-first')).dx, closeTo(released, .01));
    expect(tester.getCenter(keyed('cover-second')).dx, greaterThan(start));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getCenter(keyed('cover-first')).dx, lessThan(released));
    expect(tester.getCenter(keyed('cover-second')).dx, greaterThan(start));
    await tester.pumpAndSettle();
    expect(keyed('cover-first'), findsNothing);
    expect(tester.getCenter(keyed('cover-second')).dx, closeTo(start, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a failed cover swipe keeps the current artwork and springs home',
    (tester) async {
      var requests = 0;
      final artwork = ValueNotifier('first');
      addTearDown(artwork.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: ValueListenableBuilder<String>(
              valueListenable: artwork,
              builder: (context, track, _) => CoverSwipe(
                trackId: track,
                next: () async {
                  requests++;
                  throw StateError('not playable');
                },
                child: SizedBox.square(
                  key: ValueKey('failed-cover-$track'),
                  dimension: 220,
                ),
              ),
            ),
          ),
        ),
      );
      final cover = find.byType(CoverSwipe);
      await tester.drag(cover, const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(keyed('failed-cover-first'), findsOneWidget);
      expect(
        tester.getCenter(keyed('failed-cover-first')).dx,
        closeTo(tester.getCenter(cover).dx, .01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'space reaches playback on workspace and fullscreen but not search',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1180, 740));
      await tapKey(tester, 'track-cloud:101');
      const space = LogicalKeyboardKey.space;
      await tester.sendKeyDownEvent(space);
      await tester.pump();
      expect(backend.output.calls.last, 'pause');
      final count = backend.output.calls.length;
      await tester.sendKeyRepeatEvent(space);
      await tester.sendKeyUpEvent(space);
      await tester.pump();
      expect(backend.output.calls, hasLength(count));
      await tester.sendKeyEvent(space);
      await tester.pump();
      expect(backend.output.calls.last, 'resume');

      await tapKey(tester, 'mini-fullscreen');
      await tester.sendKeyEvent(space);
      await tester.pump();
      expect(backend.output.calls.last, 'pause');
      await tester.drag(
        find
            .descendant(
              of: find.byType(TiltCover),
              matching: find.byType(CoverSwipe),
            )
            .hitTestable(),
        const Offset(-130, 0),
      );
      await tester.pumpAndSettle();
      expect(backend.played.last, fixtureTracks[1].id);
      await tapKey(tester, 'exit-fullscreen');

      await tapKey(tester, 'search');
      await tester.enterText(keyed('search-input'), 'hello');
      final beforeTyping = backend.output.calls.length;
      expect(await tester.sendKeyDownEvent(space, character: ' '), isFalse);
      await tester.sendKeyUpEvent(space);
      tester.testTextInput.enterText('hello world');
      await tester.pump();
      expect(find.text('hello world'), findsOneWidget);
      expect(backend.output.calls, hasLength(beforeTyping));
    },
  );

  testWidgets('an existing keyboard button wins over the space shortcut', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    int activations = 0, toggles = 0;
    await tester.pumpWidget(
      CupertinoApp(
        builder: (_, child) => PlaybackShortcuts(
          toggle: () {
            toggles++;
            return true;
          },
          child: child!,
        ),
        home: Center(
          child: CupertinoButton(
            focusNode: focus,
            onPressed: () => activations++,
            child: const Text('Button'),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(activations, 1);
    expect(toggles, 0);
  });

  testWidgets('floating cover sends one checked control per mouse gesture', (
    tester,
  ) async {
    final actions = <String>[];
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: SizedBox(
            width: 650,
            height: 350,
            child: FloatingStage(
              data: const FloatingState(
                track: 'song',
                title: 'Title',
                next: true,
              ),
              control: (action, [index]) => actions.add(action),
              dock: () {},
              close: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cover = keyed('floating-cover');
    await tester.drag(
      cover,
      const Offset(100, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(actions, isEmpty);
    await tester.drag(
      cover,
      const Offset(-100, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(actions, ['next']);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  test(
    'Android headset commands use the live player and keep paused transport',
    () async {
      final backend = TestStudio(), studio = StudioController(backend);
      final handler = AndroidTransport()..studio = studio;
      final bridge = SystemPlayback(studio, handler);
      addTearDown(() {
        bridge.dispose();
        studio.dispose();
      });
      await handler.click();
      expect(backend.played, isEmpty);
      await studio.play(fixtureTracks.first, fixtureTracks);
      await handler.click();
      expect(studio.playing, isFalse);
      expect(handler.playbackState.value.controls, contains(MediaControl.play));
      await handler.click();
      expect(studio.playing, isTrue);
      await Future.wait([handler.click(), handler.click()]);
      expect(studio.playing, isTrue);
      await Future.wait([
        handler.click(MediaButton.next),
        handler.click(MediaButton.next),
      ]);
      expect(studio.current, fixtureTracks.last);
      await handler.click(MediaButton.previous);
      expect(studio.current, fixtureTracks[1]);
      await studio.play(fixtureTracks.first, [fixtureTracks.first]);
      await handler.click(MediaButton.next);
      expect(studio.current, fixtureTracks.first);
      expect(
        backend.played.where((id) => id == fixtureTracks.first.id),
        hasLength(2),
      );
    },
  );

  testWidgets('Windows media commands are distinct and share queue state', (
    tester,
  ) async {
    const channel = WindowsTransport.channel;
    final messenger = tester.binding.defaultBinaryMessenger;
    final updates = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'update') updates.add(call.arguments as Map);
      return null;
    });
    final backend = TestStudio(), studio = StudioController(backend);
    final transport = WindowsTransport(studio);
    final bridge = SystemPlayback(studio, transport);
    addTearDown(() {
      bridge.dispose();
      transport.dispose();
      studio.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
    Future<void> press(String command) async {
      final reply = Completer<ByteData?>();
      unawaited(
        messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall('control', command)),
          reply.complete,
        ),
      );
      channel.codec.decodeEnvelope((await reply.future)!);
    }

    await press('toggle');
    expect(backend.played, isEmpty);
    await studio.play(fixtureTracks.first, fixtureTracks);
    await press('pause');
    await press('pause');
    expect(studio.playing, isFalse);
    expect(backend.output.calls.where((call) => call == 'pause'), hasLength(1));
    await press('play');
    await press('play');
    expect(studio.playing, isTrue);
    expect(
      backend.output.calls.where((call) => call == 'resume'),
      hasLength(1),
    );
    await press('next');
    expect(studio.current, fixtureTracks[1]);
    await press('previous');
    expect(studio.current, fixtureTracks.first);
    expect(updates.last, containsPair('next', true));
    expect(updates.last, containsPair('playing', true));
  });
}
