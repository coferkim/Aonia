import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/artist_page.dart';
import 'package:aonia/ui/genie_sheet.dart';
import 'package:aonia/ui/glass_popover.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  testWidgets(
    'Windows card stays inside canvas, resizes from its fixed right edge and idles only after exit',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1180, 780));
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'open-player');
      Rect bounds() => tester.getRect(find.byType(PlayerSheet));
      final first = bounds();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: first.center);
      expect(keyed('segment-歌词'), findsNothing);
      expect(keyed('segment-队列'), findsNothing);
      final leftArt = tester.getRect(keyed('desk-art')),
          lyrics = tester.getRect(keyed('desk-reading'));
      expect(keyed('mini-glass'), findsNothing);
      expect(keyed('sheet-play'), findsOneWidget);
      for (final id in ['player-comments', 'sheet-volume', 'sheet-like']) {
        final button = tester.getRect(keyed(id));
        expect(button.top, greaterThanOrEqualTo(leftArt.bottom));
        expect(button.right, lessThan(lyrics.left));
      }
      expect(
        find.descendant(
          of: keyed('desk-header'),
          matching: keyed('sheet-queue'),
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'sheet-queue');
      expect(
        tester.widget<MenuLine>(keyed('queue-entry-cloud:101')).selected,
        isTrue,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(keyed('queue-popover-list'), findsNothing);
      await tapKey(tester, 'sheet-queue');
      await tapKey(tester, 'queue-entry-cloud:102');
      expect(
        tester.widget<PlayerSheet>(find.byType(PlayerSheet)).studio.current?.id,
        'cloud:102',
      );
      expect(keyed('queue-popover-list'), findsNothing);
      await tapKey(tester, 'sheet-queue');
      await tapKey(tester, 'queue-entry-cloud:101');
      Future<void> drag(String key, Offset delta) async {
        final at = tester.getCenter(keyed(key));
        await mouse.moveTo(at);
        await mouse.down(at);
        await mouse.moveTo(at + delta);
        await mouse.up();
      }

      await drag('player-drag', const Offset(60, 25));
      await tester.pumpAndSettle();
      expect(bounds().left, closeTo(first.left + 60, 1));
      final moved = bounds();
      await drag('player-resize', const Offset(80, -40));
      await tester.pumpAndSettle();
      expect(bounds().right, closeTo(moved.right, 1));
      expect(bounds().width, closeTo(moved.width - 80, 1));
      await drag('player-drag', const Offset(-1400, -1020));
      await tester.pumpAndSettle();
      expect(bounds().left, closeTo(10, 1));
      await mouse.moveTo(bounds().center);
      await tester.pump(const Duration(seconds: 3));
      expect(keyed('sheet-play'), findsOneWidget);
      await mouse.moveTo(const Offset(1178, 774));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(keyed('sheet-play'), findsOneWidget);
      final art = keyed('desk-art');
      final cover = tester.element(art);
      final awake = tester.getRect(art);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 160));
      final middle = tester.getRect(art);
      await tester.pumpAndSettle();
      final resting = tester.getRect(art);
      expect(tester.element(art), same(cover));
      expect(
        middle.top,
        inExclusiveRange(
          math.min(awake.top, resting.top),
          math.max(awake.top, resting.top),
        ),
      );
      expect(keyed('sheet-play').hitTestable(), findsNothing);
      backend.output.positions.add(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: keyed('desk-reading'), matching: find.text('灯火')),
        findsOneWidget,
      );
      await mouse.moveTo(bounds().center);
      await tester.pumpAndSettle();
      expect(tester.getRect(art), awake);
      expect(keyed('sheet-play').hitTestable(), findsOneWidget);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'landscape Android has no desktop window actions or hover timeout',
    (tester) async {
      await launch(tester, TestStudio(), size: const Size(920, 520));
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'open-player');
      await tester.pump(const Duration(seconds: 3));
      for (final id in ['player-drag', 'player-resize', 'detach-player']) {
        expect(keyed(id), findsNothing);
      }
      expect(keyed('sheet-play'), findsOneWidget);
      await tapKey(tester, 'sheet-queue');
      await tapKey(tester, 'queue-mode');
      await tester.tap(find.text('歌单循环'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PlayerSheet>(find.byType(PlayerSheet)).studio.mode,
        QueueMode.repeatAll,
      );
    },
  );
  testWidgets(
    'music and account identities are distinct, account route uses the linked ID',
    (tester) async {
      final calls = <(NeteaseEndpoint, Json)>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add((endpoint, args));
          return {
            'status': 200,
            'body': {
              'code': 200,
              ...switch (endpoint) {
                NeteaseEndpoint.artistDetail => {
                  'data': {
                    'artist': {'id': 33, 'name': '远山'},
                    'user': {'userId': 720},
                  },
                },
                NeteaseEndpoint.userDetail => {
                  'profile': {'userId': 720, 'nickname': '山'},
                },
                _ => <String, dynamic>{},
              },
            },
          };
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final track = StudioTrack.fromCloud({
        'id': 2,
        'name': '共作',
        'ar': [
          {'id': 33, 'name': '远山'},
          {'id': 44, 'name': '云'},
        ],
      })!;
      await tester.pumpWidget(
        CupertinoApp(home: Center(child: ArtistByline(track, studio))),
      );
      await tapKey(tester, 'byline-cloud:2');
      final portraits = find.byType(SocialImage);
      expect(portraits, findsNWidgets(2));
      expect(
        tester.getBottomLeft(portraits.first).dy,
        lessThan(tester.getTopLeft(find.text('远山')).dy),
      );
      await tester.tap(find.text('远山'));
      await tester.pumpAndSettle();
      expect(find.text('音乐人主页'), findsOneWidget);
      expect(calls.first.$2, {'id': '33'});
      await tapKey(tester, 'artist-account');
      expect(
        calls.firstWhere((entry) => entry.$1 == NeteaseEndpoint.userDetail).$2,
        {'uid': '720'},
      );
    },
  );

  testWidgets(
    'opening runs Genie continuously until full popup; closing withdraws controls, funnels down, then pulls MiniPlayer outward from center',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      // Opening: Genie funnel continues all the way until a = 1.0 (full popup).
      expect(genieControlsProgress(.50, closing: false), 1.0);
      expect(genieFunnelProgress(.88, closing: false), closeTo(.12, .01));
      expect(genieFunnelProgress(1.0, closing: false), 0.0);

      // Closing: controls withdraw immediately first, then Genie funnel contracts.
      expect(genieControlsProgress(1.0, closing: true), 1.0);
      expect(genieFunnelProgress(1.0, closing: true), 0.0);
      expect(genieControlsProgress(.96, closing: true), lessThan(.55));
      expect(genieFunnelProgress(.90, closing: true), 0.0);
      expect(genieControlsProgress(.80, closing: true), 0.0);
      expect(genieFunnelProgress(.80, closing: true), 0.0);
      expect(genieControlsProgress(.395, closing: true), 0.0);
      expect(genieFunnelProgress(.395, closing: true), closeTo(.5, .01));

      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1180, 780));
      await tapKey(tester, 'track-cloud:101');
      // Let Genie shader pre-warm from MiniPlayer before tapping open.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      final fullMiniBefore = tester.getRect(keyed('mini-glass'));

      // Tap open-player and verify Genie funnel continues past 85% (390ms / 460ms)
      // all the way until the popup is completely expanded, AND that live
      // lyrics/content are ALREADY loaded inside the card BEFORE open completes
      // (never waiting until after the popup finishes expanding).
      await tester.tap(keyed('open-player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 380));
      expect(keyed('genie-funnel-paint'), findsOneWidget);
      expect(keyed('lyrics-loading'), findsNothing);
      await tester.pumpAndSettle();

      expect(find.byType(PlayerSheet), findsOneWidget);
      expect(keyed('genie-funnel-paint'), findsNothing);
      expect(
        tester
            .widget<GenieChromeRetract>(keyed('desk-header-retract'))
            .progress,
        1.0,
      );

      // Start dismissing via the close button — must respond immediately!
      await tester.tap(keyed('close-sheet'));
      await tester.pump();
      // Within 24ms controls have already visibly retracted (> 40% faded) while
      // the Genie funnel has not started yet.
      await tester.pump(const Duration(milliseconds: 24));
      final phase1Header = tester
          .widget<GenieChromeRetract>(keyed('desk-header-retract'))
          .progress;
      final phase1Rail = tester
          .widget<GenieChromeRetract>(keyed('desk-rail-retract'))
          .progress;
      expect(phase1Header, inExclusiveRange(0.0, .60));
      expect(phase1Rail, inExclusiveRange(0.0, .60));
      expect(keyed('genie-funnel-paint'), findsNothing);

      // Clean-card beat (~82ms): controls have fully withdrawn, ready to snapshot.
      await tester.pump(const Duration(milliseconds: 58));
      expect(
        tester
            .widget<GenieChromeRetract>(keyed('desk-header-retract'))
            .progress,
        0.0,
      );

      // Phase 2 (~220ms total): Genie funnel shader actively warps the clean card!
      await tester.pump(const Duration(milliseconds: 138));
      await tester.pump(const Duration(milliseconds: 16));
      expect(keyed('genie-funnel-paint'), findsOneWidget);

      // Render the live Genie funnel frame to RGBA pixels and verify true
      // funnel narrowing (wide near top, pinched narrow near bottom dock).
      final boundary =
          tester.renderObject(keyed('genie-funnel-boundary'))
              as RenderRepaintBoundary;
      final funnelData = await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 1.0);
        try {
          final rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          return (img.width, img.height, rgba!.buffer.asUint8List());
        } finally {
          img.dispose();
        }
      });
      final (w, h, rgba) = funnelData!;
      int opaqueSpanAtRow(int y) {
        var first = -1, last = -1;
        for (var x = 0; x < w; x++) {
          if (rgba[(y * w + x) * 4 + 3] > 30) {
            if (first < 0) first = x;
            last = x;
          }
        }
        return first < 0 ? 0 : last - first;
      }

      var topRow = -1, bottomRow = -1;
      for (var y = 0; y < h; y++) {
        if (opaqueSpanAtRow(y) > 40) {
          topRow = y;
          break;
        }
      }
      for (var y = h - 1; y >= 0; y--) {
        if (opaqueSpanAtRow(y) > 40) {
          bottomRow = y;
          break;
        }
      }
      expect(topRow, greaterThan(0));
      expect(bottomRow, greaterThan(topRow + 200));
      final upperWidth = opaqueSpanAtRow(topRow + 60);
      final lowerWidth = opaqueSpanAtRow(bottomRow - 28);
      expect(upperWidth, greaterThan(500));
      expect(lowerWidth, lessThan(upperWidth * .55));

      // Aladdin's lamp convergence (~310ms total): WHILE the Genie funnel tail
      // is still pouring into the center lamp mouth, MiniPlayer has ALREADY
      // begun emerging from that exact center spout (zero disconnection!).
      await tester.pump(const Duration(milliseconds: 90));
      expect(keyed('genie-funnel-paint'), findsOneWidget);
      final convergingMini = tester.getRect(keyed('mini-glass'));
      expect(convergingMini.width, lessThan(fullMiniBefore.width * .75));
      expect(convergingMini.center.dx, closeTo(fullMiniBefore.center.dx, 1.5));

      await tester.pumpAndSettle();
      expect(find.byType(PlayerSheet), findsNothing);
      final settledMini = tester.getRect(keyed('mini-glass'));
      expect(settledMini.width, closeTo(fullMiniBefore.width, 1));
      expect(settledMini.left, lessThan(convergingMini.left - 40));
      expect(settledMini.right, greaterThan(convergingMini.right + 40));
      expect(tester.takeException(), isNull);
    },
  );
}
