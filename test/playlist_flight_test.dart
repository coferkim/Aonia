import 'dart:async';

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/playlist_flight.dart';
import 'package:aonia/ui/social_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show ok, login, viewer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  Future<void> setup(
    WidgetTester tester, {
    bool reduced = false,
    String? cover,
    Future<void>? delayDetail,
    int trackCount = 3,
  }) async {
    Future<Json> detail(Json args) async {
      if (delayDetail != null) await delayDetail;
      return ok({
        'playlist': {
          'id': args['id'],
          'name': '歌单 ${args['id']}',
          'creator': viewer,
          'trackCount': trackCount,
          'tracks': [
            ...fixtureRecords,
            for (var i = 3; i < trackCount; i++)
              {'id': 101 + i, 'name': '第 ${i + 1} 首', 'dt': 86000},
          ],
        },
      });
    }

    final backend = TestStudio()
      ..featureCall = (endpoint, args) async => switch (endpoint) {
        NeteaseEndpoint.loginStatus => login(viewer),
        NeteaseEndpoint.userPlaylist => ok({
          'playlist': [
            for (var id = 1; id <= 12; id++)
              {'id': id, 'name': '歌单 $id', 'userId': 10},
          ],
        }),
        NeteaseEndpoint.playlistDetail => detail(args),
        NeteaseEndpoint.recommendResource => ok({
          'recommend': [
            {'id': 23, 'name': '歌单 23', 'trackCount': 3, 'picUrl': cover},
          ],
        }),
        _ => fixtureDiscovery(endpoint, args),
      };
    await launch(
      tester,
      backend,
      size: const Size(1160, 860),
      isolateHome: false,
      reduced: reduced,
    );
  }

  double revealed(WidgetTester tester, int i) {
    final row = keyed('playlist-unfold-$i');
    final size = tester.getSize(row);
    final clip = tester.widget<ClipRect>(row).clipper!.getClip(size);
    expect(clip.top, 0);
    return clip.height / size.height;
  }

  for (final shelf in [true, false]) {
    testWidgets(
      'opening a ${shelf ? 'recommended' : 'sidebar'} playlist unfolds tracks after the page arrives',
      (tester) async {
        await setup(tester, trackCount: 30);
        final tile = keyed(shelf ? 'recommended-list-23' : 'sidebar-list-1');
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pump();
        await tester.pump();
        await tester.pump(Duration(milliseconds: shelf ? 320 : 180));
        expect(revealed(tester, 0), 0);
        expect(revealed(tester, 4), 0);
        await tester.pump(const Duration(milliseconds: 135));
        expect(revealed(tester, 0), inExclusiveRange(.4, .95));
        expect(revealed(tester, 1), inExclusiveRange(0, revealed(tester, 0)));
        expect(revealed(tester, 3), 0);
        final row = keyed('playlist-unfold-1');
        final caption = find.descendant(of: row, matching: find.text('岛屿'));
        double captionY() =>
            tester.getCenter(caption).dy - tester.getTopLeft(row).dy;
        final y = captionY();
        expect(keyed('track-104').hitTestable(), findsNothing);
        await tester.pump(const Duration(milliseconds: 320));
        expect(captionY(), greaterThan(y + 14));
        expect(revealed(tester, 0), 1);
        expect(revealed(tester, 3), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(revealed(tester, 4), 1);
        if (!shelf) {
          await tester.tap(keyed('sidebar-list-2'));
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(revealed(tester, 0), inExclusiveRange(0, 1));
          expect(revealed(tester, 3), 0);
          await tester.pumpAndSettle();
        }
      },
    );
  }

  testWidgets(
    'a slow detail response starts unfolding immediately and a scroll completes it',
    (tester) async {
      final pending = Completer<void>();
      await setup(tester, trackCount: 60, delayDetail: pending.future);
      await tester.tap(keyed('sidebar-list-1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(keyed('playlist-unfold-0'), findsNothing);
      pending.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 115));
      expect(revealed(tester, 0), inExclusiveRange(0, 1));
      expect(revealed(tester, 3), 0);
      final first = keyed('playlist-unfold-0');
      final scroll = Scrollable.of(tester.element(first)).position;
      final extent = scroll.maxScrollExtent;
      scroll.jumpTo(12);
      await tester.pump();
      expect(revealed(tester, 3), 1);
      expect(scroll.maxScrollExtent, extent);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'playlist cover crosses the rail and returns to the correct row',
    (tester) async {
      await setup(tester);
      final row = keyed('sidebar-list-2');
      final from = tester.getRect(
        find.descendant(of: row, matching: find.byType(PlaylistAnchor)),
      );
      final flight = keyed('playlist-flight');
      await tester.tap(row);
      await tester.pump();
      expect(tester.getRect(flight), from);
      await tester.pump(const Duration(milliseconds: 95));
      final mid = tester.getRect(flight);
      final header = keyed('playlist-header-art');
      expect(
        mid.width,
        inExclusiveRange(from.width, tester.getSize(header).width),
      );
      expect(
        mid.center.dy,
        inExclusiveRange(tester.getCenter(header).dy, from.center.dy),
      );
      await tester.pumpAndSettle();
      expect(flight, findsNothing);
      final end = tester.getRect(header);
      await tester.tap(keyed('workspace-playlist-back'));
      await tester.pump();
      expect(tester.getRect(flight), end);
      await tester.pump(const Duration(milliseconds: 95));
      expect(
        tester.getSize(flight).width,
        inExclusiveRange(from.width, end.width),
      );
      await tester.pumpAndSettle();
      expect(flight, findsNothing);
      expect(row.hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'playlist animation retargets, reverses immediately, and never intercepts input',
    (tester) async {
      await setup(tester);
      final flight = keyed('playlist-flight');
      for (final id in [1, 3, 2]) {
        await tester.tap(keyed('sidebar-list-$id'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 62));
        expect(flight, findsOneWidget);
      }
      final before = tester.getRect(flight);
      await tester.tap(keyed('workspace-playlist-back'));
      await tester.pump();
      expect(tester.getRect(flight), before);
      await tester.pumpAndSettle();
      expect(flight, findsNothing);
      expect(keyed('playlist-header-art'), findsNothing);
    },
  );

  testWidgets('shelf art makes the round trip on a separate route', (
    tester,
  ) async {
    await setup(tester);
    await tester.ensureVisible(keyed('recommended-list-23'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('recommended-list-23'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 74));
    expect(keyed('playlist-route-flight'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(keyed('playlist-header-art'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    expect(keyed('playlist-route-flight'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(keyed('recommended-list-23'), findsOneWidget);
  });

  testWidgets(
    'cold detail artwork never replaces loaded shelf pixels with a default icon',
    (tester) async {
      const url = 'https://p3.music.126.net/studio/picture.jpg';
      final tile = keyed('recommended-list-23');
      await setup(tester);
      final px = tester
          .widget<SocialImage>(
            find.descendant(of: tile, matching: find.byType(SocialImage)),
          )
          .size
          .ceil();
      await tester.pumpWidget(const SizedBox.shrink());
      // Only the original thumbnail is cached. Both the detail request and its
      // alternate CDN hosts will be unavailable for the entire round trip.
      final key = await ResizeImage(
        NetworkImage(cloudThumbnail(url, px)!, headers: cloudImageHeaders),
        width: px,
      ).obtainKey(ImageConfiguration.empty);
      final original = (await tester.runAsync(
        () => createTestImage(width: 49, height: 49),
      ))!;
      addTearDown(original.dispose);
      imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: original.clone())),
        ),
      );
      addTearDown(() => imageCache.evict(key));
      await tester.pump();
      await setup(tester, cover: url);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      void checkPixels(Finder parent) {
        final images = tester.widgetList<RawImage>(
          find.descendant(of: parent, matching: find.byType(RawImage)),
        );
        expect(
          images.any((raw) => raw.image?.isCloneOf(original) == true),
          isTrue,
        );
        expect(
          find.descendant(
            of: parent,
            matching: find.byIcon(CupertinoIcons.music_albums),
          ),
          findsNothing,
        );
      }

      checkPixels(tile);
      final flight = keyed('playlist-route-flight');
      Future<void> frames() async {
        await tester.pump();
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          checkPixels(flight);
        }
        await tester.pumpAndSettle();
      }

      await tester.tap(tile);
      await frames();
      checkPixels(keyed('playlist-header-art'));
      await tester.binding.handlePopRoute();
      await frames();
      checkPixels(tile);
    },
  );

  testWidgets('reduced motion leaves no hidden covers or outstanding flight', (
    tester,
  ) async {
    await setup(tester, reduced: true);
    await tapKey(tester, 'sidebar-list-1');
    expect(keyed('playlist-header-art'), findsOneWidget);
    expect(keyed('playlist-flight'), findsNothing);
    expect(keyed('playlist-unfold-0'), findsNothing);
    await tapKey(tester, 'workspace-playlist-back');
    expect(keyed('playlist-flight'), findsNothing);
  });
}
