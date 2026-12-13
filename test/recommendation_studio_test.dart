import 'dart:async';

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/cloud_pages.dart';
import 'package:aonia/ui/design.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show login, ok, viewer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

void main() {
  testWidgets('Play all includes recommendations beyond the home preview', (
    tester,
  ) async {
    final backend = TestStudio()
      ..featureCall = (ep, args) async =>
          ep == NeteaseEndpoint.personalizedNewsong
          ? ok({
              'result': [
                for (var n = 1; n <= 9; n++)
                  {
                    'song': {'id': n, 'name': '新歌 $n'},
                  },
              ],
            })
          : fixtureDiscovery(ep, args);
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(child: RecommendationPage(studio: studio)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新歌 9'), findsNothing);
    await tapKey(tester, 'play-recommended-songs');
    expect(backend.played, ['cloud:1']);
    expect(studio.queue.map((song) => song.id), [
      for (var n = 1; n <= 9; n++) 'cloud:$n',
    ]);
    expect(studio.privateFm, isFalse);
  });

  testWidgets(
    'Opening FM and playing FM are independent and pending play is guarded',
    (tester) async {
      final pending = Completer<Json>();
      var requests = 0;
      final backend = TestStudio()
        ..featureCall = (ep, args) async {
          if (ep == NeteaseEndpoint.loginStatus) return login(viewer);
          if (ep == NeteaseEndpoint.personalFm) {
            requests++;
            return pending.future;
          }
          return fixtureDiscovery(ep, args);
        };
      await launch(tester, backend, isolateHome: false);
      final play = keyed('recommend-fm-play');
      await tester.tap(play);
      await tester.pump();
      expect(tester.widget<SpringTap>(play).onTap, isNull);
      await tester.tap(play);
      await tester.pump();
      expect(requests, 1);
      pending.complete(ok({'data': fixtureRecords}));
      await tester.pumpAndSettle();
      expect(backend.played, ['cloud:101']);
      expect(tester.widget<SpringTap>(play).label, '暂停私人 FM');
      await tapKey(tester, 'recommend-fm-play');
      expect(tester.widget<SpringTap>(play).label, '播放私人 FM');
      expect(requests, 1);
      expect(backend.output.calls, contains('pause'));
    },
  );

  testWidgets(
    'FM projects the whole card while both pointer edges stay fixed',
    (tester) async {
      await launch(tester, TestStudio(), size: const Size(1180, 764));
      final card = tester.getRect(keyed('recommend-fm-card'));
      final shell = keyed('mix-fixed-shell');
      final surface = keyed('mix-moving-card');
      final play = keyed('recommend-fm-play');
      final restingPlay = tester.getCenter(play);
      final first = keyed('mix-sleeve-0');
      final rest = tester.getTopLeft(first);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(card.center);
      await tester.pumpAndSettle();
      expect(tester.getCenter(surface).dy, lessThan(card.center.dy - 3));
      expect(tester.getCenter(play).dy, lessThan(restingPlay.dy - 3));
      for (final side in [1, -1, 1, -1]) {
        await mouse.moveTo(
          card.center + Offset(side * (card.width / 2 - 1), 0),
        );
        for (var i = 0; i < 23; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getTopLeft(shell), card.topLeft);
          expect(tester.getBottomRight(shell), card.bottomRight);
        }
        final left =
            (tester.getBottomLeft(surface) - tester.getTopLeft(surface)).dy;
        final right =
            (tester.getBottomRight(surface) - tester.getTopRight(surface)).dy;
        expect((right - left) * side, greaterThan(4));
        expect(
          (tester.getCenter(surface).dx - card.center.dx) * side,
          greaterThan(4),
        );
        expect(tester.getTopLeft(first).dx, lessThan(rest.dx - 20));
        final settled = tester.getTopLeft(surface);
        await tester.pump(const Duration(milliseconds: 160));
        expect(tester.getTopLeft(surface), settled);
        expect(tester.hasRunningAnimations, isFalse);
      }
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(tester.getRect(surface), card);
      expect(tester.getTopLeft(first), rest);
    },
  );

  testWidgets(
    'FM page side cards settle at the lower corners without hover feedback loops',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (ep, args) async => switch (ep) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.personalFm => ok({'data': fixtureRecords}),
          _ => fixtureDiscovery(ep, args),
        };
      await launch(
        tester,
        backend,
        size: const Size(1160, 820),
        isolateHome: false,
      );
      await tapKey(tester, 'nav-1');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final side in ['left', 'right']) {
        final slot = keyed('fm-card-$side');
        final box = tester.renderObject<RenderBox>(slot);
        await mouse.moveTo(
          box.localToGlobal(Offset(box.size.width / 2, box.size.height - .5)),
        );
        for (var i = 0; i < 50; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.hasRunningAnimations, isFalse);
        final alpha = tester.widget<Opacity>(
          find
              .descendant(
                of: keyed('fm-fan-$side'),
                matching: find.byType(Opacity),
              )
              .first,
        );
        expect(alpha.opacity, 1.0);
      }
      await mouse.removePointer();
    },
  );

  testWidgets('Reduced motion keeps the recommendation fan still on hover', (
    tester,
  ) async {
    await launch(
      tester,
      TestStudio(),
      size: const Size(1100, 760),
      reduced: true,
    );
    final first = keyed('mix-sleeve-0');
    final initial = tester.getRect(first);
    final surface = keyed('mix-moving-card');
    final atRest = tester.getRect(surface);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(atRest.centerRight - const Offset(1, 8));
    await tester.pumpAndSettle();
    expect(tester.getRect(first), initial);
    expect(tester.getRect(surface), atRest);
    await mouse.removePointer();
  });

  testWidgets(
    'Daily actions wrap below the heading on compact large-text screens',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (ep, args) async => switch (ep) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.recommendSongs => ok({
            'data': {
              'dailySongs': [
                for (var n = 1; n <= 12; n++) {'id': n, 'name': '歌曲 $n'},
              ],
            },
          }),
          _ => fixtureDiscovery(ep, args),
        };
      await launch(
        tester,
        backend,
        isolateHome: false,
        scale: 1.7,
        size: const Size(320, 690),
      );
      final heading = tester.getRect(find.text('每日推荐'));
      final button = tester.getRect(keyed('play-recommended-songs'));
      expect(button.top, greaterThanOrEqualTo(heading.bottom));
      expect(find.text('查看全部').hitTestable(), findsOneWidget);
      expect(keyed('refresh-daily-songs').hitTestable(), findsOneWidget);
    },
  );
}
