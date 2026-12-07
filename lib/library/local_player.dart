import 'dart:io';

import 'local_music_library.dart';

export 'local_music_library.dart' show AudioImport;

enum PlaybackPhase { stopped, playing, paused, completed }

abstract interface class PlaybackPositionProbe {
  Future<Duration?> decoderPosition();
  Future<void> resetDecoder();
}

abstract interface class PlaybackRateOutput {
  Future<void> setPlaybackRate(double rate);
}

abstract interface class AudioOutput {
  Stream<PlaybackPhase> get phase;
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Future<void> playFile(File file);
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> setVolume(double value);
  Future<void> close();
}

class LocalPlayer {
  LocalPlayer(this.library, this.output, this.pick);
  final LocalMusicLibrary library;
  final AudioOutput output;
  final Future<List<AudioImport>> Function() pick;
  LocalTrack? _current;
  LocalTrack? get current => _current;
  Future<void> _pending = Future.value();
  Future<void>? _closing;

  Future<List<LocalTrack>> importSelection() async {
    if (_closing != null) throw StateError('播放器已关闭');
    final files = await pick();
    return [
      for (final file in files)
        await library.importAudio(
          file.name,
          file.openRead,
          originalFile: file.originalFile,
        ),
    ];
  }

  Future<void> _schedule(Future<void> Function() operation) {
    if (_closing != null) return Future.error(StateError('播放器已关闭'));
    final task = _pending.then((_) => operation());
    _pending = task.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return task;
  }

  Future<void> play(LocalTrack track) => _schedule(() async {
    final uri = await library.audioUri(track);
    if (uri == null) throw const FileSystemException('本地音频不存在');
    await output.playFile(File.fromUri(uri));
    _current = track;
  });

  Future<void> pause() => _schedule(() async {
    if (_current != null) await output.pause();
  });
  Future<void> resume() => _schedule(() async {
    if (_current != null) await output.resume();
  });
  Future<void> seek(Duration position) => _schedule(() async {
    if (_current != null) {
      await output.seek(position.isNegative ? Duration.zero : position);
    }
  });
  Future<void> close() => _closing ??= _pending.whenComplete(() async {
    _current = null;
    await output.close();
  });
}
