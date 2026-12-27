import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/library/audio_tags.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/studio/album_art_cache.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/song_download.dart';
import 'package:aonia/studio/together.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/download_widgets.dart';
import 'package:aonia/ui/floating_motion.dart';
import 'package:aonia/ui/frosted.dart';
import 'package:aonia/ui/local_music_page.dart';
import 'package:aonia/ui/recognition_page.dart';
import 'package:aonia/ui/record_widgets.dart' show TrackRow;
import 'package:aonia/ui/search_control.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_messages.dart';
import 'package:aonia/ui/social_post.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:aonia/ui/song_comments.dart';
import 'package:aonia/ui/together_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'social_test.dart' show ok, login, viewer, peer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  test(
    'formatLikeCount shows exact count below 10,000 and Nw+ at or above',
    () {
      expect(formatLikeCount(-5), '0');
      expect(formatLikeCount(0), '0');
      expect(formatLikeCount(1), '1');
      expect(formatLikeCount(8520), '8520');
      expect(formatLikeCount(9999), '9999');
      expect(formatLikeCount(10000), '1w+');
      expect(formatLikeCount(468230), '46w+');
      expect(formatLikeCount(1005230), '100w+');
    },
  );

  testWidgets(
    'PlayerSheet displays formatted red-heart like count and updates on toggle',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.likelist => ok({'ids': const []}),
          NeteaseEndpoint.songRedCount => ok({
            'data': {'count': args['id'] == '101' ? 468230 : 9520},
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend, size: const Size(390, 844));
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'open-player');
      expect(find.byType(PlayerSheet), findsOneWidget);
      expect(keyed('sheet-like-count'), findsOneWidget);
      expect(find.text('46w+'), findsOneWidget);
      final heartIcon = find.descendant(
        of: keyed('sheet-like'),
        matching: find.byType(Icon),
      );
      final heartRect = tester.getRect(heartIcon);
      final countRect = tester.getRect(keyed('sheet-like-count'));
      expect(countRect.center.dx, greaterThan(heartRect.center.dx));
      expect(countRect.center.dy, greaterThan(heartRect.center.dy));

      await tapKey(tester, 'close-sheet');
      await tapKey(tester, 'track-cloud:102');
      await tapKey(tester, 'open-player');
      expect(find.text('9520'), findsOneWidget);

      // Toggling favorite optimistically increments count under 10,000.
      await tapKey(tester, 'sheet-like');
      expect(find.text('9521'), findsOneWidget);
    },
  );

  testWidgets(
    'Personal FM sleeves expand on entering and returning to recommend tab',
    (tester) async {
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(390, 844));

      // Switch away to search, then switch back to recommend and inspect early vs settled gap.
      await tapKey(tester, 'nav-1');
      await tester.tap(keyed('nav-0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 24));
      final earlyGap =
          tester.getRect(keyed('mix-sleeve-1')).left -
          tester.getRect(keyed('mix-sleeve-0')).left;
      await tester.pumpAndSettle();
      final settledGap =
          tester.getRect(keyed('mix-sleeve-1')).left -
          tester.getRect(keyed('mix-sleeve-0')).left;
      expect(settledGap, greaterThan(earlyGap + 4));
    },
  );

  testWidgets(
    'Playlist detail restores its standalone mini player after a visit to song comments',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.toplistDetail => ok({
            'list': [
              {'id': 46, 'name': '飙升榜', 'trackCount': 3},
            ],
          }),
          NeteaseEndpoint.playlistDetail => ok({
            'playlist': {
              'id': 46,
              'name': '飙升榜',
              'trackCount': fixtureRecords.length,
              'tracks': fixtureRecords,
            },
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend, size: const Size(390, 844));
      await tapKey(tester, 'track-cloud:101');
      final homeMini = tester.getRect(keyed('mini-glass'));

      await tapKey(tester, 'nav-1');
      await tapKey(tester, 'open-charts');
      expect(find.text('排行榜'), findsOneWidget);
      expect(keyed('detail-miniplayer'), findsOneWidget);
      // The workspace player joins the navigation bar. Detail pages have
      // no such bar and keep their own rounded player with 16 px gutters.
      final chartsMini = tester.getRect(keyed('mini-glass'));
      expect(homeMini.size, const Size(300, 74));
      expect(chartsMini.size, const Size(358, 65));
      expect(chartsMini.center.dx, homeMini.center.dx);
      await tapKey(tester, 'online-playlist-46');
      expect(find.text('歌单'), findsOneWidget);
      expect(keyed('track-cloud:103'), findsOneWidget);
      expect(keyed('detail-miniplayer'), findsOneWidget);
      final playlistMini = tester.getRect(keyed('mini-glass'));
      expect(playlistMini, chartsMini);

      await tapKey(tester, 'more-cloud:101');
      await tapKey(tester, 'tool-comments');
      expect(find.text('歌曲评论'), findsOneWidget);
      expect(keyed('comment-draft').hitTestable(), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getRect(keyed('mini-glass')), playlistMini);
      expect(tester.widget<RoundTool>(keyed('mini-play')).label, '暂停播放');

      tester.view.physicalSize = const Size(560, 960);
      await tester.pumpAndSettle();
      expect(tester.getSize(keyed('mini-glass')).width, 470);
      await tapKey(tester, 'mini-play');
      expect(backend.output.calls.last, 'pause');
      await tester.drag(keyed('mini-progress'), const Offset(70, 0));
      await tester.pumpAndSettle();
      expect(backend.output.calls.last, startsWith('seek:'));
      await tapKey(tester, 'mini-next');
      expect(backend.played, [fixtureTracks[0].id, fixtureTracks[1].id]);

      tester.view.physicalSize = const Size(320, 720);
      await tester.pumpAndSettle();
      expect(tester.getSize(keyed('mini-glass')).width, 288);
      expect(keyed('mini-play').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'Messages list keeps the mini player and only conversation hides it without interrupting music',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.msgPrivate => ok({
            'msgs': [
              {'fromUser': peer, 'toUser': viewer, 'lastMsg': '听这首歌'},
            ],
            'more': false,
          }),
          NeteaseEndpoint.msgPrivateHistory => ok({
            'msgs': const [],
            'more': false,
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend);
      await tapKey(tester, 'track-cloud:101');
      expect(tester.widget<RoundTool>(keyed('mini-play')).label, '暂停播放');
      await tapKey(tester, 'nav-2');
      expect(keyed('thread-21'), findsOneWidget);
      expect(keyed('mini-glass'), findsOneWidget);

      await tapKey(tester, 'segment-朋友圈');
      expect(keyed('mini-glass'), findsOneWidget);
      await tapKey(tester, 'segment-私信');
      expect(keyed('mini-glass'), findsOneWidget);
      await tapKey(tester, 'thread-21');
      expect(keyed('message-draft').hitTestable(), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);

      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      await tester.enterText(keyed('message-draft'), '下一首也好听');
      await tester.pumpAndSettle();
      expect(find.text('下一首也好听'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);
      expect(keyed('message-draft').hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('下一首也好听'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(keyed('thread-21'), findsOneWidget);
      expect(keyed('mini-glass'), findsOneWidget);
      await tapKey(tester, 'nav-0');
      expect(keyed('mini-glass'), findsOneWidget);
      expect(tester.widget<RoundTool>(keyed('mini-play')).label, '暂停播放');
      expect(backend.played, [fixtureTracks.first.id]);
      expect(backend.output.calls, isNot(contains('pause')));
    },
  );

  testWidgets(
    'Song comments have a clear composer and no mini player on narrow or wide screens',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.commentNew => ok({
            'data': {'comments': const [], 'hasMore': false},
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.play(fixtureTracks.first, fixtureTracks);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      tester.view.physicalSize = const Size(320, 720);
      await tester.pumpWidget(
        CupertinoApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: SongCommentsPage(studio: studio, song: fixtureTracks.first),
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('mini-glass'), findsNothing);
      expect(keyed('comment-draft').hitTestable(), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.enterText(keyed('comment-draft'), '适合傍晚听');
      await tester.pumpAndSettle();
      expect(keyed('comment-draft').hitTestable(), findsOneWidget);
      expect(find.text('适合傍晚听'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);
      expect(studio.playing, isTrue);

      tester.view.resetViewInsets();
      tester.view.physicalSize = const Size(1100, 760);
      await tester.pumpAndSettle();
      expect(keyed('mini-glass'), findsNothing);
      expect(keyed('comment-draft').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'LocalMusicPage imports selected files, displays groups and avoids duplicate MiniPlayer',
    (tester) async {
      late Directory root;
      late LocalMusicLibrary library;
      late LocalTrack track;
      late StudioController studio;
      late File selected;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('aonia-local-ui-');
        final wav = File.fromUri(root.uri.resolve('tone.wav'));
        await wav.writeAsBytes(List<int>.filled(64, 1));
        library = LocalMusicLibrary(
          Directory.fromUri(root.uri.resolve('lib/')),
        );
        track = await library.importFile(
          wav,
          title: '晴天',
          artist: '周杰伦',
          album: '叶惠美',
          duration: const Duration(seconds: 269),
        );
        studio = StudioController(
          NativeStudio(
            root,
            TestAudio(),
            online: () => NeteaseMusic.local(library.directory),
            library: library,
          ),
        );
        await studio.initialize();
        await library.tracks();
        selected = File.fromUri(root.uri.resolve('单独导入.wav'));
        await selected.writeAsBytes(List<int>.filled(64, 2));
        await File.fromUri(selected.uri.resolve('单独导入.lrc'))
            .writeAsString('[00:01]单独导入的歌词');
      });
      addTearDown(() async {
        studio.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (await root.exists()) {
          try {
            await root.delete(recursive: true);
          } catch (_) {}
        }
      });

      Future<void> waitUntil(bool Function() ready) async {
        for (var i = 0; i < 100 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 300));
      }

      var picked = 0;
      final audio = AudioImport(
        '单独导入.wav',
        selected.openRead,
        originalFile: selected,
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: LocalMusicPage(
            studio: studio,
            embedded: false,
            pickAudio: () async => ++picked == 1
                ? []
                : [audio, audio, AudioImport('readme.txt', selected.openRead)],
          ),
        ),
      );
      await waitUntil(() => find.text('晴天').evaluate().isNotEmpty);

      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('1 首歌曲 · 1 张专辑 · 1 位歌手'), findsOneWidget);

      // Switch to 按专辑 and expand album card.
      await tester.tap(find.text('按专辑'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(keyed('local-album-叶惠美'), findsOneWidget);
      await tester.tap(keyed('local-album-叶惠美'));
      await waitUntil(() => find.text('晴天').evaluate().isNotEmpty);
      expect(find.text('晴天'), findsOneWidget);

      // Switch to 按歌手 and expand artist + nested album.
      await tester.tap(find.text('按歌手'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(keyed('local-artist-周杰伦'), findsOneWidget);
      await tester.tap(keyed('local-artist-周杰伦'));
      await waitUntil(
        () => keyed('local-artist-周杰伦-叶惠美').evaluate().isNotEmpty,
      );
      expect(keyed('local-artist-周杰伦-叶惠美'), findsOneWidget);

      // Toggle local favorite via heart button and verify 我喜欢 tab updates immediately.
      await tester.tap(find.text('全部'));
      await waitUntil(() => keyed('heart-${track.id}').evaluate().isNotEmpty);
      await tester.ensureVisible(keyed('heart-${track.id}'));
      await tester.pump();
      await tester.tap(keyed('heart-${track.id}'));
      await waitUntil(() => studio.localFavoriteIds.contains(track.id));
      expect(studio.localFavoriteIds, contains(track.id));
      await tester.tap(find.text('我喜欢'));
      await waitUntil(() => find.text('晴天').evaluate().isNotEmpty);
      expect(find.text('晴天'), findsOneWidget);

      // Embedded mode must NOT render a duplicate FeatureFrame detail-miniplayer.
      await tester.ensureVisible(keyed('local-play'));
      await tester.pump();
      await tester.tap(keyed('local-play'));
      await waitUntil(() => studio.current != null);
      expect(studio.current?.id, track.id);

      await tester.tap(find.text('全部'));
      await tester.ensureVisible(keyed('local-more'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('local-more'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('local-menu-import'));
      await tester.pumpAndSettle();
      expect(picked, 1);
      expect(find.text('单独导入'), findsNothing);
      await tester.tap(keyed('local-more'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('local-menu-import'));
      await waitUntil(() => find.text('单独导入').evaluate().isNotEmpty);
      expect(picked, 2);
      expect(find.text('已导入 1 首，1 首已在曲库，1 首导入失败'), findsOneWidget);
      expect(find.text('单独导入'), findsOneWidget);
      final imported = tester
          .widgetList<TrackRow>(find.byType(TrackRow))
          .singleWhere((row) => row.track.title == '单独导入')
          .track;
      await tester.pumpWidget(
        CupertinoApp(
          home: TrackLyrics(studio: studio, track: imported),
        ),
      );
      await waitUntil(() => find.text('单独导入的歌词').evaluate().isNotEmpty);
      expect(find.text('单独导入的歌词'), findsOneWidget);

      await tester.pumpWidget(
        CupertinoApp(home: LocalMusicPage(studio: studio, embedded: true)),
      );
      await waitUntil(() => find.text('晴天').evaluate().isNotEmpty);
      expect(keyed('detail-miniplayer'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  test(
    'Android network_security_config permits NetEase VOD cleartext domains',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(
        manifest,
        contains(
          'android:networkSecurityConfig="@xml/network_security_config"',
        ),
      );
      final config = File(
        'android/app/src/main/res/xml/network_security_config.xml',
      ).readAsStringSync();
      expect(config, contains('cleartextTrafficPermitted="true"'));
      expect(config, contains('126.net'));
      expect(config, contains('127.net'));
      expect(config, contains('163.com'));
    },
  );

  test('StudioController reports listening duration via scrobbleV1 with scrobble fallback', () async {
    final reports = <(NeteaseEndpoint, Json)>[];
    var failV1 = false;
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async {
        if (endpoint == NeteaseEndpoint.scrobbleV1 ||
            endpoint == NeteaseEndpoint.scrobble) {
          reports.add((endpoint, Map<String, dynamic>.from(args)));
          if (endpoint == NeteaseEndpoint.scrobbleV1 && failV1) {
            return {
              'status': 500,
              'body': {'code': -1},
            };
          }
          return ok({'data': 'ok'});
        }
        return switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.likelist => ok({'ids': const []}),
          _ => fixtureDiscovery(endpoint, args),
        };
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.initialize();

    void tickSeconds(int seconds) {
      for (var s = 0; s <= seconds; s += 2) {
        backend.output.positions.add(Duration(seconds: s));
      }
    }

    // 1. Completing a cloud song reports scrobbleV1 with end: 'playend'.
    await studio.play(fixtureTracks[0], fixtureTracks);
    tickSeconds(16);
    backend.output.phases.add(PlaybackPhase.completed);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(reports, hasLength(1));
    expect(reports.first.$1, NeteaseEndpoint.scrobbleV1);
    expect(reports.first.$2['id'], '101');
    expect(reports.first.$2['time'], 16);
    expect(reports.first.$2['end'], 'playend');

    // 2. Switching away after >=10s reports scrobbleV1 with end: 'interrupt'.
    reports.clear();
    await studio.play(fixtureTracks[1], fixtureTracks);
    tickSeconds(12);
    await studio.play(fixtureTracks[2], fixtureTracks);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(reports, hasLength(1));
    expect(reports.first.$1, NeteaseEndpoint.scrobbleV1);
    expect(reports.first.$2['id'], '102');
    expect(reports.first.$2['time'], 12);
    expect(reports.first.$2['end'], 'interrupt');

    // 3. When scrobbleV1 fails, automatically falls back to legacy scrobble.
    reports.clear();
    failV1 = true;
    tickSeconds(14);
    await studio.play(fixtureTracks[0], fixtureTracks);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(reports.map((e) => e.$1).toList(), [
      NeteaseEndpoint.scrobbleV1,
      NeteaseEndpoint.scrobble,
    ]);
    expect(reports.last.$2['id'], '103');
    expect(reports.last.$2['time'], 14);

    // 4. Short <10s skips and local tracks do not report scrobble.
    reports.clear();
    failV1 = false;
    tickSeconds(4);
    final local = StudioTrack(
      id: 'local:test-1',
      title: 'Local Tone',
      artist: 'Tester',
      album: 'Local',
      duration: const Duration(seconds: 60),
    );
    await studio.play(local, [local]);
    tickSeconds(20);
    backend.output.phases.add(PlaybackPhase.completed);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(reports, isEmpty);
  });

  testWidgets(
    'ProfilePage renders all 3 quick actions in one compact row on mobile',
    (tester) async {
      late Directory root;
      late LocalMusicLibrary library;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('aonia-profile-bar-');
        library = LocalMusicLibrary(
          Directory.fromUri(root.uri.resolve('lib/')),
        );
      });
      addTearDown(() async {
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final artistUser = {...viewer, 'artistId': 9981};
      late StudioController studio;
      await tester.runAsync(() async {
        final backend = _ProfileLocalStudio(
          root,
          library,
          (endpoint, args) async => switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(artistUser),
            NeteaseEndpoint.userDetail => ok({
              'profile': artistUser,
              'level': 7,
            }),
            NeteaseEndpoint.userDetailNew => ok({'profile': artistUser}),
            NeteaseEndpoint.userPlaylist => ok({'playlist': const []}),
            NeteaseEndpoint.vipInfo => ok({'data': const {}}),
            NeteaseEndpoint.listenDataTotal => ok({
              'data': {'totalDuration': 36000},
            }),
            NeteaseEndpoint.likelist => ok({'ids': const []}),
            _ => fixtureDiscovery(endpoint, args),
          },
        );
        studio = StudioController(backend);
        await studio.initialize();
      });
      addTearDown(studio.dispose);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(home: ProfilePage(studio: studio, embedded: true)),
      );
      await tester.pumpAndSettle();

      expect(keyed('profile-action-bar'), findsOneWidget);
      expect(keyed('profile-account-manager'), findsOneWidget);
      expect(keyed('profile-local-music'), findsOneWidget);
      expect(keyed('profile-cloud-disk'), findsOneWidget);
      expect(keyed('profile-artist'), findsOneWidget);

      final barRect = tester.getRect(keyed('profile-action-bar'));
      final acctRect = tester.getRect(keyed('profile-account-manager'));
      final localRect = tester.getRect(keyed('profile-local-music'));
      final cloudRect = tester.getRect(keyed('profile-cloud-disk'));
      final artistRect = tester.getRect(keyed('profile-artist'));

      expect(barRect.height, lessThanOrEqualTo(48));
      expect(
        (acctRect.center.dy - localRect.center.dy).abs(),
        lessThanOrEqualTo(1),
      );
      expect(
        (localRect.center.dy - cloudRect.center.dy).abs(),
        lessThanOrEqualTo(1),
      );
      expect(acctRect.right, lessThanOrEqualTo(localRect.left + 2));
      expect(localRect.right, lessThanOrEqualTo(cloudRect.left + 2));
      // Musician entry sits in the ProfileCard above the 3-slot quick action bar.
      expect(artistRect.bottom, lessThanOrEqualTo(barRect.top));
    },
  );

  test(
    'downloadSong uses selected quality, streams byte progress and supports cancellation',
    () async {
      final dir = await Directory.systemTemp.createTemp('aonia-dl-test-');
      addTearDown(() async {
        if (dir.existsSync()) {
          try {
            dir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final requestedLevels = <String>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.songDownloadUrlV1) {
            requestedLevels.add('${args['level']}');
            return ok({
              'data': {
                'code': 200,
                'url': 'https://m8.music.126.net/demo.flac',
                'level': args['level'],
                'type': 'flac',
                'size': 8192,
              },
            });
          }
          return fixtureDiscovery(endpoint, args);
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      // 1. Streaming download emits preparing -> downloading -> completed with exact byte counts.
      final events = <SongDownloadProgress>[];
      final streamClient = MockClient.streaming((request, bodyStream) async {
        final stream = Stream<List<int>>.fromIterable([
          List<int>.filled(4096, 1),
          List<int>.filled(4096, 2),
        ]);
        return http.StreamedResponse(stream, 200, contentLength: 8192);
      });
      final message = await downloadSong(
        studio,
        fixtureTracks.first,
        directory: dir,
        level: 'lossless',
        httpClient: streamClient,
        onProgress: events.add,
        clearOnDismiss: false,
      );
      expect(requestedLevels, ['lossless']);
      expect(message, contains('无损'));
      expect(events.first.phase, DownloadPhase.preparing);
      expect(
        events.any(
          (e) =>
              e.phase == DownloadPhase.downloading &&
              e.totalBytes == 8192 &&
              e.format == 'flac',
        ),
        isTrue,
      );
      expect(events.last.phase, DownloadPhase.completed);
      expect(events.last.receivedBytes, 8192);
      expect(events.last.fraction, 1.0);
      final savedFiles = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.flac'))
          .toList();
      expect(savedFiles, hasLength(1));
      expect(savedFiles.single.lengthSync(), 8192);

      // 2. Cancelling mid-download throws DownloadCancelled and removes .part file.
      final chunkGate = Completer<void>();
      final cancelClient = MockClient.streaming((request, bodyStream) async {
        final controller = StreamController<List<int>>();
        controller.add(List<int>.filled(2048, 3));
        unawaited(
          chunkGate.future.then((_) {
            controller.add(List<int>.filled(2048, 4));
            controller.close();
          }),
        );
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: 4096,
        );
      });
      final cancelFuture = downloadSong(
        studio,
        fixtureTracks[1],
        directory: dir,
        level: 'hires',
        httpClient: cancelClient,
        clearOnDismiss: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      studio.cancelActiveDownload();
      chunkGate.complete();
      await expectLater(cancelFuture, throwsA(isA<DownloadCancelled>()));
      expect(studio.downloadProgress.value?.phase, DownloadPhase.cancelled);
      expect(
        dir.listSync().whereType<File>().where((f) => f.path.endsWith('.part')),
        isEmpty,
      );
    },
  );

  testWidgets(
    'DownloadProgressBanner and pickDownloadQuality show quality choices and live progress bar',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      String? picked;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) => Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ActionPill(
                  '选择音质',
                  key: const ValueKey('open-dl-quality'),
                  onTap: () async {
                    picked = await pickDownloadQuality(
                      context,
                      studio,
                      const Rect.fromLTWH(100, 100, 40, 40),
                    );
                  },
                ),
                DownloadProgressBanner(studio: studio),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Quality picker opens with quality options and returns chosen level.
      await tester.tap(keyed('open-dl-quality'));
      await tester.pumpAndSettle();
      expect(find.text('选择下载音质'), findsOneWidget);
      expect(keyed('download-quality-lossless'), findsOneWidget);
      expect(keyed('download-quality-hires'), findsOneWidget);
      await tester.tap(keyed('download-quality-lossless'));
      await tester.pumpAndSettle();
      expect(picked, 'lossless');

      // Progress banner shows active download title, quality/format badge, percentage, and cancel button.
      final token = studio.beginDownload();
      studio.updateDownloadProgress(
        const SongDownloadProgress(
          title: '浮光',
          quality: 'lossless',
          format: 'flac',
          phase: DownloadPhase.downloading,
          receivedBytes: 2 * 1024 * 1024,
          totalBytes: 4 * 1024 * 1024,
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('download-progress-banner'), findsOneWidget);
      expect(find.text('浮光'), findsOneWidget);
      expect(find.text('无损 · FLAC'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('2.0 MB / 4.0 MB'), findsOneWidget);

      await tester.tap(keyed('download-cancel'));
      await tester.pump();
      expect(token.isCancelled, isTrue);
    },
  );

  testWidgets(
    'TrackRow orders more, play-next, heart left-to-right on desktop and mobile',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.commentNew => ok({
            'data': {'comments': <Json>[]},
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(tester, backend, size: const Size(1180, 760));
      final trackId = fixtureTracks.first.id;
      final moreRect = tester.getRect(keyed('more-$trackId'));
      final nextRect = tester.getRect(keyed('play-next-$trackId'));
      final heartRect = tester.getRect(keyed('heart-$trackId'));
      expect(moreRect.center.dx, lessThan(nextRect.center.dx));
      expect(nextRect.center.dx, lessThan(heartRect.center.dx));
      expect(keyed('comments-$trackId'), findsNothing);

      // Mobile narrow viewport still shows all three in the same order.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      final mobileMore = tester.getRect(keyed('more-$trackId'));
      final mobileNext = tester.getRect(keyed('play-next-$trackId'));
      final mobileHeart = tester.getRect(keyed('heart-$trackId'));
      expect(mobileMore.center.dx, lessThan(mobileNext.center.dx));
      expect(mobileNext.center.dx, lessThan(mobileHeart.center.dx));

      // Three-dots opens songTools with 歌曲评论.
      await tapKey(tester, 'more-$trackId');
      expect(keyed('tool-comments'), findsOneWidget);
      await tapKey(tester, 'tool-comments');
      expect(find.text('歌曲评论'), findsOneWidget);
    },
  );

  testWidgets(
    'collected playlist owned by another user supports unsubscribe via playlist menu',
    (tester) async {
      final calls = <(NeteaseEndpoint, Json)>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add((endpoint, args));
          return switch (endpoint) {
            NeteaseEndpoint.loginStatus => login(viewer),
            NeteaseEndpoint.likelist => ok({'ids': <int>[]}),
            NeteaseEndpoint.userPlaylist => ok({
              'playlist': [
                {
                  'id': 88,
                  'name': '好友收藏歌单',
                  'userId': 22,
                  'creator': peer,
                  'trackCount': 1,
                  'subscribed': true,
                },
              ],
            }),
            NeteaseEndpoint.playlistDetail => ok({
              'playlist': {
                'id': 88,
                'name': '好友收藏歌单',
                'userId': 22,
                'creator': peer,
                'trackCount': 1,
                'subscribed': true,
                'tracks': [fixtureRecords.first],
              },
            }),
            NeteaseEndpoint.playlistSubscribe => ok({'code': 200}),
            _ => fixtureDiscovery(endpoint, args),
          };
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      var backed = false;
      const collected = SocialPlaylist(
        '88',
        '好友收藏歌单',
        null,
        1,
        owner: '22',
        ownerName: '北岸',
        subscribed: true,
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: SocialPlaylistPage(
            studio: studio,
            playlist: collected,
            onBack: () => backed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'playlist-more');
      expect(keyed('playlist-unsubscribe'), findsOneWidget);
      await tapKey(tester, 'playlist-unsubscribe');
      await tester.tap(find.text('取消收藏'));
      await tester.pumpAndSettle();

      expect(
        calls.any(
          (c) =>
              c.$1 == NeteaseEndpoint.playlistSubscribe &&
              c.$2['id'] == '88' &&
              c.$2['t'] == 2,
        ),
        isTrue,
      );
      expect(backed, isTrue);
    },
  );

  testWidgets(
    'LocalMusicLibrary.deleteTrack removes from index & playlists without deleting source file and UI deletes via more menu',
    (tester) async {
      late Directory root;
      late File externalFile;
      late LocalMusicLibrary library;
      late LocalTrack imported;
      late LocalPlaylist list;
      late StudioController studio;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('aonia-local-del-');
        externalFile = File.fromUri(root.uri.resolve('keep_me.wav'))
          ..writeAsBytesSync(List<int>.filled(64, 7));
        library = LocalMusicLibrary(
          Directory.fromUri(root.uri.resolve('lib/')),
        );
        imported = await library.importFile(
          externalFile,
          title: '雾海',
          artist: '林间',
          album: '夏末',
        );
        list = await library.createPlaylist('本地收藏');
        await library.addToPlaylist(list.pid, imported.id);

        final backend = _ProfileLocalStudio(
          root,
          library,
          (ep, args) async => fixtureDiscovery(ep, args),
        );
        studio = StudioController(backend);
        await studio.initialize();
      });
      addTearDown(() async {
        studio.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (root.existsSync()) {
          try {
            await root.delete(recursive: true);
          } catch (_) {}
        }
      });

      Future<void> waitUntil(bool Function() ready) async {
        for (var i = 0; i < 100 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 250));
      }

      await tester.pumpWidget(
        CupertinoApp(
          home: LocalMusicPage(studio: studio, embedded: false),
        ),
      );
      await waitUntil(() => find.text('雾海').evaluate().isNotEmpty);
      expect(find.text('雾海'), findsOneWidget);

      await tester.tap(keyed('more-${imported.id}'));
      await tester.pumpAndSettle();
      expect(find.text('从本地音乐删除'), findsOneWidget);
      await tester.tap(find.text('从本地音乐删除'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('feature-confirm'));
      await tester.pump();
      await waitUntil(
        () => find.text('导入音频文件或扫描音乐文件夹').evaluate().isNotEmpty,
      );
      expect(find.text('雾海'), findsNothing);

      final remainingTracks = await tester.runAsync(() => library.tracks());
      final remainingInPlaylist = await tester.runAsync(
        () => library.playlistTracks(list.pid),
      );
      expect(remainingTracks, isEmpty);
      expect(remainingInPlaylist, isEmpty);
      // External original file on disk is untouched.
      expect(externalFile.existsSync(), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  test(
    'downloadDirectory persists and downloadSong saves directly with unique names',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-dldir-test-');
      addTearDown(() async {
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final memDir = Directory.fromUri(root.uri.resolve('mem/'));
      final dlDir = Directory.fromUri(root.uri.resolve('downloads/'));
      final memory = PlaybackMemory(memDir);

      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.songDownloadUrlV1) {
            return ok({
              'data': {
                'code': 200,
                'url': 'https://m8.music.126.net/save.mp3',
                'level': 'exhigh',
                'type': 'mp3',
                'size': 128,
              },
            });
          }
          return fixtureDiscovery(endpoint, args);
        };
      final studio = StudioController(backend, memory: memory);
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.setDownloadDirectory(dlDir.path);
      expect(studio.downloadDirectory, dlDir.path);

      // Persisted across PlaybackMemory reload.
      final savedState = await memory.read();
      expect(savedState?.downloadDirectory, dlDir.path);

      // downloadSong saves directly into studio.downloadDirectory without save dialog,
      // and auto-disambiguates duplicate filenames on second download.
      http.Client makeClient() => MockClient.streaming((request, body) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(List<int>.filled(128, 9)),
          200,
          contentLength: 128,
        );
      });
      await downloadSong(
        studio,
        fixtureTracks.first,
        level: 'exhigh',
        httpClient: makeClient(),
        clearOnDismiss: false,
      );
      await downloadSong(
        studio,
        fixtureTracks.first,
        level: 'exhigh',
        httpClient: makeClient(),
        clearOnDismiss: false,
      );
      final files = dlDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.mp3'))
          .toList();
      expect(files, hasLength(2));
    },
  );

  testWidgets(
    'AppearancePage renders download directory controls and clears selection',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final studio = StudioController(TestStudio());
        addTearDown(studio.dispose);
        await studio.initialize();
        const customPath = r'D:\Music\AoniaDownloads';
        await studio.setDownloadDirectory(customPath);

        final appearance = Appearance();
        await tester.pumpWidget(
          AppearanceScope(
            appearance: appearance,
            child: CupertinoApp(home: AppearancePage(studio: studio)),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          keyed('settings-download-dir'),
          200,
          scrollable: find
              .descendant(
                of: keyed('settings-scroll'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text(customPath), findsOneWidget);
        expect(keyed('settings-pick-download-dir'), findsOneWidget);
        expect(keyed('settings-clear-download-dir'), findsOneWidget);

        await tapKey(tester, 'settings-clear-download-dir');
        expect(studio.downloadDirectory, isNull);
        expect(keyed('settings-clear-download-dir'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test(
    'LocalMusicLibrary imports Stream<Uint8List> cleanly, parses filename artist, writes/reads FLAC & MP3 tags, and enriches missing metadata online',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-meta-fix-');
      addTearDown(() async {
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      // 1. Minimal valid JPEG cover + minimal valid FLAC & MP3 files.
      final fakeJpeg = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
        0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0xFF, 0xD9,
      ]);
      // Build a minimal valid FLAC container (fLaC + 34-byte STREAMINFO + dummy frame).
      final streamInfo = Uint8List(34)
        ..[0] = 0x10 // min block size 4096
        ..[2] = 0x10 // max block size 4096
        ..[10] = 0x0A // 44100 Hz sample rate (0x0AC440 >> 4)
        ..[11] = 0xC4
        ..[12] = 0x42 // 2 channels, 16 bps
        ..[13] = 0xF0
        ..[17] = 0x80; // non-zero total samples
      final flacBytes = Uint8List.fromList([
        ...'fLaC'.codeUnits,
        0x80, 0x00, 0x00, 34, // last block, STREAMINFO, len=34
        ...streamInfo,
        0xFF, 0xF8, 0x69, 0x0C, 0x00, 0x00,
      ]);
      final flacFile = File.fromUri(root.uri.resolve('tagged.flac'))
        ..writeAsBytesSync(flacBytes);
      final wroteFlac = await writeAudioTags(
        flacFile,
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        lyrics: '[00:01.00]故事的小黄花',
        coverBytes: fakeJpeg,
      );
      expect(wroteFlac, isTrue);
      final flacTags = await tagsFromFile(flacFile, withCover: true);
      expect(flacTags.title, '晴天');
      expect(flacTags.artist, '周杰伦');
      expect(flacTags.album, '叶惠美');
      expect(flacTags.lyrics, contains('故事的小黄花'));
      expect(flacTags.cover, isNotNull);

      // Untagged MP3 write & read roundtrip (title, artist, album, lyrics, cover).
      final mp3File = File.fromUri(root.uri.resolve('untagged.mp3'))
        ..writeAsBytesSync([0xFF, 0xFB, 0x90, 0x64, ...List<int>.filled(413, 0)]);
      final wroteMp3 = await writeAudioTags(
        mp3File,
        title: '夜曲',
        artist: '周杰伦',
        album: '十一月的萧邦',
        lyrics: '[00:02.00]一群嗜血的蚂蚁',
        coverBytes: fakeJpeg,
      );
      expect(wroteMp3, isTrue);
      final mp3Tags = await tagsFromFile(mp3File, withCover: true);
      expect(mp3Tags.title, '夜曲');
      expect(mp3Tags.artist, '周杰伦');
      expect(mp3Tags.album, '十一月的萧邦');
      expect(mp3Tags.lyrics, contains('一群嗜血的蚂蚁'));
      expect(mp3Tags.cover, isNotNull);

      // 2. Regression for XFile.openRead() returning Stream<Uint8List> (previously threw TypeError in pipe()).
      final library = LocalMusicLibrary(
        Directory.fromUri(root.uri.resolve('music/')),
      );
      final uint8Import = AudioImport(
        'Call your name _Gv_ - 澤野弘之 _ R!N_Gemie.flac',
        () => Stream<Uint8List>.value(flacBytes),
      );
      final importRes = await library.importAudioFiles([uint8Import]);
      expect(importRes.added, 1);
      expect(importRes.failed, 0);

      final importedTrack = (await library.tracks()).single;
      // Filename fallback extracted clean title + artist even before online matching.
      expect(importedTrack.title, 'Call your name _Gv_');
      expect(importedTrack.artist, '澤野弘之 / R!N_Gemie');

      // 3. Online NetEase metadata enrichment populates cover, artist, album, and lyrics.
      final artClient = MockClient(
        (request) async => http.Response.bytes(fakeJpeg, 200),
      );
      final backend = _ProfileLocalStudio(
        root,
        library,
        (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.cloudsearch => ok({
            'result': {
              'songs': [
                {
                  'id': 515269424,
                  'name': 'Call your name <Gv>',
                  'dt': 259720,
                  'ar': [
                    {'id': 1, 'name': '澤野弘之'},
                    {'id': 2, 'name': 'Gemie'},
                  ],
                  'al': {
                    'name': '进击的巨人 OST',
                    'picUrl': 'https://p3.music.126.net/demo/cover.jpg',
                  },
                },
              ],
            },
          }),
          NeteaseEndpoint.lyricNew => ok({
            'lrc': {'lyric': '[00:10.00]She lost her brother a month ago'},
            'tlyric': {'lyric': '[00:10.00]一个月前她失去了哥哥'},
          }),
          _ => fixtureDiscovery(endpoint, args),
        },
        albumArt: AlbumArtCache(root, client: artClient),
      );
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      final matchedCount = await studio.enrichMissingLocalTracks();
      expect(matchedCount, 1);

      final enriched = (await library.track(importedTrack.id))!;
      expect(enriched.artist, contains('澤野弘之'));
      expect(enriched.album, '进击的巨人 OST');
      expect(enriched.hasCover, isTrue);
      expect(await enriched.artwork(), isNotNull);
      expect(enriched.lyrics, contains('She lost her brother'));
      expect(enriched.lyrics, contains('一个月前她失去了哥哥'));
    },
  );

  testWidgets(
    'AppearancePage places custom RGB theme color inside Display & Theme right below preset swatches',
    (tester) async {
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.initialize();
      final appearance = Appearance();
      addTearDown(appearance.dispose);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(home: AppearancePage(studio: studio)),
        ),
      );
      await tester.pumpAndSettle();

      final swatchY = tester.getBottomLeft(keyed('tint-rose')).dy;
      final rgbY = tester.getTopLeft(keyed('theme-rgb')).dy;
      final glassY = tester.getTopLeft(find.text('玻璃浓度')).dy;
      expect(rgbY, greaterThan(swatchY));
      expect(rgbY, lessThan(glassY));
    },
  );

  testWidgets(
    'Together syncs playCommand & queue via syncPlaylistGet, restores elapsed progress on reconnect, and displays live duration in PlayerSheet and TogetherPage',
    (tester) async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final roomCreatedMs = nowMs - 185 * 1000; // 3m05s ago
      final cmdSentMs = nowMs - 15000; // PLAY sent 15s ago at 20s -> live pos ~35s
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(peer),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': {
              'inRoom': true,
              'status': 'CONNECTED',
              'anotherDeviceInfo': {'antherUserId': 10, 'osType': 'iphone'},
              'roomInfo': {
                'roomId': 'room-sync-1',
                'creatorId': 10,
                'roomCreateTime': roomCreatedMs,
                'roomUsers': [viewer, peer],
              },
            },
          }),
          NeteaseEndpoint.listentogetherHeatbeat => ok({
            'data': {'result': true, 'timeSpan': 30, 'time': nowMs},
          }),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({
            'data': {
              'playCommand': {
                'userId': 10,
                'commandType': 'PLAY',
                'formerSongId': '-1',
                'targetSongId': '102',
                'progress': 20000,
                'playStatus': 'PLAY',
                'clientSeq': 7,
                'serverSeq': cmdSentMs,
              },
              'playlist': {
                'displayList': {
                  'changed': true,
                  'result': ['101', '102', '103'],
                },
                'version': [
                  {'userId': 10, 'version': 4},
                ],
              },
            },
          }),
          NeteaseEndpoint.songDetail => ok({'songs': fixtureRecords}),
          _ => fixtureDiscovery(endpoint, args),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.together.setEnabled(true);

      // Queue, track, live elapsed progress (~35s), and monotonic clientSeq (>7) all synced.
      expect(
        studio.queue.map((t) => t.remoteId).toList(),
        ['101', '102', '103'],
      );
      expect(studio.current?.remoteId, '102');
      expect(studio.playing, isTrue);
      expect(studio.timeline.value.position.inMilliseconds, closeTo(35000, 2500));
      expect(studio.together.sequence, greaterThan(7));
      expect(studio.together.sessionDuration.inSeconds, greaterThanOrEqualTo(180));
      expect(formatTogetherClock(const Duration(minutes: 3, seconds: 5)), '03:05');
      expect(
        formatTogetherSummary(const Duration(hours: 1, minutes: 12)),
        '1 小时 12 分钟',
      );

      // PlayerSheet shows live Together pill in header.
      await tester.pumpWidget(
        CupertinoApp(home: PlayerSheet(studio: studio)),
      );
      await tester.pump();
      expect(keyed('sheet-together-pill'), findsOneWidget);

      // TogetherPage displays live session duration, total duration, synced queue count, and resync button.
      await tester.pumpWidget(
        CupertinoApp(home: TogetherPage(studio)),
      );
      await tester.pump();
      expect(keyed('together-session-duration'), findsOneWidget);
      expect(keyed('together-total-duration'), findsOneWidget);
      expect(keyed('together-queue-count'), findsOneWidget);
      expect(keyed('together-resync'), findsOneWidget);
      expect(find.text('3 首'), findsOneWidget);
      expect(find.text('iPhone'), findsOneWidget);

      // Tear down timers cleanly before FakeAsync ends.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('Moment detail page omits docked mini-player even while playing', (
    tester,
  ) async {
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async => switch (endpoint) {
        NeteaseEndpoint.loginStatus => login(viewer),
        NeteaseEndpoint.commentEvent => ok({'comments': [], 'more': false}),
        _ => ok({}),
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.initialize();
    final track = StudioTrack.fromCloud(fixtureRecords.first)!;
    await studio.play(track, [track]);
    final post = SocialPost.parse({
      'id': 8801,
      'eventTime': 1796800000000,
      'user': viewer,
      'json': '{"msg":"动态测试内容"}',
      'info': {'commentThread': {'id': 'A_EV_2_8801_10', 'commentCount': 0, 'likedCount': 3}},
    })!;

    await tester.pumpWidget(
      CupertinoApp(
        home: PostRow(post, studio: studio),
      ),
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'post-detail-8801');
    expect(find.text('动态详情'), findsOneWidget);
    expect(keyed('detail-miniplayer'), findsNothing);
    expect(keyed('mini-glass'), findsNothing);
  });

  testWidgets(
    'Private messages parse and render shared playlists, songs, albums, MVs, and Listen Together invite cards',
    (tester) async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final inviteUrl =
          'https://st.music.163.com/listen-together/share/?roomId=room_live_9&inviterId=21&songId=101';
      final doubleEncodedGeneral =
          '{"type":23,"msg":"邀请你一起听歌","generalMsg":{"title":"一起听歌吧","subTitle":"来自好友","nativeUrl":"orpheus://open?url1=https%253A%252F%252Fst.music.163.com%252Flisten-together%252Fshare%252F%253FroomId%253Droom_enc_7%2526inviterId%253D21"}}';
      final generalPlaylist =
          '{"type":23,"msg":"","generalMsg":{"title":"夜、歌单循环和你","subTitle":"by FerKim","nativeUrl":"orpheus://open?url1=orpheus%3A%2F%2Fplaylist%2F18562319812%3Ftype%3D300"}}';

      expect(messagePreview('{"msg":"邀请你一起听歌 $inviteUrl","type":6}'), '[一起听邀请]');
      expect(messagePreview(doubleEncodedGeneral), '[一起听邀请]');

      final parsedEnc = SocialMessage.parse({
        'id': 9001,
        'fromUser': peer,
        'time': nowMs,
        'msg': doubleEncodedGeneral,
      });
      expect(parsedEnc?.invite?.roomId, 'room_enc_7');
      expect(parsedEnc?.invite?.inviterId, '21');

      final parsedGenPl = SocialMessage.parse({
        'id': 9002,
        'fromUser': peer,
        'time': nowMs,
        'msg': generalPlaylist,
      });
      expect(parsedGenPl?.playlist?.id, '18562319812');
      expect(parsedGenPl?.playlist?.name, '夜、歌单循环和你');

      var acceptedRoom = '';
      var inRoom = false;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.msgPrivateHistory => ok({
            'msgs': [
              {
                'id': 701,
                'fromUser': peer,
                'time': nowMs,
                'msg': '{"type":6,"msg":"邀请你一起听歌 $inviteUrl"}',
              },
              {
                'id': 702,
                'fromUser': peer,
                'time': nowMs - 1000,
                'msg':
                    '{"type":4,"msg":"分享歌单「我的歌单」","playlist":{"id":5501,"name":"我的歌单","trackCount":12,"creator":{"nickname":"朋友"}}}',
              },
              {
                'id': 703,
                'fromUser': peer,
                'time': nowMs - 2000,
                'msg':
                    '{"type":1,"msg":"这首不错","song":{"id":101,"name":"晴天","artists":[{"name":"周杰伦"}],"album":{"name":"叶惠美"},"duration":269000}}',
              },
              {
                'id': 704,
                'fromUser': peer,
                'time': nowMs - 3000,
                'msg':
                    '{"type":2,"msg":"新专发布","album":{"id":413544338,"name":"遥寄","artist":{"name":"花粥"}}}',
              },
              {
                'id': 705,
                'fromUser': peer,
                'time': nowMs - 4000,
                'msg':
                    '{"type":7,"msg":"","mv":{"id":34823085,"name":"官方MV","artistName":"歌手A"}}',
              },
            ],
            'more': false,
          }),
          NeteaseEndpoint.listentogetherRoomCheck => ok({
            'data': {'joinable': true, 'status': 'AVAILABLE'},
          }),
          NeteaseEndpoint.listentogetherAccept => () {
            acceptedRoom = '${args['roomId']}';
            inRoom = true;
            return ok({
              'data': {
                'roomInfo': {
                  'roomId': acceptedRoom,
                  'creatorId': 21,
                  'roomUsers': [peer, viewer],
                },
                'status': 'CONNECTED',
              },
            });
          }(),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': inRoom
                ? {
                    'inRoom': true,
                    'status': 'CONNECTED',
                    'roomInfo': {
                      'roomId': acceptedRoom,
                      'creatorId': 21,
                      'roomUsers': [peer, viewer],
                    },
                  }
                : {'inRoom': false},
          }),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({'data': {}}),
          NeteaseEndpoint.playlistDetail => ok({
            'playlist': {
              'id': 5501,
              'name': '我的歌单',
              'trackCount': 1,
              'tracks': [fixtureRecords.first],
            },
          }),
          _ => ok({}),
        };

      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(
          home: ConversationPage(
            studio: studio,
            peer: SocialUser.parse(peer)!,
            viewer: SocialUser.parse(viewer),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(keyed('conversation-invite-together'), findsOneWidget);
      expect(keyed('message-invite-701'), findsOneWidget);
      expect(keyed('message-playlist-702'), findsOneWidget);
      expect(keyed('message-song-703'), findsOneWidget);
      expect(keyed('message-album-704'), findsOneWidget);
      expect(keyed('message-mv-705'), findsOneWidget);
      // Raw invite URL must never be shown as raw text.
      expect(find.textContaining('st.music.163.com'), findsNothing);

      // Tapping join-invite joins the room directly!
      await tapKey(tester, 'join-invite-room_live_9');
      expect(acceptedRoom, 'room_live_9');
      expect(studio.together.room?.id, 'room_live_9');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Together inviteFriend sends invite and receiver detects & accepts via TogetherInviteBanner',
    (tester) async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      String? sentMsg;
      var inRoom = false;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': inRoom
                ? {
                    'inRoom': true,
                    'status': 'CONNECTED',
                    'roomInfo': {
                      'roomId': 'room_inv_42',
                      'creatorId': 21,
                      'roomUsers': [peer, viewer],
                    },
                  }
                : {'inRoom': false},
          }),
          NeteaseEndpoint.msgPrivate => ok({
            'msgs': [
              {
                'fromUser': peer,
                'toUser': viewer,
                'lastMsgTime': nowMs,
                'newMsgCount': 1,
                'lastMsg':
                    '{"type":6,"msg":"邀请你一起听歌 https://st.music.163.com/listen-together/share/?roomId=room_inv_42&inviterId=21"}',
              },
            ],
            'more': false,
          }),
          NeteaseEndpoint.listentogetherRoomCheck => ok({
            'data': {'joinable': true, 'status': 'AVAILABLE'},
          }),
          NeteaseEndpoint.listentogetherRoomCreate => ok({
            'data': {
              'roomInfo': {
                'roomId': 'room_created_88',
                'creatorId': 10,
                'roomUsers': [viewer],
              },
            },
          }),
          NeteaseEndpoint.sendText => () {
            sentMsg = '${args['msg']}';
            return ok({});
          }(),
          NeteaseEndpoint.listentogetherAccept => () {
            inRoom = true;
            return ok({
              'data': {
                'roomInfo': {
                  'roomId': 'room_inv_42',
                  'creatorId': 21,
                  'roomUsers': [peer, viewer],
                },
                'status': 'CONNECTED',
              },
            });
          }(),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({'data': {}}),
          _ => ok({}),
        };

      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.together.setEnabled(true);
      await studio.together.checkIncomingInvites();

      expect(studio.together.incomingInvite?.invite.roomId, 'room_inv_42');

      await tester.pumpWidget(
        CupertinoApp(
          home: TogetherInviteBanner(studio: studio, openOnAccept: false),
        ),
      );
      await tester.pump();
      expect(keyed('together-invite-banner'), findsOneWidget);
      await tapKey(tester, 'together-accept-invite');
      expect(studio.together.room?.id, 'room_inv_42');
      expect(studio.together.incomingInvite, isNull);

      // Also verify inviteFriend sends the official share link.
      final uri = await studio.together.inviteFriend(SocialUser.parse(peer)!);
      expect(uri.host, 'st.music.163.com');
      expect(sentMsg, contains('roomId=room_inv_42'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  test(
    'Together auto-skips VIP/unavailable track, recovers from slow transient load without pausing partner, and guards local playNext',
    () async {
      final commands = <Json>[];
      var failTrack101Once = false;
      var vipBlocked101 = true;
      final backend = _VipAndSlowTestStudio(
        playHook: (track) async {
          if (track.remoteId == '101' && failTrack101Once) {
            failTrack101Once = false;
            throw const StudioError('网络超时');
          }
          if (track.remoteId == '101' && vipBlocked101) {
            throw const UnavailableTrack();
          }
        },
        handler: (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(peer),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': {
              'inRoom': true,
              'status': 'CONNECTED',
              'roomInfo': {
                'roomId': 'room_vip_test',
                'creatorId': 10,
                'roomUsers': [viewer, peer],
              },
            },
          }),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({
            'data': {
              'playlist': {
                'displayList': {
                  'result': [101, 102, 103],
                },
                'version': [
                  {'userId': 10, 'version': 1},
                ],
              },
              'playCommand': {
                'userId': 10,
                'targetSongId': 101,
                'playStatus': 'PLAY',
                'progress': 3000,
                'clientSeq': 1,
                'serverSeq': DateTime.now().millisecondsSinceEpoch,
              },
            },
          }),
          NeteaseEndpoint.songDetail => ok({'songs': fixtureRecords}),
          NeteaseEndpoint.listentogetherPlayCommand => () {
            commands.add(args);
            return ok({});
          }(),
          _ => ok({}),
        },
      );
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      // 1. Track 101 is VIP/unavailable -> Together automatically skips to 102 and pushes GOTO 102 PLAY!
      await studio.together.setEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(studio.current?.remoteId, '102');
      expect(studio.playing, isTrue);
      expect(
        commands.any(
          (cmd) => cmd['targetSongId'] == '102' && cmd['playStatus'] == 'PLAY',
        ),
        isTrue,
      );

      // 2. Local music playNext / play is cleanly guarded while inside Together room.
      const localSong = StudioTrack(
        id: 'local:demo-1',
        title: '本地歌曲',
        artist: '本地作者',
        album: '',
        duration: Duration(minutes: 3),
      );
      final queueBefore = studio.queue.map((t) => t.id).toList();
      await studio.playNext(localSong);
      expect(studio.queue.map((t) => t.id).toList(), queueBefore);
      expect(studio.notice, contains('一起听房间'));

      // 3. Transient slow-network load error does NOT pause the partner and recovers on retry!
      commands.clear();
      vipBlocked101 = false;
      failTrack101Once = true;
      await studio.together.resyncNow();
      expect(
        commands.any((cmd) => cmd['playStatus'] == 'PAUSE'),
        isFalse,
        reason: 'Transient load failure must never push a spurious PAUSE',
      );
      await studio.together.resyncNow();
      expect(studio.current?.remoteId, '101');
      expect(studio.playing, isTrue);
    },
  );

  testWidgets(
    'Narrow sidebar SearchControl keeps breathing room between label and search icon',
    (tester) async {
      await tester.pumpWidget(
        const CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 112,
              child: SearchControl(
                id: 'narrow-sidebar-search',
                compact: true,
                collapsedLabel: '我的歌单',
                hint: '筛选歌单',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final labelRect = tester.getRect(find.text('我的歌单'));
      final iconRect = tester.getRect(keyed('narrow-sidebar-search-open'));
      expect(iconRect.left - labelRect.right, greaterThanOrEqualTo(6));
    },
  );

  testWidgets(
    'LocalMusicPage uses playlist-style header controls and supports batch select, favorite, and delete',
    (tester) async {
      late Directory root;
      late LocalMusicLibrary library;
      late StudioController studio;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('aonia-local-batch-');
        library = LocalMusicLibrary(
          Directory.fromUri(root.uri.resolve('lib/')),
        );
        final f1 = File.fromUri(root.uri.resolve('第一首 - 歌手甲.wav'));
        final f2 = File.fromUri(root.uri.resolve('第二首 - 歌手乙.wav'));
        await f1.writeAsBytes(List<int>.filled(64, 1));
        await f2.writeAsBytes(List<int>.filled(64, 2));
        await library.importAudioFiles([
          AudioImport('第一首 - 歌手甲.wav', f1.openRead, originalFile: f1),
          AudioImport('第二首 - 歌手乙.wav', f2.openRead, originalFile: f2),
        ]);
        final backend = _ProfileLocalStudio(root, library, (ep, args) async {
          if (ep == NeteaseEndpoint.loginStatus) return login(viewer);
          return ok({});
        });
        studio = StudioController(backend);
        await studio.initialize();
        await library.tracks();
      });
      addTearDown(() async {
        studio.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (await root.exists()) {
          try {
            await root.delete(recursive: true);
          } catch (_) {}
        }
      });

      Future<void> waitUntil(bool Function() ready) async {
        for (var i = 0; i < 80 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 250));
      }

      await tester.pumpWidget(
        CupertinoApp(home: LocalMusicPage(studio: studio, embedded: false)),
      );
      await waitUntil(() => find.text('第一首').evaluate().isNotEmpty);

      // Playlist-style header buttons: circular play + more menu (no cluttered pill bar).
      expect(keyed('local-play'), findsOneWidget);
      expect(keyed('local-more'), findsOneWidget);
      expect(keyed('local-batch-toggle'), findsOneWidget);

      // Enter batch mode, select all, batch favorite, then batch delete.
      await tester.tap(keyed('local-batch-toggle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(keyed('local-batch-select-all'), findsOneWidget);
      await tester.tap(keyed('local-batch-select-all'));
      await tester.pump();
      expect(find.text('已选 2'), findsOneWidget);

      await tester.tap(keyed('local-batch-like'));
      await waitUntil(() => find.text('已喜欢 2 首歌曲').evaluate().isNotEmpty);
      expect(studio.localFavoriteIds.length, 2);

      // Re-enter batch mode and batch delete both tracks.
      await tester.tap(keyed('local-batch-toggle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(keyed('local-batch-select-all'));
      await tester.pump();
      await tester.tap(keyed('local-batch-delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(keyed('feature-confirm'));
      await tester.pump();
      await waitUntil(
        () =>
            find.text('已从本地音乐移除 2 首歌曲').evaluate().isNotEmpty &&
            find.text('导入音频文件或扫描音乐文件夹').evaluate().isNotEmpty,
      );
      final remaining = await tester.runAsync(library.tracks);
      expect(remaining, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Mobile settings supports choosing custom download directory and formats SAF URIs cleanly',
    (tester) async {
      expect(
        formatDownloadDirectoryLabel(
          'content://com.android.externalstorage.documents/tree/primary%3AMusic%2FAonia',
        ),
        '内部存储/Music/Aonia',
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.setDownloadDirectory(
        'content://com.android.externalstorage.documents/tree/primary%3AMusic%2FAonia',
      );

      final appearance = Appearance();
      addTearDown(appearance.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: AppearanceScope(
            appearance: appearance,
            child: AppearancePage(studio: studio),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: find.byType(AppearancePage),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        keyed('settings-pick-download-dir'),
        300,
        scrollable: scrollable,
      );
      expect(keyed('settings-pick-download-dir'), findsOneWidget);
      expect(keyed('settings-clear-download-dir'), findsOneWidget);
      expect(find.text('内部存储/Music/Aonia'), findsOneWidget);
    },
  );

  testWidgets(
    'RecognitionPage switches to microphone/humming mode, pauses playback, and calls captureMic',
    (tester) async {
      const channel = MethodChannel('aonia/recognition');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        if (call.method == 'captureMic') return 'QUJDRA==';
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.audioMatch) {
            return ok({
              'data': {
                'result': [
                  {'song': fixtureRecords.first},
                ],
              },
            });
          }
          return ok({});
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      expect(studio.playing, isTrue);

      await tester.pumpWidget(CupertinoApp(home: RecognitionPage(studio)));
      await tester.tap(find.text('麦克风 / 哼唱'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('recognize-start'));
      await tester.pumpAndSettle();

      expect(methods, contains('captureMic'));
      expect(methods, isNot(contains('capture')));
      expect(studio.playing, isFalse);
      expect(keyed('track-cloud:101'), findsOneWidget);
    },
  );

  test(
    'Together blocks Cloud Disk tracks from playing, queueing next, or syncing and skips them automatically',
    () async {
      final uploaded = StudioTrack.fromCloudUpload({
        'songId': 2737816255,
        'songName': '最长的电影',
        'artist': '周杰伦',
        'simpleSong': {'id': 2737816255, 'name': '最长的电影', 't': 1, 'dt': 235000},
      })!;
      final playlistCloudDisk = StudioTrack.fromCloud({
        'id': 2737706481,
        'name': '最伟大的作品',
        't': 1,
        'pc': {'sn': '最伟大的作品', 'uid': 10},
        'dt': 244000,
      })!;
      final roundtripped = StudioTrack.fromCloud(uploaded.toRecord())!;
      expect(uploaded.isCloudDisk, isTrue);
      expect(uploaded.canSyncTogether, isFalse);
      expect(playlistCloudDisk.isCloudDisk, isTrue);
      expect(playlistCloudDisk.canSyncTogether, isFalse);
      expect(roundtripped.isCloudDisk, isTrue);
      expect(fixtureTracks.first.isCloudDisk, isFalse);
      expect(fixtureTracks.first.canSyncTogether, isTrue);

      final syncedLists = <String>[];
      final playedIds = <String>[];
      final backend = _VipAndSlowTestStudio(
        playHook: (track) async {
          playedIds.add(track.remoteId);
        },
        handler: (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': {
              'inRoom': true,
              'status': 'CONNECTED',
              'roomInfo': {
                'roomId': 'room-cloud-guard',
                'creatorId': 10,
                'roomUsers': [
                  {'user': viewer},
                  {'user': peer},
                ],
              },
            },
          }),
          NeteaseEndpoint.listentogetherSyncListCommand => () {
            syncedLists.add('${args['displayList']}');
            return ok({'data': {}});
          }(),
          NeteaseEndpoint.listentogetherPlayCommand => ok({'data': {}}),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({'data': {}}),
          NeteaseEndpoint.listentogetherRoomCheck => ok({'data': {}}),
          _ => ok({}),
        },
      );

      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();

      // Start playing a Cloud Disk song BEFORE joining Together -> joining pauses it!
      await studio.play(uploaded, [uploaded, fixtureTracks[0], fixtureTracks[1]]);
      expect(studio.playing, isTrue);
      await studio.together.setEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(studio.together.room?.id, 'room-cloud-guard');
      expect(studio.playing, isFalse);

      // Trying to resume the Cloud Disk song or play/toggle/playNext another Cloud Disk song is blocked!
      playedIds.clear();
      await studio.togglePlayback();
      expect(studio.playing, isFalse);
      await studio.play(playlistCloudDisk, [playlistCloudDisk]);
      expect(studio.notice, contains('云盘歌曲'));
      await studio.toggle(playlistCloudDisk, [playlistCloudDisk]);
      await studio.playNext(playlistCloudDisk);
      expect(studio.notice, contains('云盘歌曲'));
      await studio.playInsertedNext(playlistCloudDisk);
      expect(playedIds, isEmpty);

      // Playing a normal online track works and never syncs Cloud Disk IDs to the room queue.
      await studio.play(fixtureTracks[0], [
        fixtureTracks[0],
        playlistCloudDisk,
        fixtureTracks[2],
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(studio.current?.id, fixtureTracks[0].id);
      expect(studio.playing, isTrue);
      expect(syncedLists, isNotEmpty);
      expect(syncedLists.last, isNot(contains(playlistCloudDisk.remoteId)));
      expect(syncedLists.last, contains(fixtureTracks[0].remoteId));
      expect(syncedLists.last, contains(fixtureTracks[2].remoteId));

      // Skipping forward in a mixed queue jumps straight past the Cloud Disk song to fixtureTracks[2].
      await studio.skip(1);
      expect(studio.current?.id, fixtureTracks[2].id);
      expect(playedIds, isNot(contains(playlistCloudDisk.remoteId)));

      // Remote room command referencing a Cloud Disk track is rejected without playing it.
      final res = await studio.applyRoomPlayback(
        playlistCloudDisk,
        true,
        () => Duration.zero,
        () => true,
      );
      expect(res, RoomPlaybackResult.unavailable);
      expect(playedIds, isNot(contains(playlistCloudDisk.remoteId)));
    },
  );

  testWidgets(
    'Incoming Listen Together invite sends native notification and pops up global dialog on any screen',
    (tester) async {
      const notifChannel = MethodChannel('aonia/notifications');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final notifCalls = <MethodCall>[];
      messenger.setMockMethodCallHandler(notifChannel, (call) async {
        notifCalls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(notifChannel, null));

      var acceptedRoom = false;
      var sendInviteInInbox = false;
      final inviteTime = DateTime.now().millisecondsSinceEpoch;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.listentogetherStatus => ok({
            'data': acceptedRoom
                ? {
                    'inRoom': true,
                    'status': 'CONNECTED',
                    'roomInfo': {
                      'roomId': 'room_global_88',
                      'creatorId': 21,
                      'roomUsers': [
                        {'user': viewer},
                        {'user': peer},
                      ],
                    },
                  }
                : {'inRoom': false},
          }),
          NeteaseEndpoint.msgPrivate => ok({
            'msgs': sendInviteInInbox
                ? [
                    {
                      'fromUser': peer,
                      'toUser': viewer,
                      'lastMsgTime': inviteTime,
                      'newMsgCount': 1,
                      'lastMsg':
                          '{"type":6,"msg":"邀请你一起听歌 https://st.music.163.com/listen-together/share/?roomId=room_global_88&inviterId=21"}',
                    },
                  ]
                : [],
            'more': false,
          }),
          NeteaseEndpoint.listentogetherRoomCheck => ok({
            'data': {'joinable': true, 'status': 'AVAILABLE'},
          }),
          NeteaseEndpoint.listentogetherAccept => () {
            acceptedRoom = true;
            return ok({
              'data': {
                'inRoom': true,
                'status': 'CONNECTED',
                'roomInfo': {
                  'roomId': 'room_global_88',
                  'creatorId': 21,
                  'roomUsers': [
                    {'user': viewer},
                    {'user': peer},
                  ],
                },
              },
            });
          }(),
          NeteaseEndpoint.listentogetherSyncPlaylistGet => ok({'data': {}}),
          _ => fixtureDiscovery(endpoint, args),
        };
      await launch(
        tester,
        backend,
        size: const Size(1200, 820),
        isolateHome: false,
      );
      await tester.pumpAndSettle();

      // Open Settings page (a pushed route!) and enable Listen Together.
      await tapKey(tester, 'app-settings');
      expect(find.byType(AppearancePage), findsOneWidget);
      await tester.scrollUntilVisible(
        keyed('settings-together'),
        260,
        scrollable: find
            .descendant(
              of: keyed('settings-scroll'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: keyed('settings-together'),
          matching: find.byType(CupertinoSwitch),
        ),
      );
      await tester.pumpAndSettle();

      // Invite arrives from friend while user is still inside Settings!
      sendInviteInInbox = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // 1. OS notification channel fired with invite details.
      final sentNotif = notifCalls.where(
        (c) => c.method == 'notifyTogetherInvite',
      );
      expect(sentNotif, hasLength(1));
      expect((sentNotif.first.arguments as Map)['roomId'], 'room_global_88');
      expect((sentNotif.first.arguments as Map)['title'], '收到一起听邀请');

      // 2. Global in-app modal dialog (confirmFeature / FrostedSurface) popped up over Settings!
      expect(keyed('together-invite-dialog'), findsOneWidget);
      expect(find.byType(FrostedSurface), findsWidgets);
      expect(find.text('收到一起听邀请'), findsOneWidget);
      expect(find.text('加入一起听'), findsOneWidget);

      // 3. Accepting joins the room and cancels the OS notification.
      await tapKey(tester, 'feature-confirm');
      await tester.pumpAndSettle();
      expect(acceptedRoom, isTrue);
      expect(keyed('together-invite-dialog'), findsNothing);
      expect(
        notifCalls.any((c) => c.method == 'cancelTogetherInvite'),
        isTrue,
      );
    },
  );

  testWidgets(
    'FloatingChrome skips BackdropFilter while native window is moving to avoid drag ghosting',
    (tester) async {
      Widget buildChrome(bool moving) => CupertinoApp(
        home: SizedBox(
          width: 520,
          height: 220,
          child: FloatingChrome(
            idle: false,
            moving: moving,
            playing: true,
            previous: () {},
            toggle: () {},
            next: () {},
            dock: () {},
            close: () {},
            drag: () {},
            resize: () {},
            transport: const Rect.fromLTWH(160, 150, 162, 46),
            coverRight: 120,
            compact: false,
            amount: 1,
          ),
        ),
      );

      await tester.pumpWidget(buildChrome(false));
      expect(find.byType(BackdropFilter), findsOneWidget);

      await tester.pumpWidget(buildChrome(true));
      expect(find.byType(BackdropFilter), findsNothing);
      expect(keyed('float-transport-glass'), findsOneWidget);
    },
  );
}

class _VipAndSlowTestStudio extends TestStudio {
  _VipAndSlowTestStudio({
    required this.playHook,
    required Future<Json> Function(NeteaseEndpoint, Json) handler,
  }) {
    featureCall = handler;
  }

  final Future<void> Function(StudioTrack track) playHook;

  @override
  Future<void> play(StudioTrack track) async {
    await playHook(track);
    await super.play(track);
  }
}

class _ProfileLocalStudio extends NativeStudio {
  _ProfileLocalStudio(
    Directory root,
    LocalMusicLibrary library,
    this.handler, {
    super.albumArt,
  }) : super(
         root,
         TestAudio(),
         online: () => NeteaseMusic.local(library.directory),
         library: library,
       );
  final Future<Json> Function(NeteaseEndpoint, Json) handler;

  @override
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  }) => handler(endpoint, parameters);
}
