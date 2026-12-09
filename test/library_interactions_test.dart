import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/ui/design.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show comment, login, ok, peer, viewer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

void main() {
  test('playlist order comes from trackIds, including batches returned out of order', () async {
    final reads = <List<String>>[];
    final api = SocialApi((endpoint, args) async {
      if (endpoint == NeteaseEndpoint.playlistDetail) {
        return ok({
          'playlist': {
            'id': 4,
            'name': '选集',
            'creator': viewer,
            'trackCount': 305,
            'trackIds': [
              for (var id = 305; id >= 1; id--) {'id': id},
            ],
            'tracks': [
              {'id': 1, 'name': '曲目 1'},
            ],
          },
        });
      }
      expect(endpoint, NeteaseEndpoint.songDetail);
      final batch = (args['ids'] as String).split(',');
      reads.add(batch);
      return ok({
        'songs': [
          for (final id in batch.reversed) {'id': id, 'name': '曲目 $id'},
        ],
      });
    });
    final contents = await api.openPlaylist(
      const SocialPlaylist('4', '', null, 0),
    );
    expect(reads.map((batch) => batch.length), [300, 4]);
    expect(contents.tracks.map((song) => song.remoteId), [
      for (var id = 305; id >= 1; id--) '$id',
    ]);
    expect(contents.list.ownerName, '海盐');
  });

  test(
    'batch removal checks every owner and protects special playlists',
    () async {
      final writes = <(NeteaseEndpoint, Json)>[];
      final api = SocialApi((endpoint, args) async {
        writes.add((endpoint, args));
        return ok({});
      });
      const own = SocialPlaylist('1', '自建', null, 2, owner: '10'),
          other = SocialPlaylist('2', '收藏', null, 1, owner: '21'),
          special = SocialPlaylist('3', '红心', null, 2, owner: '10', special: 5);
      for (final list in [other, special]) {
        await expectLater(
          api.deleteLists([own, list], '10'),
          throwsA(isA<FeatureFailure>()),
        );
      }
      await expectLater(
        api.removeSongs(other, '10', fixtureTracks),
        throwsA(isA<FeatureFailure>()),
      );
      expect(writes, isEmpty);
      await api.deleteLists([own, own], '10');
      await api.removeSongs(own, '10', fixtureTracks.take(2));
      expect(writes.first.$1, NeteaseEndpoint.playlistDelete);
      expect(writes.first.$2, {'id': '1'});
      expect(writes.last.$2, {'pid': '1', 'op': 'del', 'tracks': '101,102'});
    },
  );

  testWidgets(
    'playlist search, sorting and row hover cover both trailing buttons',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.likelist => ok({
            'ids': [102],
          }),
          NeteaseEndpoint.userDetail => ok({'profile': viewer}),
          NeteaseEndpoint.userPlaylist => ok({
            'playlist': [
              {'id': 8, 'name': '我的选集'},
              {'id': 9, 'name': '收藏列表'},
            ],
          }),
          NeteaseEndpoint.playlistDetail => ok({
            'playlist': {
              'id': 8,
              'name': '我的选集',
              'creator': viewer,
              'trackCount': 3,
              'tracks': fixtureRecords,
            },
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend, isolateHome: false);
      await tapKey(tester, 'nav-3');
      await tapKey(tester, 'profile-playlist-search-open');
      await tester.enterText(keyed('profile-playlist-search'), '选集');
      await tester.pumpAndSettle();
      expect(keyed('profile-list-9'), findsNothing);
      await tester.ensureVisible(keyed('profile-list-8'));
      await tapKey(tester, 'profile-list-8');
      expect(find.text('海盐  ·  3 首'), findsOneWidget);
      await tapKey(tester, 'playlist-sort');
      await tester.tap(find.text('时长'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(keyed('track-cloud:102')).dy,
        lessThan(tester.getTopLeft(keyed('track-cloud:101')).dy),
      );
      await tapKey(tester, 'playlist-search-open');
      await tester.enterText(keyed('playlist-search'), '岛屿');
      await tester.pumpAndSettle();
      expect(keyed('track-cloud:101'), findsNothing);
      expect(keyed('number-cloud:102'), findsOneWidget);
      expect(tester.widget<RoundTool>(keyed('heart-cloud:102')).selected, true);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(
        location: tester.getCenter(keyed('heart-cloud:102')),
      );
      await tester.pumpAndSettle();
      expect(keyed('number-play'), findsOneWidget);
      await mouse.moveTo(tester.getCenter(keyed('more-cloud:102')));
      await tester.pumpAndSettle();
      expect(keyed('number-play'), findsOneWidget);
      await mouse.removePointer();
      await tester.longPress(keyed('track-cloud:102'));
      await tester.pumpAndSettle();
      expect(find.text('下载歌曲'), findsOneWidget);
      expect(find.textContaining('音质'), findsNothing);
      expect(find.textContaining('音效'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'playlist-more');
      await tester.tap(find.text('批量编辑'));
      await tester.pumpAndSettle();
      expect(keyed('batch-remove'), findsOneWidget);
      expect(keyed('batch-download'), findsOneWidget);
      expect(backend.played, isEmpty);
    },
  );

  testWidgets(
    'failed note retains draft; event and nested replies target their thread',
    (tester) async {
      final writes = <(NeteaseEndpoint, Json)>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.shareResource ||
              endpoint == NeteaseEndpoint.comment) {
            writes.add((endpoint, args));
            return writes.length == 1
                ? ok({'code': 503, 'message': '发送失败'})
                : ok({});
          }
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.event => ok({
              'event': [
                {
                  'id': 50,
                  'user': peer,
                  'json': {'msg': '晚间笔记'},
                },
              ],
            }),
            NeteaseEndpoint.commentEvent => ok({
              'comments': [comment(9, '晚安')],
            }),
            _ => fixtureDiscovery(endpoint, args),
          };
        };
      await launch(tester, backend, isolateHome: false);
      await tapKey(tester, 'nav-2');
      await tapKey(tester, 'segment-朋友圈');
      await tapKey(tester, 'compose-feed-note');
      await tester.enterText(keyed('social-draft'), '  新笔记  ');
      await tester.pumpAndSettle();
      await tapKey(tester, 'social-send');
      expect(find.text('发送失败'), findsOneWidget);
      expect(
        tester.widget<GlassInput>(keyed('social-draft')).controller!.text,
        '  新笔记  ',
      );
      await tapKey(tester, 'social-send');
      expect(keyed('social-draft'), findsNothing);
      expect(writes.first.$2, {'type': 'noresource', 'msg': '新笔记'});
      await tester.tap(find.text('晚间笔记'));
      await tester.pumpAndSettle();
      for (final nested in [false, true]) {
        if (nested) await tapKey(tester, 'reply-9');
        if (!nested) {
          final draft = keyed('comment-draft');
          final editable = find.descendant(
            of: draft,
            matching: find.byType(EditableText),
          );
          final hint = find.descendant(
            of: draft,
            matching: find.text('写下你的回复'),
          );
          await tester.showKeyboard(editable);
          tester.view.viewInsets = const FakeViewPadding(bottom: 290);
          await tester.pumpAndSettle();
          expect(
            tester.getTopLeft(hint).dy,
            closeTo(tester.getTopLeft(editable).dy, 1),
          );
          expect(
            tester.getBottomLeft(keyed('comment-send')).dy,
            lessThan(844 - 290),
          );
          tester.view.resetViewInsets();
        }
        await tester.enterText(keyed('comment-draft'), '谢谢分享');
        await tester.pumpAndSettle();
        await tapKey(tester, 'comment-send');
        expect(writes.last.$2, {
          't': nested ? 2 : 1,
          'type': '6',
          'id': '50',
          'threadId': 'A_EV_2_50_21',
          if (nested) 'commentId': '9',
          'content': '谢谢分享',
        });
      }
    },
  );
}
