import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show ok, login, viewer, peer, comment;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  test(
    'lyric timestamps, multiple tags, offsets, before first and plain lyrics',
    () {
      final lines = parseLyrics(
        '[offset:100]\n[ar:test]\n[00:02.01][00:00.5]副歌\n[00:01.999]间奏',
      );
      expect(lines.map((line) => line.time!.inMilliseconds), [400, 1899, 1910]);
      expect(activeLyric(lines, Duration.zero), -1);
      expect(activeLyric(lines, const Duration(milliseconds: 1909)), 1);
      expect(activeLyric(parseLyrics('没有时间轴'), const Duration(days: 8)), -1);
    },
  );

  test(
    'social artwork uses the right image type and handles ID-only payloads',
    () {
      final person = SocialUser.parse({
        ...viewer,
        'backgroundImgIdStr': '109951166515550955',
        'avatarImgIdStr': '12',
      });
      expect(person!.cover, endsWith('/109951166515550955.jpg'));
      expect(
        SocialPlaylist.parse({'id': 1, 'coverImgId_str': '109951172957847907'})!
            .cover,
        endsWith('/109951172957847907.jpg'),
      );
    },
  );

  testWidgets(
    'settings apply across routes; following and followers open different feeds',
    (tester) async {
      final calls = <NeteaseEndpoint>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.userDetail => ok({
              'profile': args['uid'] == '10'
                  ? {...viewer, 'follows': 1, 'followeds': 1}
                  : peer,
            }),
            NeteaseEndpoint.userFollows => ok({
              'follow': [peer],
            }),
            NeteaseEndpoint.userFolloweds => ok({
              'followeds': [peer],
            }),
            _ => ok({}),
          };
        };
      await launch(tester, backend);
      await tapKey(tester, 'nav-3');
      await tapKey(tester, 'app-settings');
      // Both the app and the lyric theatre have a dark option.
      final appMode = find.ancestor(
        of: keyed('segment-系统'),
        matching: find.byType(ModeSelector),
      );
      await tester.tap(
        find.descendant(of: appMode, matching: keyed('segment-深色')),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'tint-ocean');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final colors = palette(tester.element(keyed('app-settings')));
      expect(colors.dark, isTrue);
      expect(colors.accent, StudioTint.ocean.dark);
      for (final label in ['关注', '粉丝']) {
        await tapKey(tester, 'connections-$label');
        expect(find.text('潮声'), findsOneWidget);
        await tester.tap(find.text('潮声'));
        await tester.pumpAndSettle();
        expect(keyed('profile-21'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(
        calls,
        containsAll([
          NeteaseEndpoint.userFollows,
          NeteaseEndpoint.userFolloweds,
        ]),
      );
    },
  );

  testWidgets(
    'open an event, read quoted replies and navigate from its shared song to playback',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.commentEvent) {
            expect(args['threadId'], 'A_EV_2_50_21');
            return ok({
              'comments': [
                {
                  ...comment(8, '新的回复'),
                  'beReplied': [
                    {'user': viewer, 'content': '原回复'},
                  ],
                },
              ],
            });
          }
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.event => ok({
              'event': [
                {
                  'id': 50,
                  'user': peer,
                  'info': {
                    'likedCount': 27,
                    'commentCount': 1,
                    'commentThread': {'id': 'A_EV_2_50_21'},
                  },
                  'json': {'msg': '今天在听', 'song': fixtureRecords.first},
                },
              ],
            }),
            _ => ok({}),
          };
        };
      await launch(tester, backend);
      await tapKey(tester, 'nav-2');
      await tapKey(tester, 'segment-朋友圈');
      expect(find.text('27'), findsOneWidget);
      await tester.tap(find.text('今天在听'));
      await tester.pumpAndSettle();
      expect(find.text('动态详情'), findsOneWidget);
      expect(find.text('海盐：原回复'), findsOneWidget);
      await tapKey(tester, 'post-song-50');
      await tester.pumpAndSettle();
      expect(backend.played, ['cloud:101']);
      expect(keyed('detail-miniplayer'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'open-player');
      expect(keyed('sheet-volume-track'), findsNothing);
      await tapKey(tester, 'sheet-volume');
      final volume = keyed('sheet-volume-track');
      expect(find.text('音量'), findsNothing);
      expect(
        tester.getSize(volume).height,
        greaterThan(tester.getSize(volume).width * 2),
      );
      await tester.tap(volume);
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, startsWith('volume:0.5'));
      await tester.dragFrom(
        tester.getBottomLeft(volume) + const Offset(12, -4),
        Offset(0, -tester.getSize(volume).height),
      );
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, 'volume:1.0');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(keyed('sheet-volume-track'), findsNothing);
      await tapKey(tester, 'sheet-cover');
      expect(
        tester.widget<Semantics>(keyed('lyric-0')).properties.selected,
        true,
      );
      backend.output.positions.add(const Duration(seconds: 27));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Semantics>(keyed('lyric-1')).properties.selected,
        true,
      );
      await tester.longPress(keyed('lyric-0'));
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, 'seek:0');
      expect(keyed('lyrics-pane'), findsOneWidget);
      await tapKey(tester, 'lyric-1');
      expect(backend.output.calls.last, 'seek:20000');
      expect(keyed('lyrics-pane'), findsOneWidget);
      final seeks = backend.output.calls.length;
      await tester.tapAt(
        tester.getTopRight(keyed('lyrics-pane')) + const Offset(-5, 8),
      );
      await tester.pumpAndSettle();
      expect(keyed('sheet-cover'), findsOneWidget);
      expect(backend.output.calls, hasLength(seeks));
    },
  );

  testWidgets(
    'song comment likes, replies and new messages wait for acknowledgement and preserve failed drafts',
    (tester) async {
      var fail = true;
      final writes = <(NeteaseEndpoint, Json)>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.commentNew) {
            return ok({
              'data': {
                'comments': [comment(42, '晚风')],
              },
            });
          }
          writes.add((endpoint, args));
          if (fail && endpoint == NeteaseEndpoint.commentReply) {
            return {
              'status': 200,
              'body': {'code': 403, 'message': '请先登录'},
            };
          }
          return ok({});
        };
      await launch(tester, backend);
      await tapKey(tester, 'more-cloud:101');
      await tapKey(tester, 'tool-comments');
      await tapKey(tester, 'like-42');
      expect(find.text('3'), findsOneWidget);
      await tapKey(tester, 'reply-42');
      await tester.enterText(keyed('comment-draft'), '谢谢');
      await tester.pumpAndSettle();
      await tapKey(tester, 'comment-send');
      expect(find.text('请先登录'), findsOneWidget);
      expect(find.text('谢谢'), findsOneWidget);
      fail = false;
      await tapKey(tester, 'comment-send');
      await tester.enterText(keyed('comment-draft'), '好听');
      await tester.pumpAndSettle();
      await tapKey(tester, 'comment-send');
      expect(writes.first.$1, NeteaseEndpoint.commentLike);
      expect(writes.first.$2, {'type': 0, 'id': '101', 'cid': '42', 't': 1});
      expect(writes[2].$2['cid'], '42');
      expect(writes.last.$1, NeteaseEndpoint.commentAdd);
      expect(writes.last.$2.containsKey('cid'), false);
    },
  );
}
