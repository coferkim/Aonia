import 'dart:math' as math;

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/artist_page.dart';
import 'package:aonia/ui/glass_popover.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  testWidgets(
    'queue, volume and more open and close progressively from the player',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await launch(tester, TestStudio(), size: const Size(1180, 780));
      await tapKey(tester, 'track-cloud:101');
      final panel = keyed('glass-popover-card');
      for (final id in ['mini-queue', 'mini-volume', 'mini-more']) {
        await tester.tap(keyed(id));
        await tester.pump();
        final initial = tester.getRect(panel).width;
        await tester.pump(const Duration(milliseconds: 45));
        final during = tester.getRect(panel).width;
        expect(during, greaterThan(initial), reason: id);
        await tester.pumpAndSettle();
        final settled = tester.getRect(panel).width;
        expect(settled, greaterThan(during), reason: id);
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 45));
        expect(tester.getRect(panel).width, lessThan(settled), reason: id);
        await tester.pumpAndSettle();
        expect(panel, findsNothing);
      }
      await tester.tap(keyed('mini-fullscreen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final entrance = keyed('fullscreen-entrance');
      double scale() => tester.widget<ScaleTransition>(entrance).scale.value;
      expect(scale(), inExclusiveRange(.965, 1));
      await tester.pumpAndSettle();
      expect(scale(), 1);
      await tapKey(tester, 'exit-fullscreen');
    },
  );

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
}
