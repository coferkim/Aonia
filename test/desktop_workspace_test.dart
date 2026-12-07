import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/window_chrome.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show ok, viewer, login;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  test('art retries preserve image identity and only use official replicated hosts', () {
    final urls = cloudImageCandidates(
      'http://p1.music.126.net/same/12.jpg?param=180y180',
    ).map(Uri.parse).toList();
    expect(urls.map((url) => url.host), [
      'p3.music.126.net',
      'p1.music.126.net',
      'p4.music.126.net',
    ]);
    expect(
      urls.every(
        (url) =>
            url.path == '/same/12.jpg' &&
            url.query == 'param=180y180' &&
            url.scheme == 'https',
      ),
      true,
    );
    expect(
      cloudImageCandidates('https://p1.music.126.net.example.com/test.jpg'),
      isEmpty,
    );
  });

  test('library paginates, deduplicates, distinguishes ownership and protects built-in playlists', () async {
    final calls = <NeteaseEndpoint>[];
    Map row(int id, {int owner = 10, int special = 0}) => {
      'id': id,
      'userId': owner,
      'specialType': special,
      'name': 'set $id',
    };
    final api = SocialApi((endpoint, args) async {
      calls.add(endpoint);
      return switch (endpoint) {
        NeteaseEndpoint.loginStatus => login(viewer),
        NeteaseEndpoint.userPlaylist =>
          args['offset'] == 0
              ? ok({
                  'playlist': [row(1, special: 5), row(2)],
                  'more': true,
                })
              : ok({
                  'playlist': [row(2), row(3, owner: 21)],
                  'more': false,
                }),
        _ => ok({}),
      };
    });
    final library = await api.accountPlaylists();
    expect(library.lists.map((list) => list.id), ['1', '2', '3']);
    expect(library.lists.first.deletableBy('10'), false);
    expect(library.lists[1].deletableBy('10'), true);
    await expectLater(
      api.deleteList(library.lists.first, '10'),
      throwsA(isA<FeatureFailure>()),
    );
    await expectLater(
      api.addSong(library.lists.last, '10', fixtureTracks.first),
      throwsA(isA<FeatureFailure>()),
    );
    expect(calls, [
      NeteaseEndpoint.loginStatus,
      NeteaseEndpoint.userPlaylist,
      NeteaseEndpoint.userPlaylist,
    ]);
    await api.createList('晚间');
    await api.addSong(library.lists[1], '10', fixtureTracks.first);
    await api.deleteList(library.lists[1], '10');
    expect(calls.skip(3), [
      NeteaseEndpoint.playlistCreate,
      NeteaseEndpoint.playlistTracks,
      NeteaseEndpoint.playlistDelete,
    ]);
  });

  testWidgets(
    'same dock morphs from bottom to left, upright tabs follow vertical drags, and can return',
    (tester) async {
      await launch(tester, TestStudio(), size: const Size(720, 740));
      final rail = keyed('glass-rail'), body = keyed('workspace-content');
      final identity = tester.element(keyed('nav-0'));
      expect(
        tester.getSize(rail).width,
        greaterThan(tester.getSize(rail).height),
      );
      tester.view.physicalSize = const Size(1110, 740);
      await tester.pump();
      final start = tester.getTopLeft(rail);
      await tester.pump(const Duration(milliseconds: 85));
      final middle = tester.getTopLeft(rail);
      expect(middle.dx, lessThan(start.dx));
      expect(middle.dy, lessThan(start.dy));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(rail).dx, lessThan(middle.dx));
      expect(tester.element(keyed('nav-0')), same(identity));
      expect(
        tester.getCenter(keyed('nav-0')).dx,
        closeTo(tester.getCenter(keyed('nav-3')).dx, .1),
      );
      expect(
        tester.getCenter(keyed('nav-0')).dy,
        lessThan(tester.getCenter(keyed('nav-3')).dy),
      );
      expect(tester.getRect(body).width, 1110);
      final gesture = await tester.startGesture(
        tester.getCenter(keyed('nav-0')),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveTo(tester.getCenter(keyed('nav-1')));
      await tester.pump(const Duration(milliseconds: 80));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('登录后查看私人 FM'), findsOneWidget);
      expect(find.text('个人心动'), findsWidgets);
      expect(keyed('nav-4'), findsOneWidget);
      expect(keyed('nav-5'), findsOneWidget);
      expect(keyed('nav-6'), findsNothing);
      await tapKey(tester, 'search');
      expect(keyed('search-input'), findsOneWidget);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(keyed('nav-0')).dy,
        closeTo(tester.getCenter(keyed('nav-3')).dy, .1),
      );
      expect(tester.element(keyed('nav-0')), same(identity));
      expect(keyed('nav-4'), findsNothing);
    },
  );

  testWidgets(
    'desktop mini transport, popovers and full player stay attached to the same session',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final windowCalls = <bool>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (call) async {
          if (call.method == 'fullscreen') {
            windowCalls.add(call.arguments as bool);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        ),
      );
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1180, 780));
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'mini-queue');
      expect(find.textContaining('播放队列 · 3'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'mini-volume');
      await tester.tap(keyed('mini-volume-track'));
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, startsWith('volume:0.5'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'mini-more');
      expect(find.text('下载歌曲'), findsOneWidget);
      expect(find.text('缓存歌曲'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'mini-fullscreen');
      expect(find.byType(TiltCover), findsOneWidget);
      expect(
        tester.getCenter(find.byType(TiltCover)).dx,
        lessThan(tester.getCenter(keyed('lyrics-lines')).dx),
      );
      expect(
        tester.getCenter(keyed('mini-progress')).dy,
        greaterThan(tester.getCenter(find.byType(TiltCover)).dy),
      );
      expect(keyed('mini-glass'), findsOneWidget);
      await tapKey(tester, 'lyric-1');
      expect(backend.output.calls.last, 'seek:20000');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(keyed('open-player'), findsOneWidget);
      expect(windowCalls, [true, false]);
      await tapKey(tester, 'open-player');
      expect(
        (tester.getCenter(find.byType(PlayerSheet)) - const Offset(590, 390))
            .distance,
        lessThan(.01),
      );
      expect(keyed('detach-player'), findsOneWidget);
    },
  );

  testWidgets(
    'timeline lens springs from hover to pressed, stretches on drag and recedes on exit',
    (tester) async {
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1180, 780));
      await tapKey(tester, 'track-cloud:101');
      final rail = keyed('mini-progress');
      GlassTrackPaint painter() => tester
          .widgetList<CustomPaint>(
            find.descendant(of: rail, matching: find.byType(CustomPaint)),
          )
          .map((paint) => paint.painter)
          .whereType<GlassTrackPaint>()
          .single;
      expect(painter().presence, 0);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final point = tester.getCenter(rail);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(point);
      await tester.pump();
      expect(painter().presence, 0);
      await tester.pump(const Duration(milliseconds: 40));
      expect(painter().presence, inExclusiveRange(0, .85));
      await tester.pumpAndSettle();
      expect(painter().presence, closeTo(.62, .02));
      await mouse.down(point);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(painter().presence, closeTo(1, .02));
      await mouse.moveBy(const Offset(22, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(painter().presence, greaterThan(.85));
      await mouse.moveBy(const Offset(42, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(painter().strain, greaterThan(0));
      await mouse.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(painter().presence, inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, startsWith('seek:'));
      expect(painter().presence, closeTo(.62, .02));
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(painter().presence, 0);
      expect(painter().strain, 0);
      await mouse.removePointer();
    },
  );

  testWidgets(
    'secondary-click adds to an owned playlist; opening sidebar tracks preserves the dock',
    (tester) async {
      final writes = <Json>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.playlistTracks) writes.add(args);
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.userPlaylist => ok({
              'playlist': [
                {'id': 86, 'name': '我的选集', 'userId': 10},
                {'id': 87, 'name': '收藏的选集', 'userId': 21},
              ],
            }),
            NeteaseEndpoint.playlistTrackAll => ok({'songs': fixtureRecords}),
            _ => fixtureDiscovery(endpoint, args),
          };
        };
      await launch(
        tester,
        backend,
        size: const Size(1180, 780),
        isolateHome: false,
      );
      await tapKey(tester, 'sidebar-list-86');
      final track = keyed('track-cloud:101');
      await tester.tap(track, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加到歌单').hitTestable().last);
      await tester.pumpAndSettle();
      expect(find.text('收藏的选集').hitTestable(), findsNothing);
      await tester.tap(find.text('我的选集').hitTestable().last);
      await tester.pumpAndSettle();
      expect(writes, [
        {'pid': '86', 'op': 'add', 'tracks': '101'},
      ]);
      await tapKey(tester, 'track-cloud:101');
      expect(keyed('open-player'), findsOneWidget);
      expect(keyed('workspace-nav'), findsOneWidget);
      await tapKey(tester, 'nav-0');
      expect(find.text('推荐新歌'), findsOneWidget);
    },
  );
}
