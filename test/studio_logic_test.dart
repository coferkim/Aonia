import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/library/native_audio.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';

import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'social_test.dart' show ok, login, viewer, peer;

class _NetworkSpeaker extends TestAudio implements NetworkAudioOutput {
  final urls = <Uri>[];
  @override
  Future<void> playUrl(Uri address) async => urls.add(address);
}

void main() {
  group('StudioController', () {
    late TestStudio backend;
    late StudioController studio;
    setUp(() {
      backend = TestStudio();
      studio = StudioController(backend);
    });
    tearDown(() => studio.dispose());

    test(
      'likes load at startup; switching accounts ignores the previous request',
      () async {
        final pending = Completer<Json>();
        Json? user = viewer;
        var delay = false;
        backend.featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(user),
          NeteaseEndpoint.likelist when args['uid'] == '10' && delay =>
            pending.future,
          NeteaseEndpoint.likelist => ok({
            'ids': [args['uid'] == '10' ? 101 : '102'],
          }),
          _ => throw StateError(endpoint.name),
        };
        await studio.initialize();
        await Future<void>.delayed(Duration.zero);
        expect(studio.liked(fixtureTracks.first), isTrue);
        delay = true;
        studio.refreshAccount();
        await Future<void>.delayed(Duration.zero);
        user = peer;
        studio.refreshAccount();
        await Future<void>.delayed(Duration.zero);
        pending.complete(
          ok({
            'ids': [101],
          }),
        );
        await Future<void>.delayed(Duration.zero);
        expect(studio.cloudFavoriteIds, {'cloud:102'});
        user = null;
        studio.refreshAccount();
        await Future<void>.delayed(Duration.zero);
        expect(studio.cloudFavoriteIds, isEmpty);
      },
    );

    test('rapid favorite taps serialize and a write failure does not falsify the saved state', () async {
      final track = fixtureTracks.first;
      await Future.wait([
        studio.toggleFavorite(track),
        studio.toggleFavorite(track),
      ]);
      expect(studio.liked(track), false);
      await studio.toggleFavorite(track);
      backend.failSave = true;
      await studio.toggleFavorite(track);
      expect(studio.liked(track), true);
      expect(studio.notice, '未能保存收藏');
      backend.failSave = false;
      await studio.toggleFavorite(track);
      expect(studio.cloudFavoriteIds, isEmpty);
    });

    test('play, pause, resume, wrap and bounded seeks; progress does not rebuild the whole room', () async {
      await studio.skip(1);
      await studio.seek(const Duration(seconds: 10));
      expect(backend.output.calls, isEmpty);
      await studio.toggle(fixtureTracks.first, []);
      expect(studio.queue, [fixtureTracks.first]);
      await Future.wait([
        studio.toggle(fixtureTracks.first, fixtureTracks),
        studio.toggle(fixtureTracks.first, fixtureTracks),
      ]);
      expect(backend.output.calls, ['pause', 'resume']);
      var rebuilds = 0;
      studio.addListener(() => rebuilds++);
      backend.output.durations.add(Duration.zero);
      backend.output.durations.add(const Duration(seconds: 18));
      backend.output.positions.add(const Duration(seconds: 4));
      expect(rebuilds, 0);
      expect(studio.timeline.value, (
        position: const Duration(seconds: 4),
        total: const Duration(seconds: 18),
      ));
      await studio.seek(const Duration(seconds: -2));
      await studio.seek(const Duration(seconds: 400));
      expect(backend.output.calls.sublist(2), ['seek:0', 'seek:18000']);
      await studio.play(fixtureTracks.first, fixtureTracks);
      await studio.skip(-1);
      expect(studio.current, fixtureTracks.last);
      await studio.skip(1);
      expect(studio.current, fixtureTracks.first);
      expect(() => studio.queue.clear(), throwsUnsupportedError);
    });

    test(
      'completion advances once, ends at the last song and can replay it',
      () async {
        await studio.play(fixtureTracks[1], fixtureTracks);
        backend.output.phases.add(PlaybackPhase.completed);
        backend.output.phases.add(PlaybackPhase.completed);
        await Future<void>.delayed(Duration.zero);
        expect(backend.played, [fixtureTracks[1].id, fixtureTracks.last.id]);
        backend.output.phases.add(PlaybackPhase.completed);
        await Future<void>.delayed(Duration.zero);
        expect(studio.phase, PlaybackPhase.completed);
        expect(studio.playing, false);
        expect(backend.played.length, 2);
        await studio.toggle(fixtureTracks.last, fixtureTracks);
        expect(backend.played.last, fixtureTracks.last.id);
        expect(studio.playing, true);
      },
    );

    test('denied source preserves current track, queue and position; engine errors are recoverable', () async {
      await studio.play(fixtureTracks.first, fixtureTracks);
      await studio.seek(const Duration(seconds: 7));
      final before = studio.timeline.value;
      backend.denyPlayback = true;
      await studio.play(fixtureTracks[1], [fixtureTracks[1]]);
      expect(studio.current, fixtureTracks.first);
      expect(studio.timeline.value, before);
      expect(studio.queue, fixtureTracks);
      expect(studio.notice, '这首歌暂无授权播放地址');
      backend.output.positions.addError(StateError('device disconnected'));
      expect(studio.playing, false);
      expect(studio.notice, '播放中断，请重试');
      backend.denyPlayback = false;
      await studio.toggle(fixtureTracks.first, fixtureTracks);
      expect(studio.playing, true);
    });

    test(
      'slow playlist changes keep the old clock and skip obsolete queued songs',
      () async {
        await studio.play(fixtureTracks.first, fixtureTracks);
        await studio.seek(const Duration(seconds: 7));
        final before = studio.timeline.value;
        final started = Completer<void>();
        final release = Completer<void>();
        backend.beforePlay = (track) async {
          if (track.id != fixtureTracks[1].id) return;
          if (!started.isCompleted) started.complete();
          await release.future;
        };

        final stale = studio.play(fixtureTracks[1], [fixtureTracks[1]]);
        await started.future;
        expect(studio.timeline.value, before);
        final latest = studio.play(fixtureTracks.last, [fixtureTracks.last]);
        release.complete();
        await Future.wait([stale, latest]);

        expect(studio.current, fixtureTracks.last);
        expect(studio.queue, [fixtureTracks.last]);
        expect(studio.timeline.value.position, Duration.zero);
        expect(studio.timeline.value.total, fixtureTracks.last.duration);
      },
    );
  });

  group('NativeStudio', () {
    late Directory root;

    late _NetworkSpeaker output;

    late NativeStudio studio;
    late Map<String, dynamic> reply;
    late List<String> paths;
    late int connections;

    NativeStudio open(AudioOutput speaker) => NativeStudio(
      root,
      speaker,

      online: () {
        connections++;
        return NeteaseMusic(
          offline: false,
          sender: (path, data, options) async {
            paths.add(path);
            return reply;
          },
        );
      },
    );
    setUp(() async {
      root = await Directory.systemTemp.createTemp('aonia-studio-');

      output = _NetworkSpeaker();

      connections = 0;
      paths = [];

      reply = {
        'status': 200,
        'body': {'code': 200},
      };
      studio = open(output);
    });
    tearDown(() async {
      await studio.close();
      await root.delete(recursive: true);
    });

    test('explicit search filters malformed songs and reuses the direct client for lyrics', () async {
      reply['body'] = {
        'code': 200,
        'result': {
          'songs': [
            null,
            {'id': 'bad', 'name': 'invalid'},
            {'id': 1, 'name': ' '},
            {'id': 2, 'name': '月光', 'ar': 'invalid', 'al': {}, 'dt': -50},
          ],
        },
      };
      final hit = (await studio.searchCloud('月')).single;
      expect(hit.remoteId, '2');
      expect(hit.credit, '未知艺术家');
      expect(hit.duration, Duration.zero);
      reply['body'] = {
        'code': 200,
        'lrc': {'lyric': '[00:05]月光'},
      };
      expect(await studio.lyrics(hit), '[00:05]月光');
      reply['body'] = {'code': 200};
      expect(await studio.lyrics(hit), '');
      expect(await studio.searchCloud('空'), isEmpty);
      expect(paths, [
        '/api/cloudsearch/pc',
        '/api/song/lyric/v1',
        '/api/song/lyric/v1',
        '/api/cloudsearch/pc',
      ]);
      reply['status'] = 503;
      await expectLater(studio.searchCloud('重试'), throwsA(isA<StudioError>()));
      expect(connections, 1);
    });

    test('only playable official music addresses reach the output, with original signed query and HTTPS', () async {
      final track = StudioTrack.fromCloud({'id': 6, 'name': '授权样本'})!;
      Future<void> withData(Object? entries, [NativeStudio? instance]) {
        reply['body'] = {'code': 200, 'data': entries};
        return (instance ?? studio).play(track);
      }

      for (final entries in [
        null,
        [],
        [null],
        [
          {'url': null},
        ],
        [
          {'url': 'https://music.163.com/a', 'code': 403},
        ],
        [
          {'url': 'https://music.126.net.invalid/a'},
        ],
        [
          {'url': 'https://name@music.163.com/a'},
        ],
        [
          {'url': 'file:///a.wav'},
        ],
      ]) {
        await expectLater(withData(entries), throwsA(isA<StudioError>()));
      }
      expect(output.urls, isEmpty);
      const good = [
        {'url': 'http://m1.music.126.net/song.mp3?token=abc', 'code': 200},
      ];
      await withData(good);
      expect(
        output.urls.single.toString(),
        'https://m1.music.126.net/song.mp3?token=abc',
      );
      expect(paths.toSet(), {'/api/song/enhance/player/url/v1'});
      final fileOnly = open(TestAudio());
      try {
        await expectLater(
          withData(good, fileOnly),
          throwsA(
            isA<StudioError>().having(
              (error) => error.message,
              'message',
              '当前设备不支持在线播放',
            ),
          ),
        );
      } finally {
        await fileOnly.close();
      }
    });

    test(
      'trial lyrics use the original song timeline and reset on full playback',
      () async {
        final track = fixtureTracks.first;
        final controller = StudioController(studio);
        final entry = <String, dynamic>{
          'url': 'https://m1.music.126.net/track',
          'level': 'standard',
          'freeTrialInfo': {'start': 40, 'end': 70},
        };
        reply['body'] = {
          'code': 200,
          'data': [entry],
        };
        await controller.play(track, [track]);
        expect(controller.lyricShift, const Duration(seconds: 40));
        controller.setLyricOffset(200);
        await controller.seekLyric(const Duration(seconds: 45));
        expect(controller.timeline.value.position.inMilliseconds, 4800);
        entry.remove('freeTrialInfo');
        await controller.play(fixtureTracks[1], fixtureTracks);
        expect(controller.lyricShift, Duration.zero);
        controller.dispose();
        await Future<void>.delayed(Duration.zero);
      },
    );

    test('entitlement fallback never replaces an active stream during an explicit switch', () async {
      final track = fixtureTracks.first;
      final controller = StudioController(studio);
      void stream(String level, {bool trial = false}) {
        reply['body'] = {
          'code': 200,
          'data': [
            {
              'url': 'https://m1.music.126.net/track',
              'level': level,
              if (trial) 'freeTrialInfo': {'end': 30},
            },
          ],
        };
      }

      stream('standard');
      await controller.play(track, [track]);
      await controller.seek(const Duration(seconds: 12));
      await controller.toggle(track, [track]);
      final before = [...output.calls];
      stream('exhigh');
      await controller.changeQuality('lossless');
      expect(controller.notice, contains('未获所选音源'));
      stream('lossless', trial: true);
      await controller.changeQuality('lossless');
      expect(controller.notice, contains('试听'));
      expect(output.urls, hasLength(1));
      expect(output.calls, before);
      expect(controller.streamLevel, 'standard');
      expect(controller.quality, 'standard');
      stream('lossless');
      await controller.changeQuality('lossless');
      expect(output.urls, hasLength(2));
      expect(controller.streamLevel, 'lossless');
      expect(controller.timeline.value.position.inSeconds, 12);
      expect(controller.playing, isFalse);
      controller.dispose();
      await Future<void>.delayed(Duration.zero);
    });
  });
}
