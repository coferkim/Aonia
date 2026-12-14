import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

const upload = {
  'songId': 29,
  'songName': '海岸',
  'simpleSong': {'id': 18, 'dt': 80000},
};
const unmatched = {
  'songId': 30,
  'fileName': '音轨.wav',
  'simpleSong': {'id': 0},
};
Json reply(Json body, {int status = 200}) => {
  'status': status,
  'body': {'code': status, ...body},
};

void main() {
  test(
    'unavailable word-timed endpoint falls back to the original lyrics',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-fallback-');
      addTearDown(() => root.delete(recursive: true));
      final paths = <String>[];
      final studio = NativeStudio(
        root,
        TestAudio(),
        online: () => NeteaseMusic(
          offline: false,
          sender: (path, data, _) async {
            paths.add(path);
            return path.endsWith('/v1')
                ? reply({}, status: 503)
                : reply({
                    'lrc': {'lyric': '[00:03]清晨'},
                  });
          },
        ),
      );
      addTearDown(studio.close);
      expect(await studio.lyrics(fixtureTracks.first), '[00:03]清晨');
      expect(paths, ['/api/song/lyric/v1', '/api/song/lyric']);
    },
  );
  test(
    'cloud shelves and saved queue keep the upload and catalogue IDs distinct',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-cloud-lyrics-');
      addTearDown(() => root.delete(recursive: true));
      final response = reply({
        'data': [upload, unmatched],
      });
      final shelf = await SocialApi((_, _) async => response).cloudTracks(0);
      final tracks = shelf.items;
      expect(tracks.map((track) => track.remoteId), ['29', '30']);
      expect(tracks.first.cloudLyricSource, (uploadId: '29', catalogId: '18'));
      expect(tracks.last.cloudLyricSource, (uploadId: '30', catalogId: null));
      for (final endpoint in [
        NeteaseEndpoint.userCloud,
        NeteaseEndpoint.userCloudDetail,
      ]) {
        expect(
          FeatureReply(response)
              .tracks(endpoint)
              .map((track) => track.toRecord()),
          tracks.map((track) => track.toRecord()),
        );
      }
      final storage = PlaybackMemory(root);
      await storage.write(
        tracks,
        tracks.first,
        const Duration(seconds: 9),
        QueueMode.sequential,
        false,
      );
      final saved = (await storage.read())!;
      expect(saved.current?.remoteId, '29');
      expect(saved.current?.cloudLyricSource, tracks.first.cloudLyricSource);
      expect(saved.position, const Duration(seconds: 9));
    },
  );

  test('cloud lyrics use the account and upload id, then fall back to the explicit match', () async {
    final root = await Directory.systemTemp.createTemp('aonia-cloud-lyrics-');
    addTearDown(() => root.delete(recursive: true));
    final calls = <(String, Object?, Object?)>[];
    var viewer = '61';
    Json fromDrive = reply({
      'data': {
        'lrc': {'lyric': '[00:01]网盘歌词'},
      },
    });
    Json fromCatalog = reply({
      'lrc': {'lyric': '[00:02]匹配歌曲歌词'},
    });
    final studio = NativeStudio(
      root,
      TestAudio(),
      online: () => NeteaseMusic(
        offline: false,
        sender: (path, data, _) async {
          final args = data as Map;
          calls.add((path, args['songId'] ?? args['id'], args['userId']));
          return switch (path) {
            '/api/w/nuser/account/get' => reply({
              'profile': {'userId': viewer, 'nickname': '听众'},
            }),
            '/api/cloud/lyric/get' => fromDrive,
            '/api/song/lyric/v1' => fromCatalog,
            _ => throw StateError('Unexpected $path'),
          };
        },
      ),
    );
    addTearDown(studio.close);
    final song = StudioTrack.fromCloudUpload(upload)!;
    expect(await studio.lyrics(song), '[00:01]网盘歌词');
    expect(calls, [
      ('/api/w/nuser/account/get', null, null),
      ('/api/cloud/lyric/get', '29', '61'),
    ]);
    calls.clear();

    viewer = '62';
    fromDrive = reply({
      'data': {
        'lyric': {'lyric': '[ar:未提供歌词]'},
      },
    });
    final restored = StudioTrack.fromCloud(song.toRecord())!;
    expect(await studio.lyrics(restored), '[00:02]匹配歌曲歌词');
    expect(calls, [
      ('/api/w/nuser/account/get', null, null),
      ('/api/cloud/lyric/get', '29', '62'),
      ('/api/song/lyric/v1', '18', null),
    ]);
    calls.clear();

    fromDrive = reply({}, status: 404);
    expect(await studio.lyrics(song), '[00:02]匹配歌曲歌词');
    calls.clear();
    expect(
      await studio.lyrics(StudioTrack.fromCloudUpload(unmatched)!),
      isEmpty,
    );
    expect(calls, [
      ('/api/w/nuser/account/get', null, null),
      ('/api/cloud/lyric/get', '30', '62'),
    ]);
    calls.clear();

    final catalogueTrack = StudioTrack.fromCloud({'id': 33, 'name': '普通歌曲'})!;
    expect(await studio.lyrics(catalogueTrack), '[00:02]匹配歌曲歌词');
    expect(calls, [('/api/song/lyric/v1', '33', null)]);
    fromCatalog = reply({'nolyric': true});
    expect(await studio.lyrics(catalogueTrack), isEmpty);
  });

  test(
    'an uncollected upload in a legacy queue resolves past timed placeholders',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-cloud-lyrics-');
      addTearDown(() => root.delete(recursive: true));
      final requests = <(String, String?)>[];
      final studio = NativeStudio(
        root,
        TestAudio(),
        online: () => NeteaseMusic(
          offline: false,
          sender: (path, data, _) async {
            final args = data as Map;
            final ids = args['songIds'];
            final id = ids is List ? ids.single : args['songId'] ?? args['id'];
            requests.add((path, id?.toString()));
            return switch (path) {
              '/api/song/lyric/v1' when args['id'] == '18' => reply({
                'lrc': {'lyric': '[00:01]匹配歌曲歌词'},
              }),
              '/api/song/lyric/v1' => reply({
                'uncollected': true,
                'lrc': {'lyric': '[00:00]暂时没有歌词'},
              }),
              '/api/v1/cloud/get/byids' => reply({
                'data': [upload],
              }),
              '/api/w/nuser/account/get' => reply({
                'profile': {'userId': 61, 'nickname': '听众'},
              }),
              '/api/cloud/lyric/get' => reply({}, status: 404),
              _ => throw StateError('Unexpected $path'),
            };
          },
        ),
      );
      addTearDown(studio.close);

      final legacy = StudioTrack.fromCloud({'id': 29, 'name': '海岸'})!;
      expect(await studio.lyrics(legacy), '[00:01]匹配歌曲歌词');
      expect(requests, [
        ('/api/song/lyric/v1', '29'),
        ('/api/v1/cloud/get/byids', '29'),
        ('/api/w/nuser/account/get', null),
        ('/api/cloud/lyric/get', '29'),
        ('/api/song/lyric/v1', '18'),
      ]);

      requests.clear();
      final unrelated = StudioTrack.fromCloud({'id': 31, 'name': '其他歌曲'})!;
      expect(await studio.lyrics(unrelated), '[00:00]暂时没有歌词');
      expect(requests, [
        ('/api/song/lyric/v1', '31'),
        ('/api/v1/cloud/get/byids', '31'),
      ]);
    },
  );

  testWidgets(
    'open legacy cloud lyrics do not reuse the previous account result',
    (tester) async {
      var user = '第一位听众', requests = 0;
      final backend = TestStudio()
        ..readLyrics = (_) async {
          requests++;
          return '[00:00]$user';
        };
      final controller = StudioController(backend);
      addTearDown(controller.dispose);
      final track = StudioTrack.fromCloud({'id': 29, 'name': '海岸'})!;
      await tester.pumpWidget(
        CupertinoApp(
          home: TrackLyrics(studio: controller, track: track),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(user), findsOneWidget);
      expect(await controller.lyricsFor(track), '[00:00]第一位听众');
      expect(requests, 1);

      user = '另一位听众';
      controller.refreshAccount();
      await tester.pumpAndSettle();
      expect(find.text('第一位听众'), findsNothing);
      expect(find.text(user), findsOneWidget);
      expect(requests, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'metadata-only JSON lyrics such as song "⚉" resolve to empty instead of raw JSON',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-symbol-lyric-');
      addTearDown(() => root.delete(recursive: true));
      final studio = NativeStudio(
        root,
        TestAudio(),
        online: () => NeteaseMusic(
          offline: false,
          sender: (path, data, _) async => reply({
            'lrc': {
              'lyric':
                  '{"c":[{"tx":"作词: "},{"tx":"无"}]}\n'
                  '{"c":[{"tx":"作曲: "},{"tx":"kyuu","or":"orpheus://nm/artist/home?id=1"}]}',
            },
          }),
        ),
      );
      addTearDown(studio.close);
      final song = StudioTrack.fromCloud({'id': 1811264732, 'name': '⚉'})!;
      expect(await studio.lyrics(song), isEmpty);
    },
  );
}
