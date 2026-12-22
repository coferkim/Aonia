import 'dart:async';
import 'dart:io';

import 'package:aonia/library/fx_audio.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

class _FxFakeOutput extends TestAudio implements AudioFxOutput {
  final fxCalls = <(int, double)>[];

  @override
  void setAudioFx(int preset, double intensity) {
    fxCalls.add((preset, intensity));
  }
}

class _FxTestStudio extends TestStudio {
  _FxTestStudio(this.fxOutput);
  final _FxFakeOutput fxOutput;
  @override
  TestAudio get output => fxOutput;
}

void main() {
  testWidgets(
    'AndroidFxAudioOutput bridges playback, FX presets, and native event stream',
    (tester) async {
      const channel = MethodChannel('aonia/test-fx-player');
      const events = EventChannel('aonia/test-fx-player-events');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var nativePos = 12345;

      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'available' => true,
          'play' => 0,
          'position' => nativePos,
          _ => null,
        };
      });
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (_, sink) {}),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockStreamHandler(events, null);
      });

      final output = AndroidFxAudioOutput(channel: channel, events: events);
      final phases = <PlaybackPhase>[];
      final positions = <Duration>[];
      final durations = <Duration>[];
      final s1 = output.phase.listen(phases.add);
      final s2 = output.position.listen(positions.add);
      final s3 = output.duration.listen(durations.add);
      addTearDown(() async {
        await s1.cancel();
        await s2.cancel();
        await s3.cancel();
        await output.close();
      });

      await output.playUrl(Uri.parse('https://music.126.net/song.mp3'));
      expect(calls.last.method, 'play');
      expect(calls.last.arguments, {
        'source': 'https://music.126.net/song.mp3',
        'isFile': false,
      });

      output.setAudioFx(1, 0.7);
      await tester.pump();
      expect(calls.last.method, 'setPreset');
      expect(calls.last.arguments, {'preset': 1, 'intensity': 0.7});

      await output.setVolume(0.65);
      expect(calls.last.method, 'setVolume');
      expect(calls.last.arguments, 0.65);

      await output.setPlaybackRate(1.25);
      expect(calls.last.method, 'setRate');
      expect(calls.last.arguments, 1.25);

      await output.seek(const Duration(seconds: 42));
      expect(calls.last.method, 'seek');
      expect(calls.last.arguments, 42000);

      expect(
        await output.decoderPosition(),
        const Duration(milliseconds: 12345),
      );

      await output.pause();
      expect(calls.last.method, 'pause');
      await output.resume();
      expect(calls.last.method, 'resume');

      await output.playFile(File('cached.flac'));
      expect(calls.last.method, 'play');
      expect(calls.last.arguments, {'source': 'cached.flac', 'isFile': true});

      // Simulate native event stream payload for playing + completed.
      await messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'state': 1,
          'positionMs': 55000,
          'durationMs': 162751,
        }),
        (_) {},
      );
      await messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'state': 3,
          'positionMs': 162751,
          'durationMs': 162751,
        }),
        (_) {},
      );
      await tester.pump();

      expect(durations, contains(const Duration(milliseconds: 162751)));
      expect(positions, contains(const Duration(milliseconds: 55000)));
      expect(phases, contains(PlaybackPhase.completed));

      await output.resetDecoder();
      expect(calls.last.method, 'stop');
    },
  );

  testWidgets(
    'mobile UI exposes Audio FX in mini-more menu, player sheet, and fullscreen',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final fxOutput = _FxFakeOutput();
      final backend = _FxTestStudio(fxOutput);
      await launch(tester, backend, size: const Size(390, 844));
      await tapKey(tester, 'track-cloud:101');

      // 1. Mini-more popover shows 音效 · 原声 and updates preset + intensity.
      await tapKey(tester, 'mini-more');
      expect(find.text('音效 · 原声'), findsOneWidget);
      await tester.tap(find.text('音效 · 原声'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('杜比全景音风格'));
      await tester.pumpAndSettle();
      expect(find.text('音效强度'), findsNothing);
      expect(find.text('标准'), findsNothing);
      expect(fxOutput.fxCalls.last, (1, 1.0));

      // 2. PlayerSheet keeps the top-right header uncluttered without sheet-audio-fx.
      await tapKey(tester, 'open-player');
      expect(find.byType(PlayerSheet), findsOneWidget);
      expect(keyed('sheet-audio-fx'), findsNothing);

      // 3. Fullscreen player keeps top-right header clean without audio-fx
      //    (audio FX & quality stay inside the three-dots menu only).
      await tapKey(tester, 'sheet-fullscreen');
      expect(keyed('audio-fx'), findsNothing);
      expect(find.byType(Icon), findsWidgets);
      await tapKey(tester, 'exit-fullscreen');
      await tapKey(tester, 'close-sheet');

      // Verify full player keeps audio-fx hidden on direct StudioController open too.
      final directStudio = StudioController(_FxTestStudio(_FxFakeOutput()));
      addTearDown(directStudio.dispose);
      await directStudio.play(fixtureTracks.first, fixtureTracks);
      expect(directStudio.supportsAudioFx, isTrue);
      late BuildContext host;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      unawaited(openFullPlayer(host, directStudio));
      await tester.pumpAndSettle();
      expect(keyed('audio-fx'), findsNothing);
      await tapKey(tester, 'exit-fullscreen');
    },
  );
}
