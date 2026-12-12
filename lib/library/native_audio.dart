import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import 'local_music_library.dart';
import 'local_player.dart';
import 'playback_clock.dart';

Future<LocalPlayer> openLocalPlayer() async {
  final root = await getApplicationSupportDirectory();
  return LocalPlayer(
    LocalMusicLibrary(Directory.fromUri(root.uri.resolve('music/'))),
    NativeAudioOutput(),
    selectAudioFiles,
  );
}

Future<List<AudioImport>> selectAudioFiles() async {
  const audio = XTypeGroup(
    label: '音频',
    extensions: [
      'mp3',
      'm4a',
      'aac',
      'flac',
      'wav',
      'ogg',
      'opus',
      'aif',
      'aiff',
      'wma',
    ],
    mimeTypes: ['audio/*'],
    uniformTypeIdentifiers: ['public.audio'],
  );
  final files = await openFiles(
    acceptedTypeGroups: [audio],
    confirmButtonText: '导入',
  );
  return [
    for (final file in files)
      AudioImport(file.name, file.openRead, originalFile: File(file.path)),
  ];
}

abstract interface class NetworkAudioOutput {
  Future<void> playUrl(Uri address);
}

@visibleForTesting
final androidPlaybackContext = AudioContext(
  android: const AudioContextAndroid(
    stayAwake: true,
    audioFocus: AndroidAudioFocus.none,
  ),
);

class NativeAudioOutput
    implements
        AudioOutput,
        NetworkAudioOutput,
        PlaybackPositionProbe,
        PlaybackRateOutput {
  NativeAudioOutput() {
    if (Platform.isWindows || Platform.isAndroid) {
      _engine.positionUpdater = PlaybackClock(
        _engine.getCurrentPosition,
        interval: Duration(milliseconds: Platform.isAndroid ? 150 : 100),
      );
    }
  }
  final _engine = AudioPlayer();
  @override
  Stream<PlaybackPhase> get phase => _engine.onPlayerStateChanged.map(
    (state) => switch (state) {
      PlayerState.playing => PlaybackPhase.playing,
      PlayerState.paused => PlaybackPhase.paused,
      PlayerState.completed => PlaybackPhase.completed,
      PlayerState.stopped || PlayerState.disposed => PlaybackPhase.stopped,
    },
  );
  @override
  Stream<Duration> get position => _engine.onPositionChanged;
  @override
  Stream<Duration> get duration => _engine.onDurationChanged;
  @override
  Future<void> playFile(File file) =>
      _engine.play(DeviceFileSource(file.path), ctx: _context);
  AudioContext? get _context =>
      Platform.isAndroid ? androidPlaybackContext : null;
  @override
  Future<void> playUrl(Uri address) =>
      _engine.play(UrlSource(address.toString()), ctx: _context);
  @override
  Future<void> pause() => _engine.pause();
  @override
  Future<void> resume() => _engine.resume();
  @override
  Future<Duration?> decoderPosition() => _engine.getCurrentPosition();
  @override
  Future<void> resetDecoder() => _engine.release();
  @override
  Future<void> seek(Duration position) => _engine.seek(position);
  @override
  Future<void> setVolume(double value) => _engine.setVolume(value);
  @override
  Future<void> setPlaybackRate(double value) => _engine.setPlaybackRate(value);
  @override
  Future<void> close() => _engine.dispose();
}
