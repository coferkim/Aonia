import 'dart:async';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/cloud_pages.dart';
import 'package:aonia/ui/listening_shelves_page.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/playlist_page.dart';
import 'package:aonia/ui/room_destination.dart';
import 'package:aonia/ui/social_widgets.dart';
import 'package:aonia/ui/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import 'social_test.dart' show ok, login, message, comment, viewer, peer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

typedef Endpoint = NeteaseEndpoint;
Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'guest sees inline QR and SMS login without nested routes, then searches people by ID without starting a session',
    (tester) async {
      final local = NeteaseMusic();
      addTearDown(local.close);
      final calls = <Endpoint>[];
      final studio = TestStudio()
        ..featureCall = (ep, args) async {
          calls.add(ep);
          return switch (ep) {
            Endpoint.loginStatus => login(),
            Endpoint.loginQrKey => ok({
              'data': {'unikey': 'guest-key'},
            }),
            Endpoint.loginQrCreate => local.operations.loginQrCreate(args),
            Endpoint.userDetail => ok({'profile': peer}),
            _ => throw StateError(ep.name),
          };
        };
      await launch(tester, studio);
      expect(calls, isEmpty);
      await tapKey(tester, 'nav-3');
      expect(keyed('profile-guest'), findsOneWidget);
      expect(keyed('account-qr'), findsOneWidget);
      expect(find.text('短信登录'), findsOneWidget);
      expect(calls, [
        Endpoint.loginStatus,
        Endpoint.loginQrKey,
        Endpoint.loginQrCreate,
      ]);
      await tapKey(tester, 'search');
      expect(keyed('segment-用户'), findsNothing);
      await tester.enterText(keyed('search-input'), '21');
      await tester.pump();
      expect(calls.where((ep) => ep == Endpoint.userDetail), isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(keyed('person-21'), findsOneWidget);
      expect(calls, contains(Endpoint.userDetail));
    },
  );

  testWidgets(
    'from profile playlist to comments, latest cursor, and author profile without playing audio',
    (tester) async {
      final oldHot = Completer<Json>();
      final pages = <int>[];
      final onlineArt = <bool>[];
      final studio = TestStudio()
        ..readArt = (_, online) async {
          onlineArt.add(online);
          return null;
        }
        ..featureCall = (ep, args) async {
          switch (ep) {
            case Endpoint.loginStatus:
              return login(viewer);
            case Endpoint.userDetail:
              return ok({'profile': args['uid'] == '10' ? viewer : peer});
            case Endpoint.userPlaylist:
              return ok({
                'playlist': args['uid'] == '10'
                    ? [
                        {'id': 86, 'name': '夜航', 'trackCount': 1},
                      ]
                    : [],
              });
            case Endpoint.playlistDetail:
              return ok({
                'playlist': {
                  'id': 86,
                  'name': '夜航',
                  'trackCount': 1,
                  'creator': viewer,
                  'trackIds': [
                    {'id': 17},
                  ],
                  'tracks': [
                    {'id': 17, 'name': '晚风'},
                  ],
                },
              });
            case Endpoint.commentNew:
              if (args['sortType'] == 2) return oldHot.future;
              pages.add(args['pageNo'] as int);
              expect(args['cursor'], pages.length == 1 ? '0' : '700');
              return ok({
                'data': {
                  'comments': [
                    comment(42, '听见晚风'),
                    if (pages.length > 1) comment(43, '第二页'),
                  ],
                  'hasMore': pages.length == 1,
                  'cursor': '700',
                },
              });
            default:
              throw StateError(ep.name);
          }
        };
      await launch(tester, studio);
      await tapKey(tester, 'nav-3');
      expect(find.text('海盐'), findsOneWidget);
      await tapKey(tester, 'profile-list-86');
      await tapKey(tester, 'more-cloud:17');
      await tester.tap(keyed('tool-comments'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      await tapKey(tester, 'comment-sort-true');
      oldHot.complete(
        ok({
          'data': {
            'comments': [comment(99, '过时页面')],
          },
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('过时页面'), findsNothing);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('听见晚风'), findsOneWidget);
      expect(find.text('第二页'), findsOneWidget);
      expect(pages, [1, 2]);
      expect(find.text('加载更多'), findsNothing);
      await tapKey(tester, 'comment-user-42');
      expect(keyed('message-user'), findsOneWidget);
      expect(studio.played, isEmpty);
      expect(onlineArt, isNotEmpty);
      expect(onlineArt, everyElement(true));
    },
  );

  testWidgets(
    'people search to DM: only one in flight, failure keeps draft, retry is acknowledged once',
    (tester) async {
      final requests = <Completer<Json>>[];
      final studio = TestStudio()
        ..featureCall = (ep, args) async {
          switch (ep) {
            case Endpoint.loginStatus:
              return login(viewer);
            case Endpoint.userDetail:
              return ok({'profile': args['uid'] == '10' ? viewer : peer});
            case Endpoint.userPlaylist:
              return ok({'playlist': []});
            case Endpoint.cloudsearch:
              if (args['type'] == 100) {
                return ok({
                  'result': {'artists': []},
                });
              }
              expect(args['type'], 1002);
              return ok({
                'result': {
                  'userprofiles': [peer],
                },
              });
            case Endpoint.msgPrivateHistory:
              expect(args['uid'], '21');
              return ok({
                'msgs': [message(33, 300)],
              });
            case Endpoint.sendText:
              expect(args, {'user_ids': '21', 'msg': '测试草稿'});
              final wait = Completer<Json>();
              requests.add(wait);
              return wait.future;
            default:
              throw StateError(ep.name);
          }
        };
      await launch(tester, studio);
      await tapKey(tester, 'search');
      expect(keyed('segment-用户'), findsNothing);
      await tester.enterText(keyed('search-input'), '潮');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tapKey(tester, 'person-21');
      await tapKey(tester, 'message-user');
      expect(find.text('你好'), findsOneWidget);
      await tester.enterText(keyed('message-draft'), '测试草稿');
      await tester.pump();
      await tester.tap(keyed('message-send'));
      await tester.pump();
      await tester.tap(keyed('message-send'));
      await tester.pump();
      expect(requests, hasLength(1));
      requests.first.complete(ok({'code': 403, 'message': '对方暂不接受私信'}));
      await tester.pumpAndSettle();
      expect(find.text('对方暂不接受私信'), findsOneWidget);
      expect(
        tester.widget<GlassInput>(keyed('message-draft')).controller!.text,
        '测试草稿',
      );
      await tester.tap(keyed('message-send'));
      await tester.pump();
      requests.last.complete(ok({}));
      await tester.pumpAndSettle();
      expect(requests, hasLength(2));
      expect(
        tester.widget<GlassInput>(keyed('message-draft')).controller!.text,
        isEmpty,
      );
      expect(find.text('测试草稿'), findsOneWidget);
      expect(find.text('对方暂不接受私信'), findsNothing);
    },
  );

  testWidgets(
    'inbox opens outgoing conversation with the other participant and paginates history without duplicate bubbles',
    (tester) async {
      final before = <int>[];
      final studio = TestStudio()
        ..featureCall = (ep, args) async {
          switch (ep) {
            case Endpoint.loginStatus:
              return login(viewer);
            case Endpoint.userDetail:
              return ok({'profile': viewer});
            case Endpoint.userPlaylist:
              return ok({'playlist': []});
            case Endpoint.msgPrivate:
              return ok({
                'msgs': [
                  {
                    'fromUser': viewer,
                    'toUser': peer,
                    'lastMsg': '{"msg":"预览"}',
                    'newMsgCount': 3,
                  },
                ],
              });
            case Endpoint.msgPrivateHistory:
              expect(args['uid'], '21');
              before.add(args['before'] as int);
              return ok({
                'msgs': [
                  message(3, 300),
                  if (before.length > 1) message(2, 200, msg: '更早的聊天'),
                ],
                'more': before.length == 1,
              });
            default:
              throw StateError(ep.name);
          }
        };
      await launch(tester, studio);
      await tapKey(tester, 'nav-2');
      expect(find.text('预览'), findsOneWidget);
      await tapKey(tester, 'thread-21');
      await tester.tap(find.text('更早的消息'));
      await tester.pumpAndSettle();
      expect(keyed('message-3'), findsOneWidget);
      expect(find.text('更早的聊天'), findsOneWidget);
      expect(before, [0, 300]);
      await back(tester);
      expect(keyed('thread-21'), findsOneWidget);
    },
  );

  testWidgets('account favorites resolve the corresponding cloud artwork', (
    tester,
  ) async {
    final flags = <bool>[];
    final studio = TestStudio()
      ..readArt = (_, online) async {
        flags.add(online);
        return null;
      }
      ..featureCall = (endpoint, args) async => switch (endpoint) {
        Endpoint.loginStatus => login(viewer),
        Endpoint.likelist => ok({
          'ids': [17],
        }),
        Endpoint.songDetail => ok({
          'songs': [
            {'id': 17, 'name': '海风'},
          ],
        }),
        _ => throw StateError(endpoint.name),
      };
    await launch(tester, studio);
    await tapKey(tester, 'nav-1');
    flags.clear();
    await tapKey(tester, 'open-favorites');
    expect(find.text('海风'), findsOneWidget);
    expect(flags, [true]);
  });

  for (final dest in [RoomDestination.cloud, RoomDestination.recent]) {
    for (final width in [390.0, 1440.0]) {
      testWidgets('$dest at $width uses final row geometry on arrival', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 816);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final data = Completer<Json>();
        final auth = Completer<Json>();
        final backend = TestStudio()
          ..featureCall = (endpoint, args) async => switch (endpoint) {
            Endpoint.loginStatus => auth.future,
            Endpoint.userCloud || Endpoint.recordRecentSong => data.future,
            _ => throw StateError(endpoint.name),
          };
        final studio = StudioController(backend);
        addTearDown(studio.dispose);
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              child: ListeningShelvesPage(
                studio: studio,
                destination: dest,
                onPlaylist: (_) {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        final bone = find.byType(SkeletonBone).first;
        final initial = tester.getCenter(bone);
        auth.complete(login(viewer));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.getCenter(bone), initial);
        final songs = [
          for (var i = 1; i <= 12; i++) {'id': i, 'name': '歌曲 $i'},
        ];
        data.complete(
          ok({
            'data': dest == RoomDestination.cloud
                ? [
                    for (final song in songs)
                      {'songId': song['id'], 'simpleSong': song},
                  ]
                : {
                    'list': [
                      for (final (i, song) in songs.indexed)
                        {
                          'playTime': 1700000000000 - i * 60000,
                          'playCount': i + 1,
                          'data': song,
                        },
                    ],
                  },
          }),
        );
        await tester.pump();
        await tester.pump();
        List<Rect> rows() => [
          for (var i = 0; i < 5; i++)
            tester.getRect(find.byType(TrackRow).at(i)),
        ];
        final arrived = rows();
        expect(arrived.first.center.dy, closeTo(initial.dy, 1));
        if (dest == RoomDestination.recent) {
          final sort = tester.getRect(keyed('recent-sort'));
          final batch = tester.getRect(keyed('recent-batch'));
          expect(batch.center.dy, sort.center.dy);
          expect(batch.height, 44);
          expect(
            find.ancestor(
              of: find.text('批量选择'),
              matching: find.byType(ActionPill),
            ),
            findsNothing,
          );
        }
        for (final ms in [16, 64, 78, 120]) {
          await tester.pump(Duration(milliseconds: ms));
          expect(rows(), arrived);
          if (ms == 64) {
            double opacity(int index) => tester
                .widget<FadeTransition>(keyed('track-entrance-$index'))
                .opacity
                .value;
            expect(opacity(0), greaterThan(opacity(2)));
            expect(opacity(2), greaterThan(opacity(4)));
          }
          expect(find.byType(TrackListSkeleton), findsNothing);
        }
        if (dest == RoomDestination.recent) {
          final cover = find.byType(RecordArt).first;
          final artwork = tester.state(cover);
          final firstTop = tester.getTopLeft(cover).dy;
          for (var toggle = 0; toggle < 2; toggle++) {
            await tester.tap(keyed('recent-batch'));
            for (final ms in [0, 30, 90, 110]) {
              await tester.pump(Duration(milliseconds: ms));
              expect(tester.state(cover), same(artwork));
              expect(tester.getTopLeft(cover).dy, firstTop);
            }
          }
        }
      });
    }
  }

  testWidgets('scroll and remount never replay the first viewport', (
    tester,
  ) async {
    final entrance = TrackListEntrance();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget list() => CupertinoApp(
      home: CustomScrollView(
        controller: scroll,
        slivers: [
          entrance.sliver(
            itemCount: 120,
            itemBuilder: (_, index) =>
                SizedBox(height: 68, child: Text('第 $index 行')),
          ),
        ],
      ),
    );
    final first = keyed('track-entrance-0');
    double opacity() => tester.widget<FadeTransition>(first).opacity.value;
    await tester.pumpWidget(list());
    await tester.pump(const Duration(milliseconds: 50));
    expect(opacity(), inExclusiveRange(0, 1));
    scroll.jumpTo(8);
    await tester.pump();
    expect(opacity(), 1);
    scroll.jumpTo(1800);
    await tester.pump();
    expect(first, findsNothing);
    scroll.jumpTo(0);
    await tester.pump();
    expect(opacity(), 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(list());
    expect(find.text('第 0 行'), findsOneWidget);
    expect(first, findsNothing);
  });

  testWidgets('reduced motion paints all rows immediately', (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: CustomScrollView(
            slivers: [
              TrackListEntrance().sliver(
                itemCount: 10,
                itemBuilder: (_, i) => SizedBox(height: 48, child: Text('$i')),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('4'), findsOneWidget);
    expect(keyed('track-entrance-0'), findsNothing);
  });

  testWidgets('playlist refresh preserves rows and completed entrance', (
    tester,
  ) async {
    final refreshData = Completer<Json>();
    var requests = 0;
    final response = ok({
      'playlist': {
        'id': 86,
        'name': '夜航',
        'trackCount': fixtureRecords.length,
        'creator': viewer,
        'trackIds': [
          for (final item in fixtureRecords) {'id': item['id']},
        ],
        'tracks': fixtureRecords,
      },
    });
    final backend = TestStudio()
      ..featureCall = (endpoint, _) async => switch (endpoint) {
        Endpoint.loginStatus => login(viewer),
        Endpoint.playlistDetail =>
          requests++ == 0 ? response : refreshData.future,
        _ => throw StateError(endpoint.name),
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: SocialPlaylistPage(
          studio: studio,
          playlist: const SocialPlaylist('86', '夜航', null, 3),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final item = keyed('track-entrance-0');
    final state = tester.element(item);
    final bounds = tester.getRect(item);
    final refresh = tester
        .widget<GlassRefresh>(find.byType(GlassRefresh, skipOffstage: false))
        .onRefresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 480));
    expect(find.byType(TrackListSkeleton), findsNothing);
    expect(tester.element(item), same(state));
    expect(tester.getRect(item), bounds);
    refreshData.complete(response);
    await refresh;
    await tester.pump();
    expect(tester.element(item), same(state));
    expect(tester.widget<FadeTransition>(item).opacity.value, 1);
  });

  for (final embedded in [false, true]) {
    testWidgets('new page occupies only its rows with embedded=$embedded', (
      tester,
    ) async {
      final page = Completer<SocialPage<String>>();
      final feed = SocialFeed<String>(
        sliver: embedded,
        load: (offset, _) async =>
            offset == 0 ? const SocialPage(['one'], next: 1) : page.future,
        identity: (item) => item,
        empty: '空',
        loadingMore: const SizedBox(height: 192),
        row: (item, _) => SizedBox(height: 44, child: Text(item)),
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: embedded ? CustomScrollView(slivers: [feed]) : feed,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('加载更多'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      page.complete(const SocialPage(['one', 'two', 'three']));
      await tester.pump();
      await tester.pump();
      for (final ms in [0, 80, 220]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(
          tester.getTopLeft(find.text('two')).dy,
          tester.getBottomLeft(find.text('one')).dy,
        );
        expect(
          tester.getTopLeft(find.text('three')).dy,
          tester.getBottomLeft(find.text('two')).dy,
        );
      }
    });
  }

  testWidgets(
    'favorite refresh preserves the visible list during a delayed request',
    (tester) async {
      final data = Completer<Json>();
      var requests = 0;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          Endpoint.loginStatus => login(viewer),
          Endpoint.likelist => ok({
            'ids': [17],
          }),
          Endpoint.songDetail =>
            requests++ == 0
                ? ok({
                    'songs': [
                      {'id': 17, 'name': '旧名'},
                    ],
                  })
                : data.future,
          _ => throw StateError(endpoint.name),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(child: CloudLikesPage(studio: studio)),
        ),
      );
      await tester.pumpAndSettle();
      final state = tester.element(find.byType(CustomScrollView));
      final refresh = tester
          .widget<GlassRefresh>(find.byType(GlassRefresh, skipOffstage: false))
          .onRefresh();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.element(find.byType(CustomScrollView)), same(state));
      expect(find.text('旧名'), findsOneWidget);
      expect(find.byType(TrackListSkeleton), findsNothing);
      data.complete(
        ok({
          'songs': [
            {'id': 17, 'name': '新名'},
          ],
        }),
      );
      await refresh;
      await tester.pumpAndSettle();
      expect(find.text('新名'), findsOneWidget);
    },
  );

  testWidgets('retry after a failed refresh still works on an exhausted feed', (
    tester,
  ) async {
    int reads = 0;
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: SocialFeed<String>(
            start: 1,
            load: (page, cursor) async {
              expect(page, 1);
              reads++;
              if (reads == 2) throw const FeatureFailure('刷新失败');
              return SocialPage([reads == 1 ? '旧' : '新']);
            },
            identity: (value) => value,
            row: (value, _) => Text(value),
            empty: '空',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 430));
    await tester.pumpAndSettle();
    expect(find.text('刷新失败'), findsOneWidget);
    expect(find.text('旧'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('新'), findsOneWidget);
    expect(find.text('旧'), findsNothing);
  });
}
