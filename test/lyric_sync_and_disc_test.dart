import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/library/native_audio.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/record_sleeve.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

class _NetworkTestAudio extends TestAudio implements NetworkAudioOutput {
  Uri? lastUrl;
  @override
  Future<void> playUrl(Uri address) async {
    lastUrl = address;
    calls.add('url:$address');
    phases.add(PlaybackPhase.playing);
  }
}

class _TrialTestStudio extends TestStudio implements QualityPlayback {
  @override
  String quality = 'standard';
  @override
  String? streamLevel = 'standard';
  @override
  bool trial = true;
  @override
  Duration trialOffset = const Duration(seconds: 30);
  @override
  Future<void> playAtQuality(
    StudioTrack track,
    String level, {
    bool requireMatch = false,
  }) => play(track);
}

void main() {
  test('parseLyrics handles 4-digit fractions, >=60s stamps, and offset tags on LRC and YRC', () {
    final lrc = parseLyrics(
      '[offset:+500]\n'
      '[00:01.2500]第一句\n'
      '[00:60.00]满六十秒\n'
      '[01:23.4567]四位小数',
    );
    expect(lrc.map((l) => l.text).toList(), ['第一句', '满六十秒', '四位小数']);
    expect(lrc[0].time, const Duration(milliseconds: 750));
    expect(lrc[1].time, const Duration(milliseconds: 59500));
    expect(lrc[2].time, const Duration(milliseconds: 82956));

    final yrc = parseLyrics(
      '[offset:-200]\n'
      '[1000,500](1000,250,0)你(1250,250,0)好',
    );
    expect(yrc, hasLength(1));
    expect(yrc.first.text, '你好');
    expect(yrc.first.time, const Duration(milliseconds: 1200));
  });

  test('NativeStudio extracts freeTrialInfo.start into trialOffset', () async {
    final root = await Directory.systemTemp.createTemp('aonia-trial-sync-');
    addTearDown(() => root.delete(recursive: true));
    final audio = _NetworkTestAudio();
    final backend = NativeStudio(
      root,
      audio,
      online: () => NeteaseMusic(
        offline: false,
        sender: (path, data, _) async {
          if (path == '/api/song/enhance/player/url/v1') {
            return {
              'status': 200,
              'body': {
                'code': 200,
                'data': [
                  {
                    'id': 501,
                    'code': 200,
                    'level': 'standard',
                    'url': 'https://m7.music.126.net/trial.mp3',
                    'freeTrialInfo': {'start': 30, 'end': 60},
                  },
                ],
              },
            };
          }
          return {
            'status': 200,
            'body': {'code': 200, 'data': {}},
          };
        },
      ),
    );
    addTearDown(backend.close);
    const track = StudioTrack(
      id: 'cloud:501',
      title: '试听测试',
      artist: '歌手',
      duration: Duration(minutes: 3),
    );
    await backend.play(track);
    expect(backend.trial, isTrue);
    expect(backend.trialOffset, const Duration(seconds: 30));
    expect(backend.trialDuration, const Duration(seconds: 30));
  });

  testWidgets('LyricView aligns lyrics with trialOffset and adjusts tap-to-seek', (
    tester,
  ) async {
    final backend = _TrialTestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    const track = StudioTrack(
      id: 'cloud:501',
      title: '试听测试',
      artist: '歌手',
      duration: Duration(seconds: 30),
    );
    final lines = parseLyrics(
      '[00:05.00]前奏歌词\n'
      '[00:35.00]副歌第一句\n'
      '[00:42.00]副歌第二句',
    );

    await studio.play(track, const [track]);
    expect(studio.trial, isTrue);
    expect(studio.trialOffset, const Duration(seconds: 30));

    // At 5s into the 30s preview clip, actual song position is 35s.
    backend.output.positions.add(const Duration(seconds: 5));
    expect(studio.lyricPosition, const Duration(seconds: 35));

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: SizedBox(
            width: 480,
            height: 360,
            child: LyricView(lines: lines, studio: studio),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final synced = tester.widget<SyncedLyrics>(find.byType(SyncedLyrics));
    expect(synced.active, 1); // [00:35.00] 副歌第一句

    // Tapping [00:42.00] should seek to 12s into the trial clip (42 - 30).
    await tester.tap(find.text('副歌第二句'));
    await tester.pumpAndSettle();
    expect(backend.output.calls, contains('seek:12000'));
    expect(studio.timeline.value.position, const Duration(seconds: 12));
    expect(studio.lyricPosition, const Duration(seconds: 42));
  });

  testWidgets('LyricView scrolls back to top when seeking into intro before first timestamp', (
    tester,
  ) async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    const track = StudioTrack(
      id: 'cloud:502',
      title: '前奏回滚',
      artist: '歌手',
      duration: Duration(minutes: 4),
    );
    final lines = parseLyrics(
      List.generate(
        25,
        (i) => '[00:${(15 + i * 2).toString().padLeft(2, '0')}.00]第 ${i + 1} 行歌词',
      ).join('\n'),
    );
    await studio.play(track, const [track]);
    backend.output.positions.add(const Duration(seconds: 55));

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: SizedBox(
            width: 420,
            height: 240,
            child: LyricView(lines: lines, studio: studio),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listView = tester.widget<ListView>(find.byKey(const ValueKey('lyrics-lines')));
    expect(listView.controller!.offset, greaterThan(100));

    // Seeking back to 0:00 (active == -1) should return scroll offset to top.
    await studio.seek(Duration.zero);
    await tester.pumpAndSettle();
    expect(listView.controller!.offset, closeTo(0, 1.0));
  });

  testWidgets(
    'MiniPlayer and RecordSleeve discs do not turbo-spin after many background ticks without frames',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      const track = StudioTrack(
        id: 'cloud:503',
        title: '后台旋转测试',
        artist: '歌手',
        duration: Duration(minutes: 5),
      );
      await studio.play(track, const [track]);

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: Column(
              children: [
                SizedBox(
                  width: 680,
                  height: 76,
                  child: MiniPlayer(
                    studio: studio,
                    onOpen: () {},
                  ),
                ),
                SizedBox(
                  width: 220,
                  height: 220,
                  child: RecordSleeve(
                    cover: const ColoredBox(color: Color(0xff222222)),
                    playing: true,
                    timeline: studio.timeline,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final miniRotation = tester.widget<RotationTransition>(
        find.byKey(const ValueKey('mini-disc-rotation')),
      );
      final sleeveRotation = tester.widget<RotationTransition>(
        find.byKey(const ValueKey('vinyl-rotation')),
      );
      final miniBefore = miniRotation.turns.value;
      final sleeveBefore = sleeveRotation.turns.value;

      // Simulate window hidden in tray for 3 minutes (900 ticks x 200ms) with
      // no vsync frames pumped at all.
      for (var i = 1; i <= 900; i++) {
        backend.output.positions.add(Duration(milliseconds: i * 200));
      }

      // Window reopens and pumps frames for 500ms.
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 250));

      final miniDelta = (miniRotation.turns.value - miniBefore).abs();
      final sleeveDelta = (sleeveRotation.turns.value - sleeveBefore).abs();
      // Previously accumulated 180s / 18s = 10.0 turns and 180s / 12.5s = 14.4 turns!
      // With the fix, reopening advances at most one normal step (< 0.05 turns).
      expect(miniDelta, lessThan(0.05));
      expect(sleeveDelta, lessThan(0.05));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
