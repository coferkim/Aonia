import 'package:aonia/api/netease.dart';
import 'package:aonia/features/mv.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/mv_player.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

void main() {
  test('StudioTrack parses mv and mvid fields, ignores 0 and preserves in toRecord', () {
    final fromMv = StudioTrack.fromCloud({
      'id': 1001,
      'name': '花骨朵',
      'mv': 14678234,
      'ar': [
        {'id': 1, 'name': '洛天依'},
      ],
      'al': {'name': '花骨朵'},
    });
    expect(fromMv, isNotNull);
    expect(fromMv!.hasMv, isTrue);
    expect(fromMv.mvId, '14678234');
    expect(fromMv.toRecord()['mv'], '14678234');

    final restored = StudioTrack.fromCloud(fromMv.toRecord());
    expect(restored!.mvId, '14678234');

    final fromMvid = StudioTrack.fromCloud({
      'id': 1002,
      'name': '夜曲',
      'mvid': 554433,
    });
    expect(fromMvid!.mvId, '554433');
    expect(fromMvid.hasMv, isTrue);

    final noMv = StudioTrack.fromCloud({
      'id': 1003,
      'name': '纯音乐',
      'mv': 0,
      'mvid': '0',
    });
    expect(noMv!.hasMv, isFalse);
    expect(noMv.mvId, isNull);
    expect(noMv.toRecord().containsKey('mv'), isFalse);
  });

  test('officialMvMediaUrl accepts official NetEase CDN domains and rejects untrusted URLs', () {
    expect(
      officialMvMediaUrl('http://vodkgeyttp8.vod.126.net/cloudmusic/a.mp4'),
      'http://vodkgeyttp8.vod.126.net/cloudmusic/a.mp4',
    );
    expect(
      officialMvMediaUrl('//vodkgeyttp9.vod.126.net/cloudmusic/b.mp4'),
      'https://vodkgeyttp9.vod.126.net/cloudmusic/b.mp4',
    );
    expect(officialMvMediaUrl('https://evil.example.com/a.mp4'), isNull);
    expect(officialMvMediaUrl('https://126.net.evil.com/a.mp4'), isNull);
    expect(officialMvMediaUrl('https://user@vod.126.net/a.mp4'), isNull);
    expect(officialMvMediaUrl('https://vod.126.net:8443/a.mp4'), isNull);
  });

  test('loadSongMv resolves detail metadata and falls back to lower resolution when 1080P is empty', () async {
    final requestedResolutions = <int>[];
    Future<Json> fakeCall(NeteaseEndpoint endpoint, Json params) async {
      if (endpoint == NeteaseEndpoint.mvDetail) {
        expect(params['mvid'], '9001');
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {
              'id': 9001,
              'name': '晴天 MV',
              'artists': [
                {'name': '周杰伦'},
              ],
              'cover': 'http://p1.music.126.net/cover/9001.jpg',
              'publishTime': '2003-07-31',
              'playCount': 1234567,
              'duration': 269000,
              'brs': [
                {'br': 480},
                {'br': 1080},
                {'br': 720},
              ],
            },
          },
        };
      }
      if (endpoint == NeteaseEndpoint.mvUrl) {
        final r = params['r'] as int;
        requestedResolutions.add(r);
        if (r == 1080) {
          return {
            'status': 200,
            'body': {
              'code': 200,
              'data': {'id': 9001, 'r': 1080, 'url': '', 'msg': ''},
            },
          };
        }
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {
              'id': 9001,
              'r': 720,
              'url': 'http://vodkgeyttp8.vod.126.net/cloudmusic/9001_720.mp4',
            },
          },
        };
      }
      throw UnimplementedError('$endpoint');
    }

    final mv = await loadSongMv(fakeCall, '9001');
    expect(requestedResolutions, [1080, 720]);
    expect(mv.title, '晴天 MV');
    expect(mv.artist, '周杰伦');
    expect(mv.resolution, 720);
    expect(mv.resolutions, [1080, 720, 480]);
    expect(mv.streamUrl, 'http://vodkgeyttp8.vod.126.net/cloudmusic/9001_720.mp4');
    expect(mv.cover, 'https://p1.music.126.net/cover/9001.jpg');
    expect(mv.publishTime, '2003-07-31');
    expect(mv.playCount, 1234567);
  });

  test('loadSongMv throws FeatureFailure when no playable URL exists', () async {
    Future<Json> emptyCall(NeteaseEndpoint endpoint, Json params) async => {
      'status': 200,
      'body': {
        'code': 200,
        'data': {'url': '', 'msg': '版权受限，暂无 MV 资源'},
      },
    };

    await expectLater(
      () => loadSongMv(emptyCall, '4040'),
      throwsA(
        isA<FeatureFailure>().having(
          (e) => e.message,
          'message',
          '版权受限，暂无 MV 资源',
        ),
      ),
    );
  });

  testWidgets(
    'MV badge, right-click menu, mini-more ellipsis menu and PlayerSheet all open MV only for supported tracks',
    (tester) async {
      final opened = <String>[];
      debugMvOpenOverride = (_, _, track) async {
        opened.add(track.mvId ?? '');
      };
      addTearDown(() => debugMvOpenOverride = null);

      const mvTrack = StudioTrack(
        id: 'cloud:101',
        title: '花骨朵',
        artist: '洛天依',
        duration: Duration(minutes: 3, seconds: 20),
        mvId: '888001',
      );
      const plainTrack = StudioTrack(
        id: 'cloud:102',
        title: '无 MV 歌曲',
        artist: '纯音乐',
        duration: Duration(minutes: 2, seconds: 10),
      );
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      await tester.binding.setSurfaceSize(const Size(1100, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: Column(
              children: [
                TrackRow(
                  track: mvTrack,
                  order: 0,
                  studio: studio,
                  playlist: const [mvTrack, plainTrack],
                ),
                TrackRow(
                  track: plainTrack,
                  order: 1,
                  studio: studio,
                  playlist: const [mvTrack, plainTrack],
                ),
                const Spacer(),
                ListenableBuilder(
                  listenable: studio,
                  builder: (_, _) => studio.current == null
                      ? const SizedBox.shrink()
                      : MiniPlayer(studio: studio, onOpen: () {}),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. MV badge is visible ONLY on tracks with mvId.
      final mvBadge = find.byKey(const ValueKey('mv-cloud:101'));
      expect(mvBadge, findsOneWidget);
      expect(find.byKey(const ValueKey('mv-cloud:102')), findsNothing);

      // Tapping MV badge opens MV without starting audio playback.
      await tester.tap(mvBadge);
      await tester.pumpAndSettle();
      expect(opened, ['888001']);
      expect(studio.playing, isFalse);

      // 2. Right-clicking MV track shows '观看 MV' and opens MV on tap.
      final mvRowCenter = tester.getCenter(find.text('花骨朵'));
      await tester.tapAt(mvRowCenter, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('观看 MV'), findsOneWidget);
      await tester.tap(find.text('观看 MV'));
      await tester.pumpAndSettle();
      expect(opened, ['888001', '888001']);

      // Right-clicking non-MV track does NOT show '观看 MV'.
      final plainRowCenter = tester.getCenter(find.text('无 MV 歌曲'));
      await tester.tapAt(plainRowCenter, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('观看 MV'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 3. Play the MV track, then open MiniPlayer three-dots ('mini-more') menu.
      await studio.play(mvTrack, const [mvTrack, plainTrack]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mini-mv')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mini-more')));
      await tester.pumpAndSettle();
      expect(find.text('观看 MV'), findsOneWidget);
      await tester.tap(find.text('观看 MV'));
      await tester.pumpAndSettle();
      expect(opened, ['888001', '888001', '888001']);

      // Switch to non-MV track -> mini-more must NOT show '观看 MV'.
      await studio.play(plainTrack, const [mvTrack, plainTrack]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mini-mv')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('mini-more')));
      await tester.pumpAndSettle();
      expect(find.text('观看 MV'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 4. PlayerSheet shows 'player-mv' icon button for MV track and opens MV.
      await studio.play(mvTrack, const [mvTrack, plainTrack]);
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: PlayerSheet(studio: studio),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final playerMv = find.byKey(const ValueKey('player-mv'));
      expect(playerMv, findsOneWidget);
      await tester.tap(playerMv);
      await tester.pumpAndSettle();
      expect(opened, ['888001', '888001', '888001', '888001']);
    },
  );
}
