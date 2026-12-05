import 'dart:async';

import 'package:aonia/api/netease.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show login, ok, viewer, peer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  testWidgets(
    'all four destinations, self notes and albums work without annual reports',
    (tester) async {
      final calls = <NeteaseEndpoint>[];
      final vip = Completer<Json>();
      final studio = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.userDetail => ok({
              'profile': args['uid'] == '10'
                  ? {...viewer, 'followeds': 47, 'follows': 16}
                  : peer,
              'level': 8,
            }),
            NeteaseEndpoint.userDetailNew => ok({}),
            NeteaseEndpoint.vipInfoV2 => vip.future,
            NeteaseEndpoint.listenDataTotal => ok({
              'data': {'totalSeconds': 7200},
            }),
            NeteaseEndpoint.recordRecentSong => ok({
              'data': {
                'list': [
                  {
                    'playTime': 1741010261000,
                    'data': {'id': 78, 'name': '最近听的歌'},
                  },
                ],
              },
            }),
            NeteaseEndpoint.recordRecentAlbum => ok({
              'data': {
                'list': [
                  {
                    'data': {
                      'id': 81,
                      'name': '唱片集',
                      'artist': {'name': '录音室'},
                    },
                  },
                ],
              },
            }),
            NeteaseEndpoint.userRecord => ok({'allData': []}),
            NeteaseEndpoint.album => ok({
              'songs': [
                {'id': 91, 'name': '专辑中的歌'},
              ],
            }),
            NeteaseEndpoint.userPlaylist => ok({'playlist': []}),
            NeteaseEndpoint.userEvent => ok({
              'events': [
                if (args['lasttime'] != -1)
                  {'id': 50, 'user': viewer, 'json': '{"msg":"本人笔记"}'},
                {'id': 51, 'user': peer, 'json': '{"msg":"朋友的内容"}'},
              ],
              'more': args['lasttime'] == -1,
              'lasttime': 40,
            }),
            NeteaseEndpoint.msgPrivate => ok({'msgs': []}),
            NeteaseEndpoint.event => ok({
              'event': [
                {'id': 20, 'user': peer, 'json': '{"msg":"朋友的内容"}'},
              ],
            }),
            _ => throw StateError(endpoint.name),
          };
        };
      await launch(tester, studio);
      for (final (index, label) in ['推荐', '搜索', '私信', '主页'].indexed) {
        expect(
          tester.widget<Semantics>(keyed('nav-$index')).properties.label,
          label,
        );
      }
      await tapKey(tester, 'nav-1');
      expect(keyed('search-input'), findsOneWidget);
      expect(keyed('close-sheet'), findsNothing);
      expect(calls, isEmpty);
      await tapKey(tester, 'nav-3');
      expect(find.text('海盐'), findsOneWidget);
      expect(find.text('Lv.8'), findsOneWidget);
      expect(find.text('累计 2 小时'), findsOneWidget);
      vip.complete(
        ok({
          'data': {'userId': '10', 'isSvip': true, 'redVipLevel': 5},
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('SVIP 5'), findsOneWidget);
      await tapKey(tester, 'segment-笔记');
      expect(find.text('朋友的内容'), findsNothing);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('本人笔记'), findsOneWidget);
      await tapKey(tester, 'listening-archive');
      expect(find.text('最近听的歌'), findsOneWidget);
      await tapKey(tester, 'segment-唱片墙');
      await tester.tap(find.text('唱片集'));
      await tester.pumpAndSettle();
      expect(find.text('专辑中的歌'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(keyed('segment-年度听歌记录'), findsNothing);
      expect(calls, isNot(contains(NeteaseEndpoint.listenDataYearReport)));
      expect(calls, isNot(contains(NeteaseEndpoint.summaryAnnual)));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'nav-2');
      expect(find.text('暂无私信'), findsOneWidget);
      await tapKey(tester, 'segment-朋友圈');
      expect(find.text('朋友的内容'), findsOneWidget);
      final previous = calls
          .where((call) => call == NeteaseEndpoint.listenDataTotal)
          .length;
      await tapKey(tester, 'post-author-20');
      expect(keyed('listening-archive'), findsNothing);
      expect(
        calls.where((call) => call == NeteaseEndpoint.listenDataTotal),
        hasLength(previous),
      );
    },
  );

  testWidgets(
    'guests can switch feeds without fetching private data at narrow widths and large type',
    (tester) async {
      final calls = <NeteaseEndpoint>[];
      final studio = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          return login();
        };
      await launch(tester, studio, size: const Size(320, 568), scale: 1.8);
      await tapKey(tester, 'nav-3');
      expect(keyed('profile-guest'), findsOneWidget);
      expect(find.text('扫码登录'), findsOneWidget);
      expect(find.text('短信登录'), findsOneWidget);
      expect(find.text('SVIP'), findsNothing);
      await tester.tap(find.text('短信登录'));
      await tester.pumpAndSettle();
      expect(keyed('sms-phone'), findsOneWidget);
      expect(keyed('sms-code'), findsOneWidget);
      await tapKey(tester, 'nav-2');
      await tapKey(tester, 'segment-朋友圈');
      expect(find.text('登录后查看朋友圈'), findsOneWidget);
      expect(
        calls,
        everyElement(
          isIn(const {
            NeteaseEndpoint.loginStatus,
            NeteaseEndpoint.loginQrKey,
            NeteaseEndpoint.loginQrCreate,
          }),
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
