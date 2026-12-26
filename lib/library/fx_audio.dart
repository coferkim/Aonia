import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import 'local_player.dart';
import 'native_audio.dart';

/// 跨平台实时音效输出接口（Windows 由 FfiAudioOutput 实现，Android 由 AndroidFxAudioOutput 实现）。
abstract interface class AudioFxOutput {
  /// preset: 0=原声 1=杜比全景音风格 2=7.1全景 3=3D全景
  ///         4=低频++ 5=高频++ 6=人声突出 7=乐器突出
  void setAudioFx(int preset, double intensity);
}

typedef _PlayNative = Int32 Function(Pointer<Utf16> source, Int32 timeoutMs);
typedef _PlayDart = int Function(Pointer<Utf16> source, int timeoutMs);
typedef _VoidNative = Void Function();
typedef _VoidDart = void Function();
typedef _SeekNative = Void Function(Double ms);
typedef _SeekDart = void Function(double ms);
typedef _StateNative = Int32 Function();
typedef _StateDart = int Function();
typedef _DoubleNative = Double Function();
typedef _DoubleDart = double Function();
typedef _PresetNative = Void Function(Int32 preset, Double intensity);
typedef _PresetDart = void Function(int preset, double intensity);

/// 基于 windows/runner 内嵌原生引擎（MediaFoundation 解码 →
/// portable_audio_fx 实时音效 → WASAPI 输出）的播放输出。
class FfiAudioOutput
    implements
        AudioOutput,
        NetworkAudioOutput,
        PlaybackPositionProbe,
        PlaybackRateOutput,
        AudioFxOutput {
  FfiAudioOutput._(this._lib) {
    _play = _lib.lookupFunction<_PlayNative, _PlayDart>('aefx_play');
    _pause = _lib.lookupFunction<_VoidNative, _VoidDart>('aefx_pause');
    _resume = _lib.lookupFunction<_VoidNative, _VoidDart>('aefx_resume');
    _stop = _lib.lookupFunction<_VoidNative, _VoidDart>('aefx_stop');
    _seek = _lib.lookupFunction<_SeekNative, _SeekDart>('aefx_seek_ms');
    _setVolume = _lib.lookupFunction<_SeekNative, _SeekDart>('aefx_set_volume');
    _setRate = _lib.lookupFunction<_SeekNative, _SeekDart>('aefx_set_rate');
    _state = _lib.lookupFunction<_StateNative, _StateDart>('aefx_state');
    _position = _lib.lookupFunction<_DoubleNative, _DoubleDart>(
      'aefx_position_ms',
    );
    _duration = _lib.lookupFunction<_DoubleNative, _DoubleDart>(
      'aefx_duration_ms',
    );
    _setPreset = _lib.lookupFunction<_PresetNative, _PresetDart>(
      'aefx_set_preset',
    );
    _resetFx = _lib.lookupFunction<_VoidNative, _VoidDart>('aefx_reset_fx');
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) => _tick());
  }

  /// Windows 且原生符号可用时返回实例，否则 null（回退 audioplayers）。
  static FfiAudioOutput? tryCreate() {
    if (!Platform.isWindows) return null;
    try {
      final lib = DynamicLibrary.process();
      lib.lookupFunction<_PlayNative, _PlayDart>('aefx_play');
      lib.lookupFunction<_StateNative, _StateDart>('aefx_state');
      return FfiAudioOutput._(lib);
    } catch (_) {
      return null;
    }
  }

  final DynamicLibrary _lib;
  late final _PlayDart _play;
  late final _VoidDart _pause;
  late final _VoidDart _resume;
  late final _VoidDart _stop;
  late final _SeekDart _seek;
  late final _SeekDart _setVolume;
  late final _SeekDart _setRate;
  late final _StateDart _state;
  late final _DoubleDart _position;
  late final _DoubleDart _duration;
  late final _PresetDart _setPreset;
  late final _VoidDart _resetFx;

  Timer? _timer;
  bool _closed = false;
  PlaybackPhase _phase = PlaybackPhase.stopped;
  Duration _lastPosition = Duration.zero;
  Duration _knownDuration = Duration.zero;

  final _phaseController = StreamController<PlaybackPhase>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();

  @override
  Stream<PlaybackPhase> get phase => _phaseController.stream;
  @override
  Stream<Duration> get position => _positionController.stream;
  @override
  Stream<Duration> get duration => _durationController.stream;

  static PlaybackPhase _phaseOf(int state) => switch (state) {
    1 => PlaybackPhase.playing,
    2 => PlaybackPhase.paused,
    3 => PlaybackPhase.completed,
    _ => PlaybackPhase.stopped,
  };

  void _tick() {
    if (_closed) return;
    final phase = _phaseOf(_state());
    final positionMs = _position();
    final durationMs = _duration();
    if (durationMs > 0 && durationMs != _knownDuration.inMilliseconds) {
      _knownDuration = Duration(milliseconds: durationMs.round());
      _durationController.add(_knownDuration);
    }
    if (phase != _phase) {
      _phase = phase;
      _phaseController.add(phase);
    }
    if (phase == PlaybackPhase.playing) {
      final next = Duration(milliseconds: positionMs.round());
      if (next != _lastPosition) {
        _lastPosition = next;
        _positionController.add(next);
      }
    }
  }

  Future<void> _start(String source) async {
    if (_closed) throw const FileSystemException('播放器已关闭');
    _knownDuration = Duration.zero;
    _lastPosition = Duration.zero;
    final native = source.toNativeUtf16();
    int code;
    try {
      // The native decoder opens and primes network streams off the UI thread.
      // Return promptly while the status ticker reports when its WASAPI client
      // becomes ready instead of freezing rapid playlist changes for seconds.
      code = _play(native, 450);
    } finally {
      malloc.free(native);
    }
    if (code < 0) throw const FileSystemException('无法打开音频源');
    // code == 1 表示仍在打开，状态由轮询更新。
    _phase = PlaybackPhase.playing;
    _phaseController.add(_phase);
  }

  @override
  Future<void> playFile(File file) => _start(file.path);
  @override
  Future<void> playUrl(Uri address) => _start(address.toString());
  @override
  Future<void> pause() async {
    _pause();
    _phase = PlaybackPhase.paused;
    _phaseController.add(_phase);
  }

  @override
  Future<void> resume() async {
    _resume();
    _phase = PlaybackPhase.playing;
    _phaseController.add(_phase);
  }

  @override
  Future<void> seek(Duration position) async {
    _seek(position.inMilliseconds.toDouble());
    _resetFx();
    _lastPosition = position;
  }

  @override
  Future<Duration?> decoderPosition() async {
    final ms = _position();
    return ms > 0 ? Duration(milliseconds: ms.round()) : null;
  }

  @override
  Future<void> resetDecoder() async {
    _stop();
    _phase = PlaybackPhase.stopped;
    _phaseController.add(_phase);
  }

  @override
  Future<void> setVolume(double value) async => _setVolume(value.clamp(0, 1));
  @override
  Future<void> setPlaybackRate(double value) async => _setRate(value);
  @override
  void setAudioFx(int preset, double intensity) =>
      _setPreset(preset, intensity.clamp(0, 1));

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _stop();
    await _phaseController.close();
    await _positionController.close();
    await _durationController.close();
  }
}

/// Android 实时音效输出：基于 Media3 ExoPlayer + portable_audio_fx C++20 JNI 引擎。
class AndroidFxAudioOutput
    implements
        AudioOutput,
        NetworkAudioOutput,
        PlaybackPositionProbe,
        PlaybackRateOutput,
        AudioFxOutput {
  AndroidFxAudioOutput({
    this.channel = defaultChannel,
    EventChannel events = defaultEvents,
  }) {
    _eventSub = events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object _) {},
    );
  }

  static const defaultChannel = MethodChannel('aonia/fx-player');
  static const defaultEvents = EventChannel('aonia/fx-player-events');

  /// Android 且原生 portable_audio_fx 动态库可用时返回实例，否则 null（回退 audioplayers）。
  static Future<AndroidFxAudioOutput?> tryCreate({
    MethodChannel channel = defaultChannel,
    EventChannel events = defaultEvents,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final available = await channel.invokeMethod<bool>('available');
      if (available != true) return null;
      return AndroidFxAudioOutput(channel: channel, events: events);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  final MethodChannel channel;
  StreamSubscription<Object?>? _eventSub;
  bool _closed = false;
  PlaybackPhase _phase = PlaybackPhase.stopped;
  Duration _lastPosition = Duration.zero;
  Duration _knownDuration = Duration.zero;

  final _phaseController = StreamController<PlaybackPhase>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();

  @override
  Stream<PlaybackPhase> get phase => _phaseController.stream;
  @override
  Stream<Duration> get position => _positionController.stream;
  @override
  Stream<Duration> get duration => _durationController.stream;

  static PlaybackPhase _phaseOf(int state) => switch (state) {
    1 => PlaybackPhase.playing,
    2 => PlaybackPhase.paused,
    3 => PlaybackPhase.completed,
    _ => PlaybackPhase.stopped,
  };

  void _onEvent(Object? event) {
    if (_closed || event is! Map) return;
    final state = (event['state'] as num?)?.toInt() ?? 0;
    final positionMs = (event['positionMs'] as num?)?.toInt() ?? 0;
    final durationMs = (event['durationMs'] as num?)?.toInt() ?? 0;

    if (durationMs > 0 && durationMs != _knownDuration.inMilliseconds) {
      _knownDuration = Duration(milliseconds: durationMs);
      _durationController.add(_knownDuration);
    }
    final nextPhase = _phaseOf(state);
    if (nextPhase != _phase) {
      _phase = nextPhase;
      _phaseController.add(nextPhase);
    }
    if (nextPhase == PlaybackPhase.playing) {
      final nextPos = Duration(milliseconds: positionMs);
      if (nextPos != _lastPosition) {
        _lastPosition = nextPos;
        _positionController.add(nextPos);
      }
    }
  }

  Future<void> _start(String source, {required bool isFile}) async {
    if (_closed) throw const FileSystemException('播放器已关闭');
    _knownDuration = Duration.zero;
    _lastPosition = Duration.zero;
    try {
      await channel.invokeMethod<int>('play', {
        'source': source,
        'isFile': isFile,
      });
    } on PlatformException catch (error) {
      throw FileSystemException(error.message ?? '无法打开音频源');
    }
    if (_closed) return;
    if (_phase != PlaybackPhase.playing) {
      _phase = PlaybackPhase.playing;
      _phaseController.add(_phase);
    }
  }

  @override
  Future<void> playFile(File file) => _start(file.path, isFile: true);
  @override
  Future<void> playUrl(Uri address) =>
      _start(address.toString(), isFile: false);

  @override
  Future<void> pause() async {
    if (_closed) return;
    await channel.invokeMethod<void>('pause');
    if (_closed) return;
    _phase = PlaybackPhase.paused;
    _phaseController.add(_phase);
  }

  @override
  Future<void> resume() async {
    if (_closed) return;
    await channel.invokeMethod<void>('resume');
    if (_closed) return;
    _phase = PlaybackPhase.playing;
    _phaseController.add(_phase);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_closed) return;
    final ms = position.inMilliseconds < 0 ? 0 : position.inMilliseconds;
    await channel.invokeMethod<void>('seek', ms);
    _lastPosition = Duration(milliseconds: ms);
  }

  @override
  Future<Duration?> decoderPosition() async {
    if (_closed) return null;
    try {
      final ms = await channel.invokeMethod<int>('position');
      return ms != null && ms > 0 ? Duration(milliseconds: ms) : null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> resetDecoder() async {
    if (_closed) return;
    await channel.invokeMethod<void>('stop');
    if (_closed) return;
    _phase = PlaybackPhase.stopped;
    _phaseController.add(_phase);
  }

  @override
  Future<void> setVolume(double value) async {
    if (_closed) return;
    await channel.invokeMethod<void>('setVolume', value.clamp(0.0, 1.0));
  }

  @override
  Future<void> setPlaybackRate(double value) async {
    if (_closed) return;
    await channel.invokeMethod<void>('setRate', value.clamp(0.25, 4.0));
  }

  @override
  void setAudioFx(int preset, double intensity) {
    if (_closed) return;
    unawaited(
      channel
          .invokeMethod<void>('setPreset', {
            'preset': preset,
            'intensity': intensity.clamp(0.0, 1.0),
          })
          .catchError((Object _) {}),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _eventSub?.cancel();
    try {
      await channel.invokeMethod<void>('stop');
    } catch (_) {}
    await _phaseController.close();
    await _positionController.close();
    await _durationController.close();
  }
}
