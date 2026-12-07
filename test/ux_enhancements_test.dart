import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/local_music_page.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_messages.dart';
import 'package:aonia/ui/song_comments.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show ok, login, viewer;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, keyed, tapKey;

void main() {
  test('formatLikeCount shows exact count below 10,000 and Nw+ at or above', () {
    expect(formatLikeCount(-5), '0');
    expect(formatLikeCount(0), '0');
    expect(formatLikeCount(1), '1');
    expect(formatLikeCount(8520), '8520');
    expect(formatLikeCount(9999), '9999');
    expect(formatLikeCount(10000), '1w+');
    expect(formatLikeCount(468230), '46w+');
    expect(formatLikeCount(1005230), '100w+');
  });

  testWidgets('PlayerSheet displays formatted red-heart like count and updates on toggle', (
    tester,
  ) async {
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
  });

  testWidgets('Personal FM sleeves expand on entering and returning to recommend tab', (
    tester,
  ) async {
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
  });

  testWidgets('Mobile charts, favorites, comments and conversation show MiniPlayer cleanly', (
    tester,
  ) async {
    const peer = SocialUser('22', '朋友');
    const me = SocialUser('10', '自己');
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async => switch (endpoint) {
        NeteaseEndpoint.loginStatus => login(viewer),
        NeteaseEndpoint.toplistDetail => ok({
          'list': [
            {'id': 46, 'name': '飙升榜', 'trackCount': 3},
          ],
        }),
        NeteaseEndpoint.msgPrivateHistory => ok({'msgs': const [], 'more': false}),
        NeteaseEndpoint.commentNew => ok({
          'data': {'comments': const [], 'hasMore': false},
        }),
        _ => fixtureDiscovery(endpoint, args),
      };
    await launch(tester, backend, size: const Size(390, 844));
    await tapKey(tester, 'track-cloud:101');

    // 1. Mobile 排行榜 opened from Search displays floating detail-miniplayer.
    await tapKey(tester, 'nav-1');
    await tapKey(tester, 'open-charts');
    expect(find.text('排行榜'), findsOneWidget);
    expect(keyed('detail-miniplayer'), findsOneWidget);

    // 2. Private message conversation docks MiniPlayer above composer without overlap.
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.initialize();
    await studio.play(fixtureTracks.first, fixtureTracks);
    await tester.pumpWidget(
      CupertinoApp(
        home: ConversationPage(studio: studio, peer: peer, viewer: me),
      ),
    );
    await tester.pumpAndSettle();
    expect(keyed('detail-miniplayer'), findsOneWidget);
    expect(keyed('message-draft'), findsOneWidget);
    expect(
      tester.getRect(keyed('detail-miniplayer')).bottom,
      lessThanOrEqualTo(tester.getRect(keyed('message-draft')).top + 1),
    );

    // 3. Song comments page also docks MiniPlayer cleanly above comment box.
    await tester.pumpWidget(
      CupertinoApp(
        home: SongCommentsPage(studio: studio, song: fixtureTracks.first),
      ),
    );
    await tester.pumpAndSettle();
    expect(keyed('detail-miniplayer'), findsOneWidget);
  });

  testWidgets('LocalMusicPage displays albums, artists, favorites and avoids duplicate MiniPlayer', (
    tester,
  ) async {
    late Directory root;
    late LocalMusicLibrary library;
    late LocalTrack track;
    late StudioController studio;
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

    await tester.pumpWidget(
      CupertinoApp(
        home: LocalMusicPage(studio: studio, embedded: false),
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
    await tester.pumpWidget(
      CupertinoApp(
        home: LocalMusicPage(studio: studio, embedded: true),
      ),
    );
    await waitUntil(() => find.text('晴天').evaluate().isNotEmpty);
    expect(keyed('detail-miniplayer'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('Android network_security_config permits NetEase VOD cleartext domains', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('android:networkSecurityConfig="@xml/network_security_config"'),
    );
    final config = File(
      'android/app/src/main/res/xml/network_security_config.xml',
    ).readAsStringSync();
    expect(config, contains('cleartextTrafficPermitted="true"'));
    expect(config, contains('126.net'));
    expect(config, contains('127.net'));
    expect(config, contains('163.com'));
  });
}
