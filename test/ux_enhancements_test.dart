import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/song_download.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/download_widgets.dart';
import 'package:aonia/ui/local_music_page.dart';
import 'package:aonia/ui/record_widgets.dart' show TrackRow;
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:aonia/ui/song_comments.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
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
    'Playlist detail keeps the workspace mini player across a visit to song comments',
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
      expect(tester.getSize(keyed('mini-glass')), homeMini.size);
      await tapKey(tester, 'online-playlist-46');
      expect(find.text('歌单'), findsOneWidget);
      expect(keyed('track-cloud:103'), findsOneWidget);
      expect(keyed('detail-miniplayer'), findsOneWidget);
      final playlistMini = tester.getRect(keyed('mini-glass'));
      expect(playlistMini.size, homeMini.size);
      expect(playlistMini.left, homeMini.left);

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
      await tester.ensureVisible(keyed('local-import'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('local-import'));
      await tester.pumpAndSettle();
      expect(picked, 1);
      expect(find.text('单独导入'), findsNothing);
      await tester.tap(keyed('local-import'));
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
      expect(keyed('profile-artist'), findsOneWidget);

      final barRect = tester.getRect(keyed('profile-action-bar'));
      final acctRect = tester.getRect(keyed('profile-account-manager'));
      final localRect = tester.getRect(keyed('profile-local-music'));
      final artistRect = tester.getRect(keyed('profile-artist'));

      expect(barRect.height, lessThanOrEqualTo(48));
      expect(
        (acctRect.center.dy - localRect.center.dy).abs(),
        lessThanOrEqualTo(1),
      );
      expect(
        (localRect.center.dy - artistRect.center.dy).abs(),
        lessThanOrEqualTo(1),
      );
      expect(acctRect.right, lessThanOrEqualTo(localRect.left + 2));
      expect(localRect.right, lessThanOrEqualTo(artistRect.left + 2));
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
          scrollable: find.descendant(
            of: keyed('settings-scroll'),
            matching: find.byType(Scrollable),
          ),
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
}

class _ProfileLocalStudio extends NativeStudio {
  _ProfileLocalStudio(Directory root, LocalMusicLibrary library, this.handler)
    : super(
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
