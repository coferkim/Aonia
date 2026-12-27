import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../library/fx_audio.dart';
import '../library/local_music_library.dart';
import '../library/local_player.dart';
import '../features/social.dart';
import 'accounts.dart';
import 'backend.dart';
import 'lyrics.dart';
import 'media_cache.dart';
import 'playback_memory.dart';
import 'recent_history.dart';
import 'search_history.dart';
import 'profile_covers.dart';
import 'song_download.dart';
import 'spatial.dart';
import 'thread_reads.dart';
import 'together.dart';
import 'stream_options.dart';
import 'track.dart';

export 'playback_memory.dart' show QueueMode;

typedef Timeline = ({Duration position, Duration total});
typedef LyricRequestKey = (String, CloudLyricSource?, int);

enum RoomPlaybackResult { synced, skipped, unavailable, transientError }

/// Fill the short gaps between audio samples while a lyric view is attached.
/// Never write estimated positions back to playback, history or the scrubber.
class _LyricClock extends ValueNotifier<Timeline> {
  _LyricClock(this.studio) : super(studio.timeline.value);
  final StudioController studio;
  Timer? _pulse;
  Duration? _lastSample;
  int _cadence = 0;
  bool _attached = false;
  bool _foreground = true;
  AppLifecycleListener? _lifecycle;
  late bool _playing;
  late double _speed;
  Duration _offset = Duration.zero;
  String? _trackId;

  @override
  void addListener(VoidCallback listener) {
    if (!_attached) {
      _attached = true;
      final state = WidgetsBinding.instance.lifecycleState;
      _foreground =
          state == null ||
          state == AppLifecycleState.resumed ||
          state == AppLifecycleState.inactive;
      _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
      studio.timeline.addListener(_sample);
      studio.addListener(_status);
      _reset();
    }
    super.addListener(listener);
  }

  void _onLifecycle(AppLifecycleState state) {
    final foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _pulse?.cancel();
    _pulse = null;
    if (foreground) _reset();
  }

  void _status() {
    if (_playing != studio.playing ||
        _trackId != studio.current?.id ||
        _offset != studio.lyricShift ||
        _speed != studio.effectiveSpeed ||
        studio.switchingTrack) {
      _reset();
    }
  }

  void _reset() {
    _pulse?.cancel();
    _playing = studio.playing;
    _speed = studio.effectiveSpeed;
    _offset = studio.lyricShift;
    _trackId = studio.current?.id;
    _lastSample = null;
    _cadence = 0;
    final tick = studio.timeline.value;
    value = (position: tick.position + _offset, total: tick.total);
  }

  void _sample() {
    _pulse?.cancel();
    final tick = studio.timeline.value;
    // The detached player can still be visible with the main window hidden.
    // Forward real samples then, without running an interpolation timer.
    if (!_foreground) {
      value = (position: tick.position + _offset, total: tick.total);
      return;
    }
    final prev = _lastSample;
    // A late sample can land behind an interpolated syllable, even when the
    // decoder is advancing. Hold the display until it catches up. Explicit
    // seeks, track changes and offset adjustments re-anchor via _reset.
    final continuous =
        _playing &&
        !studio.switchingTrack &&
        prev != null &&
        tick.position >= prev - const Duration(milliseconds: 80);
    final floor = continuous ? value.position : null;
    void publish(Duration position) {
      final shifted = position + _offset;
      value = (
        position: floor != null && shifted < floor ? floor : shifted,
        total: tick.total,
      );
    }

    _lastSample = continuous && tick.position < prev ? prev : tick.position;
    publish(tick.position);
    if (!_playing || prev == null || studio.switchingTrack || !_attached) {
      return;
    }
    final delta = ((tick.position - prev).inMilliseconds / _speed).round();
    // A jump, backwards seek or a stall must re-anchor without extrapolation.
    if (delta < 32 || delta > 410) {
      _cadence = 0;
      return;
    }
    final limit = (delta + 12).clamp(50, 365);
    _cadence = _cadence == 0 ? limit : math.min(limit, _cadence + 30);
    final interval =
        StudioController.lyricPulseInterval?.call() ??
        const Duration(milliseconds: 20);
    final intervalUs = math.max(1000, interval.inMicroseconds);
    _pulse = Timer.periodic(Duration(microseconds: intervalUs), (timer) {
      final elapsedUs = timer.tick * intervalUs;
      final elapsedMs = elapsedUs / 1000.0;
      if (elapsedMs >= _cadence || !_playing || !_attached) {
        timer.cancel();
        return;
      }
      final position =
          tick.position + Duration(microseconds: (elapsedUs * _speed).round());
      if (tick.total > Duration.zero && position >= tick.total) {
        timer.cancel();
        return;
      }
      publish(position);
    });
  }

  void _detach() {
    if (!_attached) return;
    _attached = false;
    _pulse?.cancel();
    _lifecycle?.dispose();
    _lifecycle = null;
    studio.timeline.removeListener(_sample);
    studio.removeListener(_status);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _detach();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }
}

class StudioController extends ChangeNotifier {
  static Duration Function()? lyricPulseInterval;
  StudioController(this.backend, {PlaybackMemory? memory})
    : memory = memory ?? (backend is NativeStudio ? backend.memory : null) {
    final native = backend;
    if (native is NativeStudio) native.onSignedOut = _signedOut;
    addListener(together.playbackChanged);
    _events.addAll([
      backend.output.phase.listen(_onPhase, onError: _streamError),
      backend.output.position.listen((value) {
        if (!_closed && !_restored && !_switching) {
          // Network backed cloud-disk streams can report the decoder's old
          // position for a few frames after seek() resolves. Keep that stale
          // sample from pulling the lyric clock back to the pre-seek line.
          final guard = _seekGuardPosition;
          if (guard != null) {
            if (DateTime.now().isBefore(_seekGuardUntil) &&
                (value - guard).abs() > const Duration(milliseconds: 700)) {
              return;
            }
            _seekGuardPosition = null;
          }
          timeline.value = (position: value, total: timeline.value.total);
          _observeListening(value);
          final bucket = value.inSeconds ~/ 5;
          if (current != null && !_switching && bucket != _checkpoint) {
            _checkpoint = bucket;
            unawaited(flush());
          }
        }
      }, onError: _streamError),
      backend.output.duration.listen((value) {
        if (!_closed && !_switching && value > Duration.zero) {
          timeline.value = (position: timeline.value.position, total: value);
        }
      }, onError: _streamError),
    ]);
  }
  final StudioBackend backend;
  LyricRequestKey? _lyricKey;
  Future<String>? _lyrics;
  bool lyricTranslation = true;
  String? _translatedTrackId;
  bool _hasLyricTranslation = false;
  bool get hasLyricTranslation =>
      current != null &&
      _translatedTrackId == current!.id &&
      _hasLyricTranslation;

  void setLyricTranslation(bool value) {
    if (lyricTranslation == value) return;
    lyricTranslation = value;
    _changed();
    unawaited(flush());
  }

  void toggleLyricTranslation() => setLyricTranslation(!lyricTranslation);

  // Corrections belong to a recording, never a title or a playlist.
  final _lyricOffsets = <String, int>{};
  int get lyricOffsetMs => _lyricOffsets[current?.id] ?? 0;
  Duration get lyricShift =>
      Duration(milliseconds: lyricOffsetMs) +
      (backend is NativeStudio
          ? (backend as NativeStudio).trialStart
          : Duration.zero);
  Future<void> seekLyric(Duration time) => seek(time - lyricShift);

  void setLyricOffset(int ms) {
    final id = current?.id;
    final next = ms.clamp(-15000, 15000);
    if (id == null || lyricOffsetMs == next) return;
    _lyricOffsets.remove(id);
    if (next != 0) {
      if (_lyricOffsets.length >= 500) {
        _lyricOffsets.remove(_lyricOffsets.keys.first);
      }
      _lyricOffsets[id] = next;
    }
    _changed();
    unawaited(flush());
  }

  LyricRequestKey lyricKeyFor(StudioTrack track) => (
    track.id,
    track.cloudLyricSource,
    track.isLocal ? libraryRevision.value : accountRevision,
  );

  Future<String> lyricsFor(StudioTrack track, {bool retry = false}) {
    final key = lyricKeyFor(track);
    if (_lyricKey != key || retry || _lyrics == null) {
      _lyricKey = key;
      if (track.id == current?.id && _hasLyricTranslation) {
        _translatedTrackId = track.id;
        _hasLyricTranslation = false;
      }
      final future = backend.lyrics(track);
      _lyrics = future;
      unawaited(
        future.then((raw) {
          if (_closed ||
              !identical(_lyrics, future) ||
              lyricKeyFor(track) != key) {
            return;
          }
          final available = hasChineseTranslation(parseLyrics(raw));
          final changed =
              _translatedTrackId != track.id ||
              _hasLyricTranslation != available;
          _translatedTrackId = track.id;
          _hasLyricTranslation = available;
          if (changed && track.id == current?.id) _changed();
        }, onError: (Object _) {}),
      );
    }
    return _lyrics!;
  }

  final PlaybackMemory? memory;
  late final recentHistory = RecentHistory(memory?.store.file.parent);
  late final searchHistory = SearchHistory(memory?.store.file.parent);
  late final profileCovers = ProfileCovers(memory?.store.file.parent);
  late final threadReads = ThreadReads(memory?.store.file.parent);
  late final accounts = AccountManager(
    this,
    directory: memory?.store.file.parent,
  );
  late final together = Together(this);
  QueueMode mode = QueueMode.sequential;
  bool privateFm = false, _restored = false;
  int _source = 0, _checkpoint = -1;
  final _draw = math.Random();
  final _bag = <String>[],
      _history = <String>[],
      _upNext = <String>[],
      _reserve = <StudioTrack>[];
  Future<void> _fmFills = Future.value();
  Future<void> _backgroundTasks = Future.value();
  Future<void> _shutdown = Future.value();

  Future<void> flush() async {
    if (_closed) {
      await _shutdown;
      return;
    }
    if (!ready || memory == null || _switching) return;
    try {
      await memory!.write(
        queue,
        current,
        timeline.value.position,
        mode,
        privateFm,
        quality: quality,
        speed: speed,
        fx: fxPreset,
        fxIntensity: fxIntensity,
        volume: volume.value,
        lyricTranslation: lyricTranslation,
        lyricOffsets: _lyricOffsets,
        downloadDirectory: _downloadDirectory,
      );
    } on Exception {
      if (!_closed && notice != '播放记录未能保存') _say('播放记录未能保存');
    }
  }

  void setMode(QueueMode next) {
    if (mode == next) return;
    mode = next;
    _bag.clear();
    _history.clear();
    unawaited(flush());
    _changed();
  }

  void _signedOut() {
    unawaited(onAccountSwitched(syncAccounts: true));
  }

  Future<void> onAccountSwitched({bool syncAccounts = false}) async {
    if (_closed) return;
    ++_source;
    privateFm = false;
    _reserve.clear();
    _bag.clear();
    _history.clear();
    await _command(() async {
      if (playing) await backend.output.pause();
      queue = [];
      current = null;
      phase = PlaybackPhase.stopped;
      cloudFavoriteIds.clear();
      _restored = false;
      timeline.value = (position: Duration.zero, total: Duration.zero);
      await flush();
      if (!_closed) refreshAccount(syncAccounts: syncAccounts);
      _changed();
    });
  }

  final libraryRevision = ValueNotifier(0);
  Future<SocialUser?>? _viewer;
  Future<SocialUser?> get viewer =>
      _viewer ??= SocialApi(backend.runFeature).me();
  Future<AccountPlaylists>? _library;
  Future<AccountPlaylists> get library =>
      _library ??= SocialApi(backend.runFeature)
          .accountPlaylists(account: viewer);
  void refreshLibrary() {
    if (_closed) return;
    _library = null;
    libraryRevision.value++;
  }

  /// 本机曲库；仅在底层为 NativeStudio 且已挂载时可用。
  LocalMusicLibrary? get localLibrary =>
      backend is NativeStudio ? (backend as NativeStudio).localLibrary : null;

  /// 本地曲库或本地歌单集合发生变化后调用，复用云端歌单刷新信号。
  void localLibraryChanged() {
    unawaited(refreshLocalFavorites());
    refreshLibrary();
  }

  bool _enrichingLocalLibrary = false;

  Future<bool> enrichLocalTrack(StudioTrack track, {bool force = false}) async {
    if (!track.isLocal || _closed) return false;
    final native = backend;
    final library = localLibrary;
    if (native is! NativeStudio || library == null) return false;
    final updated = await native.enrichLocalTrack(track.id, force: force);
    if (!updated || _closed) return false;
    await _syncLocalTrackInQueue(track.id);
    localLibraryChanged();
    return true;
  }

  Future<int> enrichMissingLocalTracks({bool force = false}) async {
    if (_closed || _enrichingLocalLibrary) return 0;
    final native = backend;
    final library = localLibrary;
    if (native is! NativeStudio || library == null) return 0;
    _enrichingLocalLibrary = true;
    var count = 0;
    try {
      final all = await library.tracks();
      final targets = [
        for (final track in all)
          if (force || track.needsMetadataEnrichment) track,
      ];
      for (final track in targets) {
        if (_closed) break;
        if (await native.enrichLocalTrack(track.id, force: force)) {
          count++;
          await _syncLocalTrackInQueue(track.id);
          localLibraryChanged();
        }
      }
    } finally {
      _enrichingLocalLibrary = false;
    }
    return count;
  }

  Future<void> _syncLocalTrackInQueue(String id) async {
    final library = localLibrary;
    if (library == null || _closed) return;
    final fresh = await library.track(id);
    if (fresh == null || _closed) return;
    final refreshed = StudioTrack.fromCloud(fresh.song);
    if (refreshed == null) return;
    var dirty = false;
    if (current?.id == id) {
      current = refreshed;
      dirty = true;
    }
    if (queue.any((item) => item.id == id)) {
      queue = List.unmodifiable([
        for (final item in queue) item.id == id ? refreshed : item,
      ]);
      dirty = true;
    }
    if (dirty) {
      _changed();
      unawaited(flush());
    }
  }

  Future<bool> deleteLocalTrack(StudioTrack track) async {
    if (!track.isLocal) return false;
    final library = localLibrary;
    if (library == null) return false;
    final removed = await library.deleteTrack(track.id);
    if (!removed || _closed) return removed;
    localFavoriteIds.remove(track.id);
    await _command(() async {
      final wasCurrent = current?.id == track.id;
      final oldIndex = queue.indexWhere((item) => item.id == track.id);
      final remaining = [
        for (final item in queue)
          if (item.id != track.id) item,
      ];
      _bag.remove(track.id);
      _history.removeWhere((id) => id == track.id);
      _upNext.removeWhere((id) => id == track.id);
      if (wasCurrent) {
        if (playing) await backend.output.pause();
        if (remaining.isEmpty) {
          queue = const [];
          current = null;
          phase = PlaybackPhase.stopped;
          _restored = false;
          timeline.value = (position: Duration.zero, total: Duration.zero);
          await flush();
          _changed();
        } else {
          final nextTrack = remaining[oldIndex.clamp(0, remaining.length - 1)];
          queue = List.unmodifiable(remaining);
          current = nextTrack;
          _restored = true;
          phase = PlaybackPhase.paused;
          timeline.value = (position: Duration.zero, total: nextTrack.duration);
          await flush();
          _changed();
        }
      } else if (remaining.length != queue.length) {
        queue = List.unmodifiable(remaining);
        await flush();
        _changed();
      }
    });
    localLibraryChanged();
    notifyUser('已从本地音乐移除《${track.title}》');
    return true;
  }

  Future<int> deleteLocalTracks(Iterable<StudioTrack> tracks) async {
    final library = localLibrary;
    if (library == null || _closed) return 0;
    final targets = [
      for (final track in tracks)
        if (track.isLocal) track,
    ];
    if (targets.isEmpty) return 0;
    final removedIds = <String>{};
    for (final track in targets) {
      if (await library.deleteTrack(track.id)) {
        removedIds.add(track.id);
        localFavoriteIds.remove(track.id);
      }
    }
    if (removedIds.isEmpty || _closed) return 0;
    await _command(() async {
      final wasCurrent = current != null && removedIds.contains(current!.id);
      final oldIndex = current == null
          ? 0
          : queue.indexWhere((item) => item.id == current!.id);
      final remaining = [
        for (final item in queue)
          if (!removedIds.contains(item.id)) item,
      ];
      _bag.removeWhere(removedIds.contains);
      _history.removeWhere(removedIds.contains);
      _upNext.removeWhere(removedIds.contains);
      if (wasCurrent) {
        if (playing) await backend.output.pause();
        if (remaining.isEmpty) {
          queue = const [];
          current = null;
          phase = PlaybackPhase.stopped;
          _restored = false;
          timeline.value = (position: Duration.zero, total: Duration.zero);
        } else {
          final nextTrack = remaining[oldIndex.clamp(0, remaining.length - 1)];
          queue = List.unmodifiable(remaining);
          current = nextTrack;
          _restored = true;
          phase = PlaybackPhase.paused;
          timeline.value = (position: Duration.zero, total: nextTrack.duration);
        }
        await flush();
        _changed();
      } else if (remaining.length != queue.length) {
        queue = List.unmodifiable(remaining);
        await flush();
        _changed();
      }
    });
    localLibraryChanged();
    notifyUser('已从本地音乐移除 ${removedIds.length} 首歌曲');
    return removedIds.length;
  }

  Future<int> enrichLocalTracks(
    Iterable<StudioTrack> tracks, {
    bool force = true,
  }) async {
    if (_closed || _enrichingLocalLibrary) return 0;
    final native = backend;
    final library = localLibrary;
    if (native is! NativeStudio || library == null) return 0;
    final targets = [
      for (final track in tracks)
        if (track.isLocal) track,
    ];
    if (targets.isEmpty) return 0;
    _enrichingLocalLibrary = true;
    var count = 0;
    try {
      for (final track in targets) {
        if (_closed) break;
        if (await native.enrichLocalTrack(track.id, force: force)) {
          count++;
          await _syncLocalTrackInQueue(track.id);
          localLibraryChanged();
        }
      }
    } finally {
      _enrichingLocalLibrary = false;
    }
    return count;
  }

  Future<void> refreshLocalFavorites() async {
    final library = localLibrary;
    if (library == null || _closed) return;
    try {
      localFavoriteIds = {
        for (final track in await library.tracks(favoritesOnly: true)) track.id,
      };
    } catch (_) {
      return;
    }
    if (!_closed) _changed();
  }

  void refreshAccount({bool syncAccounts = true}) {
    if (_closed) return;
    _resetListening();
    _viewer = null;
    ++_likesRevision;
    _likeSync = null;
    _likesOwner = null;
    cloudFavoriteIds.clear();
    unawaited(_syncLikes());
    if (syncAccounts) unawaited(accounts.syncCurrent());
    unawaited(together.start());
    refreshLibrary();
    _changed();
  }

  void notifyUser(String message) {
    if (!_closed) _say(message);
  }

  String? _downloadQuality;
  String get preferredDownloadQuality => _downloadQuality ?? quality;
  set preferredDownloadQuality(String value) {
    if (downloadQualities.containsKey(value)) _downloadQuality = value;
  }

  String? _downloadDirectory;
  String? get downloadDirectory => _downloadDirectory;
  Future<void> setDownloadDirectory(String? path) async {
    final trimmed = path?.trim();
    final next = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (_downloadDirectory == next) return;
    _downloadDirectory = next;
    _changed();
    await flush();
  }

  final downloadProgress = ValueNotifier<SongDownloadProgress?>(null);
  DownloadCancelToken? _activeDownloadCancel;
  Timer? _downloadDismissTimer;

  DownloadCancelToken beginDownload() {
    _downloadDismissTimer?.cancel();
    _downloadDismissTimer = null;
    final token = DownloadCancelToken();
    _activeDownloadCancel = token;
    return token;
  }

  void updateDownloadProgress(
    SongDownloadProgress? progress, {
    bool autoDismiss = false,
  }) {
    if (_closed) return;
    _downloadDismissTimer?.cancel();
    _downloadDismissTimer = null;
    downloadProgress.value = progress;
    if (progress == null || !progress.active) {
      _activeDownloadCancel = null;
    }
    if (autoDismiss && progress != null) {
      _downloadDismissTimer = Timer(const Duration(milliseconds: 2600), () {
        if (!_closed && identical(downloadProgress.value, progress)) {
          downloadProgress.value = null;
        }
      });
    }
  }

  void cancelActiveDownload() {
    _activeDownloadCancel?.cancel();
  }

  String get quality => backend is QualityPlayback
      ? (backend as QualityPlayback).quality
      : 'standard';
  String? get streamLevel => backend is QualityPlayback
      ? (backend as QualityPlayback).streamLevel
      : null;
  bool get trial =>
      backend is QualityPlayback && (backend as QualityPlayback).trial;
  Future<void> changeQuality(String level) => _command(() async {
    final player = backend;
    if (player is! QualityPlayback || !qualityNames.containsKey(level)) {
      throw const StudioError('不支持此音源');
    }
    final output = player as QualityPlayback;
    if (output.quality == level && !trial && streamLevel == level) {
      return;
    }
    final track = current, position = timeline.value.position, resume = playing;
    if (track != null && !_restored) {
      _cacheSeeking = true;
      try {
        await output.playAtQuality(track, level, requireMatch: true);
        if (_closed) return;
        await _applyRate();
        await backend.output.seek(position);
        if (!resume) await backend.output.pause();
        phase = resume ? PlaybackPhase.playing : PlaybackPhase.paused;
      } finally {
        _resetListening();
        _cacheSeeking = false;
      }
    }
    output.quality = level;
    _prefetchSpatial();
    _changed();
    unawaited(flush());
  });
  double speed = 1;
  double get effectiveSpeed => together.room == null ? speed : 1;
  bool get supportsPlaybackRate => backend.output is PlaybackRateOutput;

  int fxPreset = 0;
  // Older sessions may contain a lower intensity. Always apply the strong preset.
  double get fxIntensity => 1.0;
  bool get supportsAudioFx => backend.output is AudioFxOutput;
  void setAudioFx(int preset) {
    if (!supportsAudioFx) return;
    fxPreset = preset;
    (backend.output as AudioFxOutput).setAudioFx(preset, fxIntensity);
    _changed();
    unawaited(flush());
  }

  Future<void> _applyRate() async {
    final output = backend.output;
    if (output is PlaybackRateOutput) {
      await (output as PlaybackRateOutput).setPlaybackRate(effectiveSpeed);
    }
  }

  void roomSpeedChanged() {
    if (!supportsPlaybackRate || speed == 1) return;
    unawaited(
      _command(() async {
        if (current != null && !_restored) await _applyRate();
        _changed();
      }),
    );
  }

  Future<void> setPlaybackRate(double value) => _command(() async {
    if (!playbackSpeeds.contains(value)) {
      throw const StudioError('不支持此播放速度');
    }
    if (!supportsPlaybackRate) {
      throw const StudioError('当前音频设备不支持倍速播放');
    }
    if (together.room != null) throw const StudioError('一起听固定为 1 倍速');
    final previous = speed;
    speed = value;
    try {
      if (current != null && !_restored) await _applyRate();
    } catch (_) {
      speed = previous;
      rethrow;
    }
    if (_closed) return;
    _changed();
    unawaited(flush());
  });

  MediaCache? get mediaCache => _caching?.mediaCache;
  MediaCaching? get _caching =>
      backend is MediaCaching ? backend as MediaCaching : null;
  SpatialProcessor? get spatial =>
      backend is NativeStudio ? (backend as NativeStudio).spatial : null;
  bool get spatialEnabled => spatial?.enabled ?? false;

  void setSpatial(bool value) {
    final processor = spatial;
    if (processor == null || processor.enabled == value) return;
    processor.setEnabled(value);
    final track = current, position = timeline.value.position;
    if (track != null && !_restored) {
      final resume = playing;
      unawaited(
        _command(() async {
          await _select(track, queue, resumeAt: position);
          if (!resume) await backend.output.pause();
        }),
      );
    } else {
      _prefetchSpatial();
    }
    _changed();
  }

  void _prefetchSpatial() {
    final native = backend;
    final processor = spatial;
    if (native is! NativeStudio ||
        processor == null ||
        !processor.enabled ||
        queue.isEmpty) {
      return;
    }
    native.prefetchSpatial(queue, quality);
  }

  int _spatialPlaylistRevision = 0;

  /// 读取选中的在线歌单，把曲目加入后台补算队列。
  Future<void> syncSpatialPlaylists(Map<String, String> lists) async {
    final native = backend;
    if (native is! NativeStudio || !native.spatial.enabled) return;
    final revision = ++_spatialPlaylistRevision;
    if (lists.isEmpty) return;
    final api = SocialApi(backend.runFeature);
    for (final entry in lists.entries) {
      try {
        final contents = await api.openPlaylist(
          SocialPlaylist(entry.key, entry.value, null, 0),
        );
        if (_closed ||
            revision != _spatialPlaylistRevision ||
            !native.spatial.enabled) {
          return;
        }
        native.prefetchSpatial(contents.tracks, quality);
      } catch (_) {
        // 未登录或歌单不可读时跳过，其余歌单继续补算。
      }
    }
  }

  Duration? _cachePosition;
  Duration _heard = Duration.zero;
  Duration _unreportedHeard = Duration.zero;
  StudioTrack? _heardTrack;
  Duration _heardTotal = Duration.zero;
  String? _heardLevel;
  int _heardAccount = -1;
  bool _cacheSeeking = false;
  Duration? _seekGuardPosition;
  DateTime _seekGuardUntil = DateTime.fromMillisecondsSinceEpoch(0);

  void _resetListening({bool report = false, bool completed = false}) {
    if (report) _flushListeningReport(completed: completed);
    _cachePosition = null;
    _heard = Duration.zero;
    _unreportedHeard = Duration.zero;
    _heardTrack = null;
    _heardTotal = Duration.zero;
    _heardLevel = null;
    _heardAccount = -1;
  }

  void _flushListeningReport({required bool completed, int minSeconds = 10}) {
    final track = _heardTrack;
    final seconds = _unreportedHeard.inSeconds;
    final total = _heardTotal.inSeconds;
    final level = _heardLevel;
    final account = _heardAccount;
    if (track == null ||
        track.isLocal ||
        seconds < minSeconds ||
        account != accountRevision) {
      return;
    }
    _unreportedHeard = Duration.zero;
    _backgroundTasks = Future.wait<void>([
      _backgroundTasks,
      _submitListeningReport(
        track: track,
        playedSeconds: seconds,
        totalSeconds: total,
        level: level,
        account: account,
        completed: completed,
      ),
    ]);
  }

  Future<void> _submitListeningReport({
    required StudioTrack track,
    required int playedSeconds,
    required int totalSeconds,
    required String? level,
    required int account,
    required bool completed,
  }) async {
    try {
      final user = await viewer;
      if (user == null || account != accountRevision) return;
      await SocialApi(backend.runFeature).reportPlay(
        songId: track.remoteId,
        playedSeconds: playedSeconds,
        totalSeconds: totalSeconds > 0
            ? totalSeconds
            : track.duration.inSeconds,
        level: level,
        completed: completed,
      );
    } catch (_) {
      // Listening telemetry must never disrupt playback.
    }
  }

  void _observeListening(Duration position) {
    final track = current;
    if (track == null || trial || !playing || _switching || _cacheSeeking) {
      return;
    }
    final previous = _cachePosition;
    _cachePosition = position;
    if (previous == null) return;
    final step = position - previous;
    // Sample decoded progress. A skipped interval or a seek cannot qualify a song.
    // Allow up to 3.5s per tick so 2.0x playback speed still counts cleanly.
    if (step <= Duration.zero || step > const Duration(milliseconds: 3500)) {
      return;
    }
    final before = _heard.inSeconds;
    _heard += step;
    if (!track.isLocal) {
      if (_heardTrack?.id != track.id || _heardAccount != accountRevision) {
        _heardTrack = track;
        _heardAccount = accountRevision;
        _unreportedHeard = Duration.zero;
      }
      _heardTotal = timeline.value.total > Duration.zero
          ? timeline.value.total
          : track.duration;
      _heardLevel = streamLevel ?? quality;
      _unreportedHeard += step;
    }
    final player = _caching;
    if (player != null && _heard.inSeconds > before) {
      final level = player.cacheStreamFor(track);
      if (level != null) {
        unawaited(
          player.mediaCache.consider(
            track,
            level,
            _heard,
            favorite: liked(track),
          ),
        );
      }
    }
  }

  final volume = ValueNotifier(1.0);
  Future<void>? _volumeWrite;
  double _appliedVolume = 1;
  Future<void> setVolume(double value) {
    if (_closed || !value.isFinite) return Future.value();
    volume.value = value.clamp(0, 1);
    return _volumeWrite ??= _applyVolume().whenComplete(
      () => _volumeWrite = null,
    );
  }

  Future<void> _applyVolume() async {
    var changed = false;
    while (!_closed && volume.value != _appliedVolume) {
      final target = volume.value;
      try {
        await backend.output.setVolume(target);
        _appliedVolume = target;
        changed = true;
      } catch (_) {
        if (!_closed) {
          volume.value = _appliedVolume;
          _say('音量调整失败');
        }
        return;
      }
    }
    if (changed && !_closed) unawaited(flush());
  }

  final timeline = ValueNotifier<Timeline>((
    position: Duration.zero,
    total: Duration.zero,
  ));
  late final _lyricClock = _LyricClock(this);
  ValueNotifier<Timeline> get lyricTimeline => _lyricClock;
  final _events = <StreamSubscription<dynamic>>[];
  List<StudioTrack> queue = [];
  Set<String> cloudFavoriteIds = {};
  Set<String> localFavoriteIds = {};
  StudioTrack? current;
  PlaybackPhase phase = PlaybackPhase.stopped;
  bool ready = false, _closed = false;
  StudioTrack? _preparingTrack;
  StudioTrack? get preparingTrack => _preparingTrack;
  bool get _switching => _preparingTrack != null;
  String? loadError;
  int noticeNumber = 0;
  String notice = '';
  Future<void> _commands = Future.value(), _writes = Future.value();
  bool get playing => phase == PlaybackPhase.playing;
  bool get switchingTrack => _switching;
  bool _advancingQueue = false;
  bool get advancingQueue => _advancingQueue;
  Future<void> togglePlayback() => _command(() => _setPlaying(!playing));

  Future<void> setSystemPlaying(bool wantPlay) =>
      _command(() => _setPlaying(wantPlay));

  bool _blockUnsyncableInRoom(StudioTrack track, {bool nextOnly = false}) {
    if (together.room == null || track.canSyncTogether) return false;
    if (track.isCloudDisk) {
      _say(
        nextOnly
            ? '一起听房间暂不支持将云盘歌曲添加到下一首，请先结束一起听或选择在线歌曲'
            : '一起听房间暂不支持播放云盘歌曲，请先结束一起听或选择在线歌曲',
      );
    } else {
      _say(
        nextOnly
            ? '一起听房间暂不支持将本地音乐添加到下一首，请先结束一起听或选择在线歌曲'
            : '一起听房间仅支持同步在线歌曲，请先结束一起听后再播放本地音乐',
      );
    }
    return true;
  }

  Future<void> pauseForRoom() => _command(() async {
    _roomPlayback = true;
    try {
      await _setPlaying(false);
    } finally {
      _roomPlayback = false;
    }
  });

  Future<void> _setPlaying(bool wantPlay) async {
    final track = current;
    if (track == null || wantPlay == playing) return;
    if (wantPlay && !_roomPlayback && _blockUnsyncableInRoom(track)) return;
    if (wantPlay &&
        (_restored ||
            phase == PlaybackPhase.stopped ||
            phase == PlaybackPhase.completed)) {
      await _select(
        track,
        queue,
        resumeAt: _restored ? timeline.value.position : null,
      );
    } else if (wantPlay) {
      final position = timeline.value.position;
      try {
        await backend.output.resume();
      } on Exception {
        await _select(track, queue, resumeAt: position, resetDecoder: true);
        return;
      }
      _onPhase(PlaybackPhase.playing);
    } else {
      await backend.output.pause();
      _onPhase(PlaybackPhase.paused);
    }
  }

  Future<void> recoverSystemOutput(
    StudioTrack track,
    Duration position,
    bool Function() stillRequested,
  ) => _command(() async {
    if (!stillRequested() || current != track || !playing) return;
    try {
      await _select(track, queue, resumeAt: position, resetDecoder: true);
    } catch (_) {
      await backend.output.pause();
      _onPhase(PlaybackPhase.paused);
      rethrow;
    }
  });
  bool liked(StudioTrack track) =>
      cloudFavoriteIds.contains(track.id) ||
      localFavoriteIds.contains(track.id);
  final Map<String, int> _likeCounts = {};
  final Set<String> _likeCountPending = {};
  int? likeCount(StudioTrack track) =>
      track.isLocal ? null : _likeCounts[track.id];

  void ensureLikeCount(StudioTrack track) {
    if (_closed ||
        track.isLocal ||
        _likeCounts.containsKey(track.id) ||
        !_likeCountPending.add(track.id)) {
      return;
    }
    unawaited(_fetchLikeCount(track));
  }

  Future<void> _fetchLikeCount(StudioTrack track) async {
    try {
      final count = await SocialApi(backend.runFeature)
          .songRedCount(track.remoteId);
      if (_closed || count == null) return;
      if (_likeCounts.length >= 200) {
        _likeCounts.remove(_likeCounts.keys.first);
      }
      _likeCounts[track.id] = count;
      _changed();
    } catch (_) {
      // Silently ignore unavailable red-heart counts (e.g. offline/tests).
    } finally {
      _likeCountPending.remove(track.id);
    }
  }

  int _likesRevision = 0, _likeEdits = 0;
  int get accountRevision => _likesRevision;
  Future<bool>? _likeSync;
  String? _likesOwner;
  Future<bool> _syncLikes() =>
      _likeSync ??= _loadRemoteFavorites(_likesRevision);
  Future<bool> _loadRemoteFavorites(int revision) async {
    try {
      final account = await viewer;
      if (_closed || revision != _likesRevision) return false;
      if (_likesOwner != account?.id) {
        _likesOwner = account?.id;
        cloudFavoriteIds.clear();
        _changed();
      }
      if (account == null) return true;
      final ids = await SocialApi(backend.runFeature).likedIds(account.id);
      if (_closed || revision != _likesRevision) return false;
      cloudFavoriteIds = {for (final id in ids) 'cloud:$id'};
      _changed();
      return true;
    } catch (_) {
      if (revision == _likesRevision) {
        _likeSync = null;
        _viewer = null;
      }
      return false;
    }
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  void _say(String text) {
    notice = text;
    noticeNumber++;
    _changed();
  }

  void _streamError(Object error) {
    if (!_closed) {
      _cachePosition = null;
      phase = PlaybackPhase.stopped;
      _say('播放中断，请重试');
    }
  }

  void _onPhase(PlaybackPhase value) {
    if (_closed || value == phase) return;
    _cachePosition = null;
    phase = value;
    if (value == PlaybackPhase.completed) {
      _flushListeningReport(completed: true, minSeconds: 5);
    }
    if (value == PlaybackPhase.completed &&
        !_switching &&
        together.allowAutomaticAdvance) {
      _advancingQueue = true;
      unawaited(
        _advance(1, natural: true).whenComplete(() {
          _advancingQueue = false;
          _changed();
        }),
      );
    }
    _changed();
    if (value == PlaybackPhase.paused) {
      _flushListeningReport(completed: false, minSeconds: 15);
    }
    if (value == PlaybackPhase.paused || value == PlaybackPhase.completed) {
      unawaited(flush());
    }
  }

  Future<void> initialize() async {
    if (_closed) return;
    loadError = null;
    final state = await memory?.read();
    if (_closed) return;
    if (!ready && state != null) {
      if (backend case final QualityPlayback player) {
        player.quality = state.quality;
      }
      speed = state.speed;
      mode = state.mode;
      privateFm = state.fm;
      fxPreset = state.fx;
      lyricTranslation = state.lyricTranslation;
      _lyricOffsets.addAll(state.lyricOffsets);
      _downloadDirectory = state.downloadDirectory;
      if (fxPreset != 0 && backend.output is AudioFxOutput) {
        (backend.output as AudioFxOutput).setAudioFx(fxPreset, fxIntensity);
      }
      volume.value = state.volume;
      if (state.volume != _appliedVolume) {
        try {
          await backend.output.setVolume(state.volume);
          _appliedVolume = state.volume;
        } catch (_) {}
      }
      queue = List.unmodifiable(state.queue);
      current = state.current;
      if (current != null) {
        _restored = true;
        phase = PlaybackPhase.paused;
        timeline.value = (position: state.position, total: current!.duration);
      }
    }
    final firstLoad = !ready;
    ready = true;
    if (firstLoad) {
      unawaited(together.start());
    }
    unawaited(_syncLikes());
    unawaited(refreshLocalFavorites());
    _prefetchSpatial();
    _changed();
  }

  Future<void> toggleFavorite(StudioTrack track) {
    final revision = _likesRevision;
    return _writes = _writes.then((_) async {
      if (_closed) return;
      if (track.isLocal) {
        try {
          final next = !liked(track);
          await backend.favorite(track, next);
          if (_closed) return;
          if (next) {
            localFavoriteIds.add(track.id);
          } else {
            localFavoriteIds.remove(track.id);
          }
          _changed();
        } on StudioError catch (error) {
          _say(error.message);
        } catch (_) {
          _say('未能保存收藏');
        }
        return;
      }
      if (revision != _likesRevision) return;
      try {
        if (!await _syncLikes()) throw const StudioError('未能读取喜欢列表，请重试');
        if (_closed || revision != _likesRevision) return;
        final next = !liked(track);
        await backend.favorite(track, next);
        if (_closed || revision != _likesRevision) return;
        if (next) {
          cloudFavoriteIds.add(track.id);
        } else {
          cloudFavoriteIds.remove(track.id);
        }
        if (_likeCounts[track.id] case final count?) {
          _likeCounts[track.id] = (count + (next ? 1 : -1)).clamp(0, 1 << 52);
        }
        ++_likeEdits;
        _changed();
      } on StudioError catch (error) {
        _say(error.message);
      } catch (_) {
        _say('未能保存收藏');
      }
    });
  }

  Future<List<StudioTrack>> favoriteTracks(String uid) async {
    await _writes;
    final revision = _likesRevision, edits = _likeEdits;
    final api = SocialApi(backend.runFeature);
    final ids = await api.likedIds(uid);
    if (_closed || revision != _likesRevision) return [];
    if (edits == _likeEdits) {
      cloudFavoriteIds = {for (final id in ids) 'cloud:$id'};
      _changed();
    }
    return api.tracksForLikes(ids);
  }

  Future<void> _command(Future<void> Function() action) {
    return _commands = _commands.then((_) async {
      if (_closed) return;
      try {
        await action();
      } on StudioError catch (error) {
        _say(error.message);
      } catch (_) {
        _say('无法播放，请检查音频文件或连接');
      }
    });
  }

  Future<void> _select(
    StudioTrack track,
    List<StudioTrack> context, {
    bool? fm,
    Duration? resumeAt,
    bool resetDecoder = false,
    int? selectionRequest,
  }) async {
    bool selectionCurrent() =>
        !_closed && (selectionRequest == null || selectionRequest == _source);

    if (!selectionCurrent()) return;
    _preparingTrack = track;
    final continuation = current?.id == track.id && resumeAt != null;
    _resetListening(report: !continuation, completed: false);
    final account = accountRevision;
    final previous = timeline.value;
    _changed();
    try {
      final output = backend.output;
      if (resetDecoder && output is PlaybackPositionProbe) {
        await (output as PlaybackPositionProbe).resetDecoder();
      }
      if (!selectionCurrent()) return;
      final native = backend;
      if (native is NativeStudio) {
        await native.playAtQuality(
          track,
          native.quality,
          shouldStart: selectionCurrent,
        );
      } else {
        await backend.play(track);
      }
      if (!selectionCurrent()) return;
      await _applyRate();
      if (!selectionCurrent()) return;
      timeline.value = (position: Duration.zero, total: track.duration);
      _restored = false;
      if (fm != null) {
        privateFm = fm;
        _reserve.clear();
        _bag.clear();
        _history.clear();
        _upNext.clear();
      }
      _upNext.remove(track.id);
      current = track;
      if (trial) {
        if (backend case NativeStudio(trialDuration: final duration?)) {
          timeline.value = (position: timeline.value.position, total: duration);
        }
        if (together.room == null) {
          _say('当前账号没有这首歌的完整播放权限，正在播放试听片段');
        }
      }
      final latest = fm == null && privateFm ? queue : context;
      queue = List.unmodifiable(
        latest.any((item) => item.id == track.id) ? latest : [track],
      );
      _prefetchSpatial();
      phase = PlaybackPhase.playing;
      if (resumeAt != null &&
          resumeAt > Duration.zero &&
          resumeAt < timeline.value.total &&
          !trial) {
        await backend.output.seek(resumeAt);
        if (_closed) return;
        timeline.value = (position: resumeAt, total: track.duration);
      }
      _checkpoint = timeline.value.position.inSeconds ~/ 5;
      if (!continuation && !track.isLocal) {
        _backgroundTasks = Future.wait<void>([
          _backgroundTasks,
          _recordPlay(track.remoteId, account),
        ]);
      }
    } on PlaybackSelectionSuperseded {
      return;
    } catch (_) {
      if (!_closed) timeline.value = previous;
      rethrow;
    } finally {
      _preparingTrack = null;
      _changed();
      unawaited(flush());
    }
  }

  Future<void> _recordPlay(String song, int account) async {
    try {
      final user = await viewer;
      if (user != null && account == accountRevision && !_closed) {
        await recentHistory.played(user.id, song);
      }
    } catch (_) {}
  }

  Future<void> adoptRoomQueue(
    List<StudioTrack> tracks,
    bool Function() active,
  ) => _command(() async {
    if (!active() || tracks.isEmpty) return;
    _replaceRoomQueue(tracks);
    _publishRoomPlayback();
    unawaited(flush());
  });

  void _replaceRoomQueue(List<StudioTrack> tracks) {
    ++_source;
    privateFm = false;
    _bag.clear();
    _history.clear();
    _reserve.clear();
    _upNext.clear();
    queue = List.unmodifiable(tracks);
    _prefetchSpatial();
  }

  bool _roomPlayback = false;
  bool get applyingRoomPlayback => _roomPlayback;

  void _publishRoomPlayback() {
    _roomPlayback = true;
    try {
      _changed();
    } finally {
      _roomPlayback = false;
    }
  }

  Future<RoomPlaybackResult> applyRoomPlayback(
    StudioTrack track,
    bool playing,
    Duration? Function() target,
    bool Function() active, {
    bool forceSync = false,
  }) async {
    if (!track.canSyncTogether) {
      return RoomPlaybackResult.unavailable;
    }
    var outcome = RoomPlaybackResult.skipped;
    await _command(() async {
      if (!active()) {
        outcome = RoomPlaybackResult.skipped;
        return;
      }
      _roomPlayback = true;
      try {
        final changing = current?.id != track.id;
        if (changing) {
          final nextQueue = queue.any((song) => song.id == track.id)
              ? queue
              : [track, ...queue];
          if (playing) {
            try {
              // Do not pre-compute resumeAt before slow network loading finishes;
              // seek to the freshly computed live position right after _select.
              await _select(track, nextQueue, fm: false, resumeAt: null);
            } on UnavailableTrack {
              outcome = RoomPlaybackResult.unavailable;
              return;
            } catch (_) {
              outcome = RoomPlaybackResult.transientError;
              return;
            }
          } else {
            await _setPlaying(false);
            if (!active()) {
              outcome = RoomPlaybackResult.skipped;
              return;
            }
            _replaceRoomQueue(nextQueue);
            current = track;
            _restored = true;
            phase = PlaybackPhase.paused;
            timeline.value = (position: Duration.zero, total: track.duration);
            _changed();
          }
        } else if (this.playing != playing) {
          try {
            await _setPlaying(playing);
          } on UnavailableTrack {
            outcome = RoomPlaybackResult.unavailable;
            return;
          } catch (_) {
            outcome = RoomPlaybackResult.transientError;
            return;
          }
        }
        if (!active() || current?.id != track.id) {
          outcome = RoomPlaybackResult.skipped;
          return;
        }
        if (playing && trial) {
          await _setPlaying(false);
          outcome = RoomPlaybackResult.unavailable;
          return;
        }
        if (playing && !this.playing) {
          try {
            await _setPlaying(true);
          } on UnavailableTrack {
            outcome = RoomPlaybackResult.unavailable;
            return;
          } catch (_) {
            outcome = RoomPlaybackResult.transientError;
            return;
          }
        }
        final position = target();
        final toleranceMs = !playing ? 0 : (forceSync || changing ? 450 : 1500);
        if (position != null &&
            (timeline.value.position - position).abs() >
                Duration(milliseconds: toleranceMs)) {
          await _seek(position, report: false);
        } else if (changing) {
          await flush();
        }
        outcome = RoomPlaybackResult.synced;
      } finally {
        _roomPlayback = false;
      }
    });
    return outcome;
  }

  List<StudioTrack> _queueWithInsertedNext(StudioTrack track) {
    final active = current;
    if (active == null || queue.isEmpty) return [track];
    final nextQueue = [
      for (final item in queue)
        if (item.id != track.id) item,
    ];
    var index = nextQueue.indexWhere((item) => item.id == active.id);
    if (index < 0) {
      nextQueue.insert(0, active);
      index = 0;
    }
    nextQueue.insert(index + 1, track);
    return nextQueue;
  }

  /// Inserts [track] right after the currently playing track in [queue].
  Future<void> playNext(StudioTrack track) {
    if (_blockUnsyncableInRoom(track, nextOnly: true)) {
      return Future.value();
    }
    return _command(() async {
      final active = current;
      if (active == null || queue.isEmpty) {
        ++_source;
        await _select(track, [track], fm: false);
        return;
      }
      if (active.id == track.id) {
        _say('这首歌正在播放');
        return;
      }
      queue = List.unmodifiable(_queueWithInsertedNext(track));
      _bag.remove(track.id);
      _upNext.remove(track.id);
      _upNext.add(track.id);
      _prefetchSpatial();
      _changed();
      unawaited(flush());
      _say('已添加到下一首播放');
    });
  }

  /// Removes [track] from the active playback queue. If it is the currently
  /// playing song, advances cleanly to the next remaining item (or pauses and
  /// clears the queue if it was the last item).
  Future<void> removeFromQueue(StudioTrack track) {
    if (together.room != null) {
      _say('一起听房间内无法直接删除队列歌曲');
      return Future.value();
    }
    return _command(() async {
      final index = queue.indexWhere((item) => item.id == track.id);
      if (index < 0) return;
      final remaining = List<StudioTrack>.of(queue)..removeAt(index);
      _bag.remove(track.id);
      _upNext.remove(track.id);
      _history.removeWhere((id) => id == track.id);
      final removingCurrent = current?.id == track.id;
      if (remaining.isEmpty) {
        queue = const [];
        current = null;
        if (playing) await backend.output.pause();
        phase = PlaybackPhase.stopped;
        _changed();
        unawaited(flush());
        _say('已从队列删除《${track.title}》');
        return;
      }
      if (!removingCurrent) {
        queue = List.unmodifiable(remaining);
        _changed();
        unawaited(flush());
        _say('已从队列删除《${track.title}》');
        return;
      }
      final nextIndex = index >= remaining.length ? 0 : index;
      final nextTrack = remaining[nextIndex];
      queue = List.unmodifiable(remaining);
      ++_source;
      await _select(nextTrack, remaining, fm: privateFm);
      _say('已从队列删除《${track.title}》');
    });
  }

  /// Inserts [track] right after the currently playing track and immediately
  /// switches playback to it, preserving the rest of the active queue.
  Future<void> playInsertedNext(StudioTrack track) {
    if (_blockUnsyncableInRoom(track)) {
      return Future.value();
    }
    ++_source;
    return _command(() async {
      final active = current;
      if (active == null || queue.isEmpty) {
        await _select(track, [track], fm: false);
        return;
      }
      if (active.id == track.id) {
        if (_restored ||
            phase == PlaybackPhase.completed ||
            phase == PlaybackPhase.stopped) {
          await _select(
            track,
            queue,
            resumeAt: _restored ? timeline.value.position : null,
          );
        } else if (!playing) {
          await backend.output.resume();
          _onPhase(PlaybackPhase.playing);
        }
        return;
      }
      final nextQueue = _queueWithInsertedNext(track);
      _bag.remove(track.id);
      _upNext.remove(track.id);
      if (mode == QueueMode.shuffle) {
        _history.add(active.id);
        if (_history.length > PlaybackMemory.limit) _history.removeAt(0);
      }
      final previousQueue = queue;
      queue = List.unmodifiable(nextQueue);
      try {
        await _select(track, nextQueue);
      } on UnavailableTrack {
        if (together.room != null) {
          unawaited(
            together.skipUnavailableTrack(track, candidates: nextQueue),
          );
          return;
        }
        if (!_closed && current?.id == active.id) {
          queue = previousQueue;
          _changed();
        }
        rethrow;
      } catch (_) {
        if (!_closed && current?.id == active.id) {
          queue = previousQueue;
          _changed();
        }
        rethrow;
      }
      if (together.room != null && trial && !_roomPlayback) {
        await _setPlaying(false);
        unawaited(together.skipUnavailableTrack(track, candidates: nextQueue));
      }
    });
  }

  Future<void> play(
    StudioTrack track,
    List<StudioTrack> context, {
    bool fm = false,
  }) {
    if (_blockUnsyncableInRoom(track)) {
      return Future.value();
    }
    final sourceChange = !identical(context, queue) || fm;
    final request = ++_source;
    return _command(() async {
      if (request != _source) return;
      try {
        await _select(
          track,
          context,
          fm: sourceChange ? fm : null,
          selectionRequest: request,
        );
      } on UnavailableTrack {
        if (together.room != null) {
          unawaited(together.skipUnavailableTrack(track, candidates: context));
          return;
        }
        rethrow;
      }
      if (together.room != null && trial && !_roomPlayback) {
        await _setPlaying(false);
        unawaited(together.skipUnavailableTrack(track, candidates: context));
      }
    });
  }

  Future<void> toggle(
    StudioTrack track,
    List<StudioTrack> context, {
    bool fm = false,
  }) {
    if (_blockUnsyncableInRoom(track)) {
      return Future.value();
    }
    final sourceChange = !identical(context, queue);
    final needsSelection =
        (_restored && current?.id == track.id) ||
        current?.id != track.id ||
        (fm != privateFm && sourceChange) ||
        phase == PlaybackPhase.completed ||
        phase == PlaybackPhase.stopped;
    final request = needsSelection ? ++_source : _source;
    return _command(() async {
      if (needsSelection && request != _source) return;
      if (_restored && current?.id == track.id) {
        await _select(
          track,
          sourceChange ? context : queue,
          fm: sourceChange ? fm : null,
          resumeAt: timeline.value.position,
          selectionRequest: request,
        );
      } else if (needsSelection) {
        try {
          await _select(
            track,
            context,
            fm: sourceChange ? fm : null,
            selectionRequest: request,
          );
        } on UnavailableTrack {
          if (together.room != null) {
            unawaited(
              together.skipUnavailableTrack(track, candidates: context),
            );
            return;
          }
          rethrow;
        }
        if (together.room != null && trial && !_roomPlayback) {
          await _setPlaying(false);
          unawaited(together.skipUnavailableTrack(track, candidates: context));
        }
      } else {
        if (sourceChange &&
            !privateFm &&
            context.any((item) => item.id == track.id)) {
          if (!listEquals(
            queue.map((item) => item.id).toList(),
            context.map((item) => item.id).toList(),
          )) {
            queue = List.unmodifiable(context);
            _bag.clear();
            _history.clear();
            _upNext.clear();
          }
        }
        if (track.cloudLyricSource != null &&
            track.cloudLyricSource != current?.cloudLyricSource) {
          current = track;
          queue = List.unmodifiable([
            for (final item in queue) item.id == track.id ? track : item,
          ]);
        }
        if (playing) {
          await backend.output.pause();
          _onPhase(PlaybackPhase.paused);
        } else {
          await backend.output.resume();
          _onPhase(PlaybackPhase.playing);
        }
      }
    });
  }

  Future<bool> _fillFm(int generation) {
    bool valid() => !_closed && privateFm && generation == _source;
    final task = _fmFills
        .then<bool>((_) async {
          if (!valid()) return false;
          final known = queue.map((track) => track.id).toSet();
          _reserve.removeWhere((track) => known.contains(track.id));
          for (var attempt = 0; _reserve.isEmpty && attempt < 2; attempt++) {
            final batch = await SocialApi(backend.runFeature).privateFm();
            if (!valid()) return false;
            _reserve.addAll(batch.where((track) => known.add(track.id)));
          }
          if (_reserve.isEmpty) throw const StudioError('暂时没有新的 FM 推荐');
          queue = List.unmodifiable([...queue, _reserve.removeAt(0)]);
          _changed();
          unawaited(flush());
          return true;
        })
        .catchError((Object _) {
          if (valid()) _say('暂时没有新的 FM 推荐，点下一首可重试');
          return false;
        });
    _fmFills = task.then((_) {});
    return task;
  }

  void _prepareShuffleBag(String previous) {
    if (_bag.isNotEmpty) return;
    _bag.addAll(
      (queue.map((item) => item.id)
          .where((id) => id != previous)
          .toSet().toList()..shuffle(_draw)),
    );
  }

  /// The destination of a manual swipe. A peek may prepare a shuffle round,
  /// but never consumes its entries, playback history, or an FM recommendation.
  StudioTrack? peekSkip(int direction) {
    if (!canSkip(direction)) return null;
    final id = current!.id;
    final index = queue.indexWhere((item) => item.id == id);
    if (index < 0) return null;
    if (privateFm) {
      final target = index + direction.sign;
      return target < queue.length ? queue[target] : _reserve.firstOrNull;
    }
    bool allowed(StudioTrack item) =>
        together.room == null || item.canSyncTogether;
    if (mode == QueueMode.shuffle) {
      final history = direction < 0 && _history.isNotEmpty;
      final priorities = history ? [_history.last] : _upNext.reversed;
      for (final target in priorities) {
        if (target == id) continue;
        final entry = queue.where((item) => item.id == target).firstOrNull;
        if (entry != null) return allowed(entry) ? entry : null;
      }
      _prepareShuffleBag(id);
      for (final target in _bag.reversed) {
        final entry = queue.where((item) => item.id == target).firstOrNull;
        if (entry != null && allowed(entry)) return entry;
      }
      return null;
    }
    for (var step = 1; step < queue.length; step++) {
      final item = queue[(index + direction.sign * step) % queue.length];
      if (allowed(item)) return item;
    }
    return null;
  }

  Future<void> _advance(int direction, {bool natural = false}) async {
    if (_closed || queue.isEmpty || current == null) return;
    final generation = _source, previous = current!.id;
    final index = queue.indexWhere((item) => item.id == current?.id);
    if (index < 0) return;
    if (privateFm && direction > 0 && (natural || index + 1 == queue.length)) {
      final added = _fillFm(generation);
      if (index + 1 >= queue.length && !await added) return;
    }
    await _command(() async {
      if (generation != _source || previous != current?.id) return;
      int target;
      if (privateFm) {
        target = index + direction;
        if (target < 0 || target >= queue.length) return;
      } else if (mode == QueueMode.shuffle && queue.length > 1) {
        if (direction < 0 && _history.isNotEmpty) {
          final id = _history.removeLast();
          _bag.remove(previous);
          _bag.add(previous);
          target = queue.indexWhere((item) => item.id == id);
        } else {
          var picked = -1;
          while (_upNext.isNotEmpty && picked < 0) {
            final id = _upNext.removeLast();
            if (id == previous) continue;
            picked = queue.indexWhere((item) => item.id == id);
          }
          if (picked >= 0) {
            target = picked;
          } else {
            _prepareShuffleBag(previous);
            if (_bag.isEmpty) return;
            final id = _bag.removeLast();
            target = queue.indexWhere((item) => item.id == id);
          }
          _history.add(previous);
          if (_history.length > PlaybackMemory.limit) _history.removeAt(0);
        }
      } else if (natural && mode == QueueMode.repeatOne) {
        var picked = -1;
        while (_upNext.isNotEmpty && picked < 0) {
          final id = _upNext.removeLast();
          if (id == previous) continue;
          picked = queue.indexWhere((item) => item.id == id);
        }
        target = picked >= 0 ? picked : index;
      } else {
        if (natural &&
            index + 1 == queue.length &&
            mode == QueueMode.sequential) {
          return;
        }
        target = (index + direction) % queue.length;
      }
      final visited = <int>{};
      while (target >= 0 &&
          visited.add(target) &&
          generation == _source &&
          !_closed) {
        if (together.room != null && !queue[target].canSyncTogether) {
          if (visited.length >= queue.length) {
            _say('一起听房间暂不支持播放云盘或本地歌曲，队列中暂无可同步的在线歌曲');
            return;
          }
          if (mode == QueueMode.shuffle) {
            if (_bag.isEmpty) return;
            target = queue.indexWhere((item) => item.id == _bag.last);
            _bag.removeLast();
          } else {
            target = (target + (direction < 0 ? -1 : 1)) % queue.length;
            if (target < 0) target += queue.length;
          }
          continue;
        }
        try {
          await _select(queue[target], queue, selectionRequest: generation);
          if (together.room != null && trial && !_roomPlayback) {
            await _setPlaying(false);
            throw const UnavailableTrack();
          }
          if (natural && current?.id == previous) {
            together.playbackChanged(seek: true);
          }
          return;
        } on UnavailableTrack {
          final roomSkip = together.room != null && !privateFm;
          if ((!natural && !roomSkip) ||
              privateFm ||
              (!roomSkip && mode == QueueMode.repeatOne) ||
              visited.length >= queue.length) {
            rethrow;
          }
          if (mode == QueueMode.shuffle) {
            if (_bag.isEmpty) rethrow;
            target = queue.indexWhere((item) => item.id == _bag.last);
            _bag.removeLast();
          } else {
            if (!roomSkip &&
                mode == QueueMode.sequential &&
                target + 1 >= queue.length) {
              rethrow;
            }
            target = (target + 1) % queue.length;
          }
        }
      }
    });
  }

  bool canSkip(int direction) {
    final track = current;
    if (track == null || direction == 0) return false;
    if (!privateFm) return queue.length > 1;
    return direction > 0 || queue.indexWhere((item) => item.id == track.id) > 0;
  }

  Future<void> skip(int direction) async {
    if (canSkip(direction)) await _advance(direction.sign);
  }

  Future<void> seek(Duration target) => _command(() => _seek(target));

  Future<void> _seek(Duration target, {bool report = true}) async {
    final total = timeline.value.total;
    if (current == null || total <= Duration.zero) return;
    final value = Duration(
      milliseconds: target.inMilliseconds.clamp(0, total.inMilliseconds),
    );
    if (!_restored) {
      final previous = timeline.value;
      _cacheSeeking = true;
      _seekGuardPosition = value;
      _seekGuardUntil = DateTime.now().add(const Duration(milliseconds: 900));
      // Publish the requested time before the decoder round-trip. This keeps
      // lyrics and the scrubber together while a cloud stream reopens its
      // range request. The short guard below rejects the old decoder sample
      // that can arrive immediately after the seek completes.
      timeline.value = (position: value, total: total);
      if (_lyricClock._attached) _lyricClock._reset();
      try {
        await backend.output.seek(value);
      } catch (_) {
        _seekGuardPosition = null;
        timeline.value = previous;
        if (_lyricClock._attached) _lyricClock._reset();
        rethrow;
      } finally {
        _cachePosition = null;
        _cacheSeeking = false;
      }
    }
    if (!_closed) {
      timeline.value = (position: value, total: total);
      // A short replay may land on the last sample without notifying the clock.
      if (_lyricClock._attached) _lyricClock._reset();
    }
    if (report) together.playbackChanged(seek: true);
    await flush();
  }

  @override
  void dispose() {
    _flushListeningReport(completed: false, minSeconds: 10);
    final saved = flush();
    final accountWrites = accounts.settled;
    _closed = true;
    removeListener(together.playbackChanged);
    together.dispose();
    accounts.dispose();
    for (final subscription in _events) {
      unawaited(subscription.cancel());
    }
    _shutdown =
        Future.wait<void>([
          saved,
          accountWrites,
          _commands,
          _writes,
          ?_volumeWrite,
        ]).then((_) async {
          await _backgroundTasks;
          await recentHistory.settled;
          await backend.close();
        });
    unawaited(_shutdown);
    _downloadDismissTimer?.cancel();
    _activeDownloadCancel?.cancel();
    lyricTimeline.dispose();
    timeline.dispose();
    downloadProgress.dispose();
    libraryRevision.dispose();
    volume.dispose();
    super.dispose();
  }
}
