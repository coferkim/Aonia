import 'dart:convert';
import 'dart:io';

import 'package:aonia/library/local_player.dart' show PlaybackRateOutput;
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

Duration _ms(int value) => Duration(milliseconds: value);

class _RateAudio extends TestAudio implements PlaybackRateOutput {
  @override
  Future<void> setPlaybackRate(double rate) async {}
}

class _RateStudio extends TestStudio {
  final _audio = _RateAudio();

  @override
  _RateAudio get output => _audio;
}

// Attach as a lyric view would, so the interpolation clock is running.
Future<StudioController> _playing(TestStudio backend) async {
  final studio = StudioController(backend);
  addTearDown(studio.dispose);
  await studio.play(fixtureTracks.first, fixtureTracks);
  studio.lyricTimeline.addListener(() {});
  return studio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    '短发女孩 starts with vocals after dense credits without shifting the LRC',
    () {
      final lines = parseLyrics(
        '[00:00.41]编曲：A\n[00:00.54]女声：B\n[00:00.63]制作人：C\n'
        '[00:00.71]音频编辑：D\n[00:00.84]混音母带：E\n[00:00.94]封面：F\n'
        '[00:01.03]统筹：G\n[00:01.22]企划：H\n[00:01.40]推广：I\n'
        '[00:01.59]监制：J\n[00:01.78]出品人：K\n'
        '[00:01.89]第一句\n[00:02.85]第二句\n[00:04.16]第三句',
      );
      expect(lines.map((line) => line.time), [_ms(1890), _ms(2850), _ms(4160)]);
      expect(activeLyric(lines, _ms(1889)), -1);
      expect(activeLyric(lines, _ms(1890)), 0);
      expect(activeLyric(lines, _ms(2849)), 0);
      expect(activeLyric(lines, _ms(2850)), 1);
      expect(
        parseLyrics('[00:00]作曲：A\n[00:02]编曲：B\n[00:03]女声：C\n[00:05]歌'),
        hasLength(4),
      );
      expect(
        parseLyrics('[00:00.10]你\n[00:00.20]我\n[00:00.30]他'),
        hasLength(3),
      );
    },
  );

  test('Let Go outro does not sustain the final bracket for 44 seconds', () {
    final line = parseLyrics(
      '[129010,48640](129010,4170,0)note (133180,300,0)go(133480,44170,0)）',
    ).single;
    expect(line.words.first.durationMs, 4170);
    expect(line.words.last.durationMs, 0);
    expect(line.words.last.startMs, 133480);
    expect(line.text, 'note go）');
  });

  testWidgets(
    'detached lyrics follow real samples while the main window is hidden',
    (tester) async {
      final backend = TestStudio();
      final studio = await _playing(backend);
      studio.setLyricOffset(100);
      final clock = studio.lyricTimeline;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      try {
        backend.output.positions.add(_ms(1750));
        backend.output.positions.add(_ms(1810));
        await tester.pump(_ms(100));
        expect(clock.value.position, _ms(1910));
        studio.setLyricOffset(-100);
        expect(clock.value.position, _ms(1710));
      } finally {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
      expect(clock.value.position, _ms(1710));
    },
  );

  testWidgets(
    'a stalled decoder cannot carry the lyric clock across a long rest',
    (tester) async {
      final backend = TestStudio();
      final studio = await _playing(backend);
      final clock = studio.lyricTimeline;
      final lines = parseLyrics(
        '[900,5000](1000,95,0)夜(2800,210,0)色\n[00:06.000]回声',
      );
      backend.output.positions.add(_ms(900));
      backend.output.positions.add(_ms(980));
      expect(lines.first.wordAt(clock.value.position.inMilliseconds), -1);
      await tester.pump(_ms(40));
      expect(lines.first.wordAt(clock.value.position.inMilliseconds), 0);
      expect(studio.timeline.value.position, _ms(980));
      await tester.pump(_ms(200));
      final frozen = clock.value;
      expect(frozen.position.inMilliseconds, inInclusiveRange(1000, 1100));
      await tester.pump(_ms(6000));
      expect(clock.value, frozen);
      expect(activeLyric(lines, clock.value.position), 0);
      expect(lines.first.wordAt(clock.value.position.inMilliseconds), 0);
      backend.output.positions.add(_ms(2800));
      expect(lines.first.wordAt(clock.value.position.inMilliseconds), 1);
      await tester.pump(_ms(100));
      expect(clock.value.position, _ms(2800));
    },
  );

  testWidgets('late audio and jitter never replay an onset, but a seek can', (
    tester,
  ) async {
    final backend = TestStudio();
    final studio = await _playing(backend);
    final clock = studio.lyricTimeline;
    void sample(int ms) => backend.output.positions.add(_ms(ms));
    sample(1700);
    sample(1900);
    await tester.pump(_ms(160));
    expect(clock.value.position, _ms(2060));
    sample(1980);
    expect(studio.timeline.value.position, _ms(1980));
    expect(clock.value.position, _ms(2060));
    await tester.pump(_ms(40));
    expect(clock.value.position, _ms(2060));
    sample(1970);
    expect(clock.value.position, _ms(2060));
    sample(2080);
    expect(clock.value.position, _ms(2080));
    await studio.seek(_ms(2010));
    expect(clock.value.position, _ms(2010));
  });

  testWidgets(
    'speed changes, pause and resume discard the previous interpolation',
    (tester) async {
      final backend = _RateStudio();
      final studio = await _playing(backend);
      final clock = studio.lyricTimeline;
      studio.setLyricOffset(250);
      backend.output.positions.add(_ms(1000));
      backend.output.positions.add(_ms(1100));
      await tester.pump(_ms(40));
      expect(clock.value.position, _ms(1390));
      await studio.setPlaybackRate(1.5);
      await tester.pump(_ms(40));
      expect(clock.value.position, _ms(1350));
      backend.output.positions.add(_ms(1250));
      backend.output.positions.add(_ms(1400));
      await tester.pump(_ms(40));
      expect(clock.value.position, _ms(1710));
      await studio.setSystemPlaying(false);
      await tester.pump(_ms(400));
      expect(clock.value.position, _ms(1650));
      expect(studio.timeline.value.position, _ms(1400));
      await studio.seekLyric(_ms(2350));
      expect(backend.output.calls.last, 'seek:2100');
      expect(studio.playing, isFalse);
      await studio.setSystemPlaying(true);
      await tester.pump(_ms(400));
      expect(clock.value.position, _ms(2350));
    },
  );

  testWidgets(
    'short explicit seeks and repeated seeks re-anchor at the requested word',
    (tester) async {
      final backend = TestStudio();
      final studio = await _playing(backend);
      final clock = studio.lyricTimeline;
      studio.setLyricOffset(-200);
      backend.output.positions.add(_ms(3000));
      backend.output.positions.add(_ms(3100));
      await tester.pump(_ms(40));
      expect(clock.value.position, greaterThan(_ms(2900)));
      await studio.seekLyric(_ms(2900));
      await tester.pump(_ms(80));
      expect(clock.value.position, _ms(2900));
      backend.output.positions.add(_ms(3200));
      backend.output.positions.add(_ms(3300));
      await studio.seekLyric(_ms(3200));
      await tester.pump(_ms(80));
      expect(backend.output.calls.last, 'seek:3400');
      expect(clock.value.position, _ms(3200));
      await studio.seekLyric(_ms(1100));
      await tester.pump(_ms(120));
      expect(clock.value.position, _ms(1100));
    },
  );

  testWidgets(
    'the last view detaches the timer and a new one picks up the latest track',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final clock = studio.lyricTimeline;
      void view() {}
      clock.addListener(view);
      await studio.play(fixtureTracks.first, fixtureTracks);
      studio.setLyricOffset(180);
      backend.output.positions.add(_ms(1800));
      backend.output.positions.add(_ms(1900));
      clock.removeListener(view);
      final last = clock.value;
      await tester.pump(_ms(90));
      expect(clock.value, last);
      await studio.skip(1);
      studio.setLyricOffset(-330);
      backend.output.positions.add(_ms(500));
      clock.addListener(view);
      expect(clock.value.position, _ms(170));
      expect(clock.value.total, fixtureTracks[1].duration);
      backend.output.positions.add(_ms(650));
      backend.output.positions.add(_ms(800));
      await studio.skip(-1);
      await tester.pump(_ms(200));
      expect(studio.lyricOffsetMs, 180);
      expect(clock.value.position, _ms(180));
      expect(clock.value.total, fixtureTracks.first.duration);
      clock.removeListener(view);
    },
  );

  test('LRC file offsets combine once with the per-recording correction in both directions', () async {
    final backend = TestStudio();
    final studio = await _playing(backend);
    await studio.setSystemPlaying(false);
    final lines = parseLyrics(
      '[offset:+120]\n[00:01.000]First\n[00:07.15]Again',
      translation: '[00:00.88]初次\n[00:07.03]再次',
    );
    expect(lines.first.words, isEmpty);
    expect(lines.last.translation, '再次');
    expect(lines.last.time, _ms(7030));
    studio.setLyricOffset(350);
    final clock = studio.lyricTimeline;
    backend.output.positions.add(_ms(6679));
    expect(activeLyric(lines, clock.value.position), 0);
    await studio.seekLyric(lines.last.time!);
    expect(backend.output.calls.last, 'seek:6680');
    expect(activeLyric(lines, clock.value.position), 1);
    studio.setLyricOffset(-450);
    expect(activeLyric(lines, clock.value.position), 0);
    expect(studio.timeline.value.position, _ms(6680));
    await studio.seekLyric(lines.last.time!);
    expect(backend.output.calls.last, 'seek:7480');
    expect(clock.value.position, lines.last.time);
    studio.setLyricOffset(50000);
    expect(studio.lyricOffsetMs, 15000);
    await studio.seekLyric(lines.first.time!);
    expect(backend.output.calls.last, 'seek:0');
    studio.setLyricOffset(-50000);
    expect(studio.lyricOffsetMs, -15000);
    await studio.seekLyric(_ms(89000));
    expect(backend.output.calls.last, 'seek:90000');
  });

  test('YRC preserves absolute and line-relative words across an offset and a lead-in', () {
    final lines = parseLyrics(
      '[offset:-75]\n'
      '[3000,2300](3100,200,0)风(4200,230,0)起\n'
      '[7000,2000](0,320,0)潮(700,260,0)生',
    );
    expect(lines.first.time, _ms(3075));
    expect(lines.first.words.map((w) => w.startMs), [3175, 4275]);
    expect(lines.first.words.map((w) => w.durationMs), [200, 230]);
    expect(lines.first.wordAt(3174), -1);
    expect(lines.first.wordAt(4274), 0);
    expect(lines.first.wordAt(4275), 1);
    expect(lines.last.words.map((w) => w.startMs), [7075, 7775]);
    expect(activeLyric(lines, _ms(7074)), 0);
    expect(activeLyric(lines, _ms(7075)), 1);
  });

  test(
    'earlier playback records and invalid offsets preserve the queue',
    () async {
      final dir = await Directory.systemTemp.createTemp('aonia-sync-reader-');
      addTearDown(() => dir.delete(recursive: true));
      final memory = PlaybackMemory(dir);
      final record = <String, dynamic>{
        'version': 1,
        'current': fixtureTracks.first.id,
        'tracks': fixtureRecords,
        'position': 8250,
      };
      await memory.store.file.writeAsString(jsonEncode(record));
      expect((await memory.read())!.lyricOffsets, isEmpty);
      record['lyricOffsets'] = {
        'cloud:101': 99999,
        'cloud:102': -99999,
        'cloud:103': 'broken',
      };
      await memory.store.file.writeAsString(jsonEncode(record));
      final restored = (await memory.read())!;
      expect(restored.current?.id, fixtureTracks.first.id);
      expect(restored.position, _ms(8250));
      expect(restored.lyricOffsets, {'cloud:101': 15000, 'cloud:102': -15000});
    },
  );

  test(
    'a full correction history keeps recently adjusted recordings',
    () async {
      final dir = await Directory.systemTemp.createTemp('aonia-sync-limit-');
      addTearDown(() => dir.delete(recursive: true));
      final memory = PlaybackMemory(dir);
      await memory.write(
        fixtureTracks,
        fixtureTracks.first,
        Duration.zero,
        QueueMode.sequential,
        false,
        lyricOffsets: {
          fixtureTracks.first.id: 120,
          for (var i = 0; i < 499; i++) 'local:$i': 300,
        },
      );
      final studio = StudioController(TestStudio(), memory: memory);
      await studio.initialize();
      studio.setLyricOffset(350);
      await studio.skip(1);
      studio.setLyricOffset(-450);
      studio.dispose();
      await studio.flush();
      final history = (await memory.read())!.lyricOffsets;
      expect(history, hasLength(500));
      expect(history.containsKey('local:0'), isFalse);
      expect(history[fixtureTracks.first.id], 350);
      expect(history[fixtureTracks[1].id], -450);
    },
  );

  test('restart restores separate corrections, unshifted position and a reset entry', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-sync-');
    addTearDown(() => dir.delete(recursive: true));
    final memory = PlaybackMemory(dir);
    final first = StudioController(TestStudio(), memory: memory);
    await first.initialize();
    first.setLyricOffset(1000);
    await first.play(fixtureTracks.first, fixtureTracks);
    expect(first.lyricOffsetMs, 0);
    first.setLyricOffset(270);
    await first.skip(1);
    expect(first.lyricOffsetMs, 0);
    first.setLyricOffset(-420);
    await first.seek(_ms(7300));
    first.dispose();
    await first.flush();
    expect((await memory.read())!.lyricOffsets, {
      'cloud:101': 270,
      'cloud:102': -420,
    });

    final speaker = TestStudio();
    final second = StudioController(speaker, memory: PlaybackMemory(dir));
    await second.initialize();
    second.lyricTimeline.addListener(() {});
    expect(second.lyricOffsetMs, -420);
    expect(second.timeline.value.position, _ms(7300));
    expect(second.lyricTimeline.value.position, _ms(6880));
    await second.seekLyric(_ms(7600));
    expect(second.timeline.value.position, _ms(8020));
    expect(speaker.output.calls, isEmpty);
    expect(speaker.played, isEmpty);
    second.setLyricOffset(0);
    expect(second.lyricTimeline.value.position, _ms(8020));
    await second.skip(-1);
    expect(second.lyricOffsetMs, 270);
    second.dispose();
    await second.flush();
    expect((await memory.read())!.lyricOffsets, {'cloud:101': 270});
  });

  test(
    'strips NetEase JSON credit rows without timestamps such as song "⚉"',
    () {
      const rawInstrumental = '''
{"c":[{"tx":"作词: "},{"tx":"无"}]}
{"c":[{"tx":"作曲: "},{"tx":"kyuu","li":"http://p1.music.126.net/a.jpg","or":"orpheus://nm/artist/home?id=12788519&type=artist"}]}
''';
      expect(parseLyrics(rawInstrumental), isEmpty);

      const mixedWithSymbols = '''
{"c":[{"tx":"作词: "},{"tx":"kyuu"}]}
{"t":1000,"c":[{"tx":"作曲: "},{"tx":"kyuu"}]}
[00:05.000]⚉ 星轨测试
[00:08.500]◌⧂◌⧂◌
''';
      final lines = parseLyrics(mixedWithSymbols);
      expect(lines.map((l) => l.text), ['⚉ 星轨测试', '◌⧂◌⧂◌']);
      expect(lines.first.time, _ms(5000));
    },
  );
}
