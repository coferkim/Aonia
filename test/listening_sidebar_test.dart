import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/ui/room_destination.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show ok, login, viewer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  testWidgets(
    'mobile FM card tilts on hover and follows the next track on completion',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.personalFm => ok({'data': fixtureRecords}),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend, isolateHome: false);
      await tapKey(tester, 'recommend-fm');
      final card = keyed('fm-card');
      expect(tester.getSize(card).width, lessThanOrEqualTo(302));
      final transform = find
          .descendant(of: card, matching: find.byType(Transform))
          .first;
      double tilt() =>
          tester.widget<Transform>(transform).transform.entry(2, 0);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getTopRight(card) + const Offset(-22, 30));
      await tester.pumpAndSettle();
      expect(tilt().abs(), greaterThan(.02));
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(tilt().abs(), lessThan(.001));
      await tapKey(tester, 'fm-play');
      expect(
        find.descendant(of: card, matching: find.text('浮光')),
        findsOneWidget,
      );
      backend.output.phases.add(PlaybackPhase.completed);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('岛屿')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a single playlist highlight follows, retargets and scrolls with its row',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.userPlaylist => ok({
            'playlist': [
              for (var id = 1; id <= 17; id++)
                {'id': id, 'name': '歌单 $id', 'userId': 10},
            ],
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(
        tester,
        backend,
        size: const Size(1160, 810),
        isolateHome: false,
      );
      await tapKey(tester, 'sidebar-list-1');
      final highlight = keyed('playlist-indicator');
      final element = tester.element(highlight);
      double center(Finder finder) => tester.getCenter(finder).dy;
      final start = center(highlight),
          second = center(keyed('sidebar-list-2')),
          third = center(keyed('sidebar-list-3'));
      await tester.tap(keyed('sidebar-list-3'));
      await tester.pump();
      expect(center(highlight), closeTo(start, .2));
      await tester.pump(const Duration(milliseconds: 48));
      final transit = center(highlight);
      expect(transit, inExclusiveRange(start, third));
      await tester.tap(keyed('sidebar-list-2'));
      await tester.pump();
      expect(center(highlight), closeTo(transit, .2));
      await tester.pumpAndSettle();
      expect(center(highlight), closeTo(second, .2));
      expect(tester.element(highlight), same(element));
      await tester.drag(keyed('sidebar-list-4'), const Offset(0, -35));
      await tester.pumpAndSettle();
      expect(center(highlight), closeTo(center(keyed('sidebar-list-2')), .2));
      expect(center(highlight), lessThan(second));
      expect(highlight, findsOneWidget);
    },
  );

  testWidgets(
    'desktop destinations read their own service; account, search and inbox stay reachable',
    (tester) async {
      final calls = <NeteaseEndpoint>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.personalFm => ok({'data': fixtureRecords}),
            NeteaseEndpoint.toplistDetail => ok({
              'list': [
                {'id': 46, 'name': '音乐榜', 'trackCount': 3},
              ],
            }),
            NeteaseEndpoint.playlistDetail => ok({
              'playlist': {
                'id': 46,
                'name': '音乐榜',
                'tracks': fixtureRecords,
                'trackCount': 3,
              },
            }),
            NeteaseEndpoint.recordRecentSong => ok({
              'data': {
                'list': [
                  {'data': fixtureRecords[1]},
                ],
              },
            }),
            NeteaseEndpoint.djRecommend => ok({
              'djRadios': [
                {'id': 9, 'name': '声音电台'},
              ],
            }),
            NeteaseEndpoint.djProgram => ok({
              'programs': [
                {'id': 14, 'mainTrackId': 66, 'name': '节目音频'},
              ],
            }),
            NeteaseEndpoint.userCloud => ok({
              'data': [
                {'songId': 17, 'songName': '云盘音频', 'artist': '上传者'},
              ],
            }),
            NeteaseEndpoint.userDetail => ok({'profile': viewer}),
            _ => fixtureDiscovery(endpoint, args),
          };
        };
      await launch(
        tester,
        backend,
        size: const Size(1160, 820),
        isolateHome: false,
      );
      for (final (index, item) in RoomDestination.desktop.indexed) {
        expect(
          tester.widget<Semantics>(keyed('nav-$index')).properties.label,
          item.label,
        );
      }
      expect(
        tester.getRect(keyed('sidebar-account')).bottom,
        lessThan(tester.getRect(keyed('nav-0')).top),
      );
      await tapKey(tester, 'nav-1');
      await tapKey(tester, 'fm-play');
      await tapKey(tester, 'fm-refresh');
      expect(
        calls
            .where((endpoint) => endpoint == NeteaseEndpoint.personalFm)
            .length,
        2,
      );
      await tapKey(tester, 'nav-2');
      await tapKey(tester, 'online-playlist-46');
      expect(keyed('track-cloud:103'), findsOneWidget);
      await tapKey(tester, 'nav-3');
      await tapKey(tester, 'track-cloud:102');
      await tapKey(tester, 'nav-4');
      await tapKey(tester, 'track-cloud:17');
      expect(backend.played, ['cloud:101', 'cloud:102', 'cloud:17']);
      await tapKey(tester, 'search');
      expect(keyed('search-input'), findsOneWidget);
      expect(keyed('segment-用户'), findsNothing);
      await tapKey(tester, 'desktop-inbox');
      expect(keyed('segment-朋友圈'), findsOneWidget);
      await tapKey(tester, 'sidebar-account');
      expect(keyed('find-friends'), findsNothing);
      expect(keyed('app-settings'), findsOneWidget);
      expect(keyed('open-player'), findsOneWidget);
    },
  );

  test(
    'cloud and podcast paging follow service counts and use audio IDs',
    () async {
      final api = SocialApi(
        (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.userCloud => ok({
            'data': [
              {
                'songId': '29',
                'simpleSong': {'id': 18},
                'fileName': '音频.flac',
                'artist': '歌手',
              },
            ],
            'count': 2,
          }),
          NeteaseEndpoint.djProgram => ok({
            'programs': [
              {
                'id': 11,
                'mainSong': {'id': 42, 'name': '原曲名'},
                'name': '节目',
              },
            ],
            'more': true,
          }),
          _ => ok({}),
        },
      );
      final cloud = await api.cloudTracks(0);
      expect(cloud.items.single.id, 'cloud:29');
      expect(cloud.items.single.artist, '歌手');
      expect(cloud.next, 1);
      final episodes = await api.episodes(
        const PodcastStation('7', '播客', '主播', null),
        20,
      );
      expect(episodes.next, 21);
      expect(episodes.items.single.id, 'cloud:42');
      expect(episodes.items.single.title, '节目');
    },
  );

  testWidgets(
    'personal FM displays 3 fanned cards that spread on enter, tilt inward at bottom, and 3D-tilt on hover',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.personalFm => ok({'data': fixtureRecords}),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(
        tester,
        backend,
        size: const Size(1160, 820),
        isolateHome: false,
      );

      await tester.tap(keyed('nav-1'));
      for (
        var i = 0;
        i < 10 && keyed('fm-card-left').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      // Capture initial horizontal offset right as the 3 cards mount.
      final leftCard = keyed('fm-card-left');
      final centerCard = keyed('fm-card');
      final rightCard = keyed('fm-card-right');
      expect(leftCard, findsOneWidget);
      expect(centerCard, findsOneWidget);
      expect(rightCard, findsOneWidget);

      final initialLeftX = tester.getCenter(leftCard).dx;
      final initialRightX = tester.getCenter(rightCard).dx;

      // Finish the page-enter spread animation.
      await tester.pumpAndSettle();

      final settledLeftX = tester.getCenter(leftCard).dx;
      final settledCenterX = tester.getCenter(centerCard).dx;
      final settledRightX = tester.getCenter(rightCard).dx;

      // Left and right cards spread outward when switching to the FM page.
      expect(settledLeftX, lessThan(initialLeftX - 20));
      expect(settledRightX, greaterThan(initialRightX + 20));
      expect(settledLeftX, lessThan(settledCenterX));
      expect(settledRightX, greaterThan(settledCenterX));

      // Verify inward bottom tilt: left card rotates counter-clockwise (bottom
      // shifts right toward center), right card rotates clockwise (bottom
      // shifts left toward center).
      final leftBottomX = tester.getBottomLeft(leftCard).dx +
          (tester.getBottomRight(leftCard).dx - tester.getBottomLeft(leftCard).dx) / 2;
      final leftTopX = tester.getTopLeft(leftCard).dx +
          (tester.getTopRight(leftCard).dx - tester.getTopLeft(leftCard).dx) / 2;
      expect(leftBottomX, greaterThan(leftTopX + 10));

      final rightBottomX = tester.getBottomLeft(rightCard).dx +
          (tester.getBottomRight(rightCard).dx - tester.getBottomLeft(rightCard).dx) / 2;
      final rightTopX = tester.getTopLeft(rightCard).dx +
          (tester.getTopRight(rightCard).dx - tester.getTopLeft(rightCard).dx) / 2;
      expect(rightBottomX, lessThan(rightTopX - 10));

      // Hovering each of the 3 cards produces mouse-following 3D perspective tilt.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final (finder, probe) in [
        (leftCard, tester.getTopLeft(leftCard) + const Offset(28, 36)),
        (centerCard, tester.getTopRight(centerCard) + const Offset(-22, 30)),
        (rightCard, tester.getTopRight(rightCard) + const Offset(-28, 36)),
      ]) {
        final tiltTransform = find
            .descendant(of: finder, matching: find.byType(Transform))
            .first;
        double tiltY() =>
            tester.widget<Transform>(tiltTransform).transform.entry(2, 0);
        await mouse.moveTo(probe);
        await tester.pumpAndSettle();
        expect(tiltY().abs(), greaterThan(.015));
      }
      await mouse.removePointer();
      await tester.pumpAndSettle();

      // Clicking the right side card starts playing it and moves it to center.
      await tester.tapAt(tester.getTopRight(rightCard) + const Offset(-28, 36));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: centerCard, matching: find.text('岛屿')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sidebar playlist menu wheel scrolling glides smoothly with momentum accumulation, reversal and elastic edge bounce',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.userPlaylist => ok({
            'playlist': [
              for (var id = 1; id <= 24; id++)
                {'id': id, 'name': '歌单 $id', 'userId': 10},
            ],
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(
        tester,
        backend,
        size: const Size(1160, 810),
        isolateHome: false,
      );

      await tapKey(tester, 'sidebar-list-6');
      final listFinder = find.descendant(
        of: keyed('workspace-library'),
        matching: find.byType(ListView),
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: listFinder, matching: find.byType(Scrollable)),
      );
      double offset() => scrollable.position.pixels;

      final wheelPoint = tester.getCenter(listFinder);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(wheelPoint));
      await tester.pump();

      // Single mouse wheel notch must animate smoothly rather than teleporting.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pump();
      expect(offset(), lessThan(5));
      await tester.pump(const Duration(milliseconds: 32));
      final early = offset();
      expect(early, inExclusiveRange(1, 80));
      await tester.pump(const Duration(milliseconds: 64));
      final mid = offset();
      expect(mid, inExclusiveRange(early, 99.5));

      // Rapid second notch accumulates immediately on the next frame with zero
      // 1-frame ticker stall and without snapping backward.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pump(const Duration(milliseconds: 48));
      final stacked = offset();
      expect(stacked, greaterThan(mid));
      expect(stacked, lessThan(199));

      // Selection indicator stays frame-locked to the selected row mid-glide.
      expect(
        tester.getCenter(keyed('playlist-indicator')).dy,
        closeTo(tester.getCenter(keyed('sidebar-list-6')).dy, .5),
      );

      await tester.pumpAndSettle();
      expect(offset(), closeTo(200, .6));

      // Reversing wheel direction pivots smoothly back toward top.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      expect(offset(), inExclusiveRange(101, 199));
      await tester.pumpAndSettle();
      expect(offset(), closeTo(100, .6));

      // Scrolling firmly into the top boundary with consecutive momentum carries
      // into a gentle elastic cushion and rebounds cleanly back to 0.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -180)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -180)));
      var minOffset = offset();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 24));
        if (offset() < minOffset) minOffset = offset();
      }
      expect(minOffset, lessThan(-0.5));
      await tester.pumpAndSettle();
      expect(offset(), closeTo(0, .5));
      expect(tester.takeException(), isNull);
    },
  );
}
