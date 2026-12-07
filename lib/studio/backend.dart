import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../api/netease.dart';
import '../features/service.dart';
import '../features/social.dart';
import '../library/fx_audio.dart';
import '../library/local_player.dart';
import '../library/native_audio.dart';
import 'album_art_cache.dart';
import 'lyrics.dart';
import 'playback_memory.dart';
import 'storage.dart';
import 'media_cache.dart';
import 'spatial.dart';
import 'stream_options.dart';
import 'track.dart';

abstract interface class StudioBackend {
  AudioOutput get output;
  Future<void> favorite(StudioTrack track, bool liked);
  Future<void> play(StudioTrack track);
  Future<List<StudioTrack>> searchCloud(String term);
  Future<String> lyrics(StudioTrack track);
  Future<Uri?> artwork(StudioTrack track, {bool online = true});
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  });
  Future<void> close();
}

abstract interface class QualityPlayback {
  String get quality;
  set quality(String level);
  String? get streamLevel;
  bool get trial;
  Future<void> playAtQuality(
    StudioTrack track,
    String level, {
    bool requireMatch,
  });
}

abstract interface class MediaCaching {
  MediaCache get mediaCache;
  String? cacheStreamFor(StudioTrack track);
}

abstract interface class AccountSwitching {
  Json captureSession();
  Future<void> applySession(Json snapshot);
  Future<void> clearActiveSession();
}

class NativeStudio
    implements StudioBackend, QualityPlayback, MediaCaching, AccountSwitching {
  NativeStudio(
    Directory directory,
    this.output, {
    this.online,
    this.memory,
    LocalMusicLibrary? library,
    AlbumArtCache? albumArt,
    Future<bool> Function()? unmetered,
  }) : _art = albumArt ?? AlbumArtCache(directory),
       localLibrary = library {
    library?.pruneCopies();
    mediaCache = MediaCache(
      directory,
      (endpoint, parameters) => _cloud.call(endpoint, parameters),
      scope: () => _cacheScope,
      unmetered: unmetered ?? _unmeteredNetwork,
    );
    spatial = SpatialProcessor(directory);
  }
  @override
  final AudioOutput output;
  final NeteaseMusic Function()? online;
  final PlaybackMemory? memory;
  final LocalMusicLibrary? localLibrary;
  void Function()? onSignedOut;
  final AlbumArtCache _art;
  @override
  late final MediaCache mediaCache;
  late final SpatialProcessor spatial;
  final _verificationKey = Object();
  NeteaseMusic? _service;
  NeteaseMusic get _cloud => _service ??=
      online?.call() ??
      NeteaseMusic(
        offline: false,
        library: localLibrary,
        verification: (_) async => Zone.current[_verificationKey] as String?,
      );

  @override
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  }) => runZoned(() async {
    final reply = await _cloud.call(endpoint, parameters);
    if (endpoint == NeteaseEndpoint.logout &&
        reply['body'] is Map &&
        reply['body']['code'] == 200) {
      onSignedOut?.call();
    }
    return reply;
  }, zoneValues: {_verificationKey: verification});

  @override
  Json captureSession() => _cloud.sessionSnapshot;

  @override
  Future<void> applySession(Json snapshot) async {
    _cloud.restoreSnapshot(snapshot);
    await _cloud.persistSession?.call(_cloud.sessionSnapshot);
  }

  @override
  Future<void> clearActiveSession() async {
    _cloud.clearSession();
    await _cloud.persistSession?.call(const {});
  }

  @override
  Future<void> favorite(StudioTrack track, bool liked) async {
    if (track.isLocal) {
      final library = localLibrary;
      if (library == null || !await library.setFavorite(track.id, liked)) {
        throw const StudioError('本地歌曲不存在');
      }
      return;
    }
    final api = SocialApi(_cloud.call);
    try {
      final user = await api.me();
      if (user == null) throw const StudioError('请先登录网易云');
      await api.setLiked(user.id, track.remoteId, liked);
    } on FeatureFailure catch (error) {
      throw StudioError(error.message);
    }
  }

  @override
  String quality = 'standard';
  @override
  String? streamLevel;
  @override
  bool trial = false;
  Duration? trialDuration;
  String get _cacheScope => _cloud.sessionCookies['MUSIC_U'] ?? '';
  String? _streamTrack, _streamScope;
  @override
  String? cacheStreamFor(StudioTrack track) =>
      _streamTrack == track.id &&
          !trial &&
          streamLevel == quality &&
          _streamScope == _cacheScope
      ? streamLevel
      : null;

  @override
  Future<void> play(StudioTrack track) => playAtQuality(track, quality);
  @override
  Future<void> playAtQuality(
    StudioTrack track,
    String level, {
    bool requireMatch = false,
  }) async {
    if (track.isLocal) {
      final library = localLibrary;
      Uri? uri;
      if (library != null) {
        final local = await library.track(track.id);
        if (local != null) uri = await library.audioUri(local);
      }
      if (uri == null) throw const UnavailableTrack();
      await output.playFile(File.fromUri(uri));
      streamLevel = null;
      trial = false;
      trialDuration = null;
      _streamTrack = _streamScope = null;
      return;
    }
    final processed = requireMatch ? null : await _spatialTrack(track, level);
    if (processed != null) {
      try {
        await output.playFile(processed);
        streamLevel = level;
        trial = false;
        trialDuration = null;
        _streamTrack = _streamScope = null;
        return;
      } on Exception {
        // A processed file can be pruned between the check and the decoder.
      }
    }
    final cached = await mediaCache.cached(track, level);
    if (cached != null) {
      try {
        await output.playFile(cached);
        streamLevel = level;
        trial = false;
        trialDuration = null;
        _streamTrack = _streamScope = null;
        return;
      } on Exception {
        // A cache entry can be cleared or become unreadable before the decoder opens it.
      }
    }
    final scope = _cacheScope;
    final source = await _playbackSource(track, level);
    if (requireMatch && (source.level != level || source.preview)) {
      throw StudioError(
        source.preview
            ? '此曲当前仅获授权试听，未切换。'
            : '此曲未获所选音源，网易云返回${qualityLabel(source.level)}。已保留原播放。',
      );
    }
    final speaker = output;
    if (speaker is! NetworkAudioOutput) throw const StudioError('当前设备不支持在线播放');
    await (speaker as NetworkAudioOutput).playUrl(source.url);
    streamLevel = source.level;
    trial = source.preview;
    _streamTrack = track.id;
    _streamScope = scope;
    trialDuration = source.trialDuration;
  }

  Future<File?> _spatialTrack(StudioTrack track, String level) {
    final processor = spatial;
    if (!processor.enabled) return Future.value();
    return processor.ensure(
      remoteId: track.remoteId,
      level: level,
      source: () async => (await mediaCache.cached(track, level))?.path,
      url: () => _spatialUrl(track, level),
    );
  }

  Future<String> _spatialUrl(StudioTrack track, String level) async {
    final source = await _playbackSource(track, level);
    if (source.preview) {
      throw const StudioError('试听片段不支持空间补算');
    }
    return source.url.toString();
  }

  /// 后台补算整个播放队列；已缓存的曲目会被跳过。
  void prefetchSpatial(List<StudioTrack> tracks, String level) {
    final processor = spatial;
    if (!processor.enabled) return;
    for (final track in tracks) {
      if (track.isLocal) continue;
      processor.prefetch(
        remoteId: track.remoteId,
        level: level,
        source: () async => (await mediaCache.cached(track, level))?.path,
        url: () => _spatialUrl(track, level),
      );
    }
  }

  Future<({Uri url, String? level, bool preview, Duration? trialDuration})>
  _playbackSource(StudioTrack track, String level) async {
    final entries = _body(
      await _cloud.playbackUrl(track.remoteId, level: level),
    )['data'];
    final entry = entries is List ? entries.firstOrNull : null;
    if (entry is! Map) throw const StudioError('播放信息不完整，请重试');
    if (entry['code'] == 404 || entry['code'] == 403) {
      throw const UnavailableTrack();
    }
    if (entry['code'] != null && entry['code'] != 200) {
      throw const StudioError('播放服务暂不可用，请重试');
    }
    if (entry['url'] == null || entry['url'] == '') {
      throw const UnavailableTrack();
    }
    final url = officialImage(entry['url']);
    if (url == null) throw const StudioError('播放地址无效，请重试');
    final actual = entry['level'] as String?,
        info = entry['freeTrialInfo'],
        preview = info is Map;
    final start = preview ? num.tryParse('${info['start'] ?? 0}') : null;
    final end = preview ? num.tryParse('${info['end']}') : null;
    return (
      url: Uri.parse(url),
      level: actual,
      preview: preview,
      trialDuration:
          start != null &&
              end != null &&
              end.isFinite &&
              start >= 0 &&
              end > start
          ? Duration(milliseconds: ((end - start) * 1000).round())
          : null,
    );
  }

  Json _body(Json response) {
    final body = response['body'];
    if (response['status'] != 200 || body is! Json || body['code'] != 200) {
      throw const StudioError('网易云暂不可用，请稍后重试');
    }
    return body;
  }

  @override
  Future<List<StudioTrack>> searchCloud(String term) async {
    final result = _body(await _cloud.searchSongs(term))['result'];
    final records = result is Map ? result['songs'] : null;
    return records is List
        ? records.map(StudioTrack.fromCloud).whereType<StudioTrack>().toList()
        : [];
  }

  @override
  Future<String> lyrics(StudioTrack track) async {
    if (track.isLocal) {
      final library = localLibrary;
      return await library?.lyricsFor(track.id) ?? '';
    }
    final cloud = _cloud;
    final session = cloud.sessionGeneration;
    var source = track.cloudLyricSource;
    if (source == null) {
      final body = _body(await cloud.lyrics(track.remoteId));
      if (cloud.sessionGeneration != session) return '';
      if (body['uncollected'] != true) return _lyricText(body);

      // Older saved queues stored the upload ID as an ordinary song ID.
      // The public endpoint marks those as uncollected, even on timed placeholders.
      final detail = FeatureReply(
        await cloud.operations.userCloudDetail({'id': track.remoteId}),
      );
      if (cloud.sessionGeneration != session) return '';
      if (!detail.ok &&
          !{
            301,
            401,
            403,
            404,
            405,
          }.contains(detail.code ?? detail.envelope['status'])) {
        detail.requireSuccess();
      }
      source = detail
          .tracks(NeteaseEndpoint.userCloudDetail)
          .map((song) => song.cloudLyricSource)
          .whereType<CloudLyricSource>()
          .where((item) => item.uploadId == track.remoteId)
          .firstOrNull;
      if (source == null) return _lyricText(body);
    }

    String uploaded = '';
    try {
      final viewer = await SocialApi(cloud.call).me();
      if (cloud.sessionGeneration != session) return '';
      if (viewer != null) {
        final response = FeatureReply(
          await cloud.operations.cloudLyricGet({
            'uid': viewer.id,
            'sid': source.uploadId,
          }),
        );
        if (cloud.sessionGeneration != session) return '';
        if (response.ok) {
          uploaded = _lyricText(response.data);
          if (uploaded.isEmpty) uploaded = _lyricText(response.body);
          final lines = parseLyrics(uploaded);
          if (lines.firstOrNull?.time != null) return uploaded;
          if (lines.isEmpty) uploaded = '';
        } else if (!{
          404,
          405,
        }.contains(response.code ?? response.envelope['status'])) {
          response.requireSuccess();
        }
      }
    } on Exception {
      if (cloud.sessionGeneration != session) return '';
      if (source.catalogId == null) rethrow;
    }
    if (source.catalogId case final id?) {
      final body = _body(await cloud.lyrics(id));
      if (cloud.sessionGeneration != session) return '';
      final catalog = body['uncollected'] == true ? '' : _lyricText(body);
      if (parseLyrics(catalog).firstOrNull?.time != null || uploaded.isEmpty) {
        return catalog;
      }
    }
    return uploaded;
  }

  String _lyricText(dynamic body) {
    if (body is! Map || body['nolyric'] == true) return '';
    String text(dynamic entry) => switch (entry) {
      {'lyric': final String lyric} => lyric,
      final String lyric => lyric,
      _ => '',
    };
    final standard = text(body['lrc'] ?? body['lyric']);
    final wordTimed = text(body['yrc'] ?? body['klyric']);
    final primary = parseLyrics(standard).firstOrNull?.time != null
        ? standard
        : parseLyrics(wordTimed).firstOrNull?.time != null
        ? wordTimed
        : standard;
    final translation = text(body['tlyric']);
    return encodeLyricSource(primary, translation);
  }

  @override
  Future<Uri?> artwork(StudioTrack track, {bool online = true}) async {
    if (track.isLocal) {
      final library = localLibrary;
      return library == null
          ? null
          : await (await library.track(track.id))?.artwork();
    }
    return _art.resolve(
      track.id,
      track.art,
      download: online,
      missingUrl: () async {
        final records = _body(
          await _cloud.call(NeteaseEndpoint.songDetail, {
            'ids': track.remoteId,
          }),
        )['songs'];
        return records is List
            ? records
                  .map(StudioTrack.fromCloud)
                  .whereType<StudioTrack>()
                  .where((song) => song.id == track.id)
                  .firstOrNull
                  ?.art
            : null;
      },
    );
  }

  @override
  Future<void> close() async {
    _art.close();
    mediaCache.close();
    spatial.close();
    _service?.close();
    await output.close();
  }
}

Future<bool> _unmeteredNetwork() async =>
    (Platform.isWindows || Platform.isAndroid) &&
    (await const MethodChannel('aonia/network')
            .invokeMethod<bool>('unmetered') ??
        false);

class StudioError implements Exception {
  const StudioError(this.message);
  final String message;
}

class UnavailableTrack extends StudioError {
  const UnavailableTrack() : super('这首歌暂无授权播放地址');
}

Future<NativeStudio> openStudio({Directory? storage}) async {
  final directory = storage ?? await getApplicationSupportDirectory();
  // Windows 与 Android 优先走内嵌实时音效播放引擎，不可用时回退系统播放器
  final AudioOutput output =
      FfiAudioOutput.tryCreate() ??
      await AndroidFxAudioOutput.tryCreate() ??
      NativeAudioOutput();
  final studio = NativeStudio(
    directory,
    output,
    memory: PlaybackMemory(directory),
    library: LocalMusicLibrary(
      Directory.fromUri(directory.absolute.uri.resolve('music/')),
    ),
  );
  try {
    await studio.mediaCache.restoreLimit();
    if (Platform.isWindows || Platform.isAndroid) {
      await SessionVault(directory).attach(studio._cloud);
    }
    return studio;
  } catch (_) {
    await studio.close();
    rethrow;
  }
}
