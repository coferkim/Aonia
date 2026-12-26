import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'support_directory.dart';
import '../api/netease.dart';
import '../features/service.dart';
import '../features/social.dart';
import '../library/audio_tags.dart';
import '../library/fx_audio.dart';
import '../library/local_player.dart';
import '../library/native_audio.dart';
import 'album_art_cache.dart';
import 'lyrics.dart';
import 'lyric_match.dart';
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
    bool Function()? shouldStart,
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
  final _enrichedLocalIds = <String>{};
  final _enrichingLocal = <String, Future<bool>>{};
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
  Duration _trialStart = Duration.zero;
  Duration get trialStart => trial ? _trialStart : Duration.zero;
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
    bool Function()? shouldStart,
  }) async {
    void checkRequest() {
      if (shouldStart != null && !shouldStart()) {
        throw const PlaybackSelectionSuperseded();
      }
    }

    if (track.isLocal) {
      final library = localLibrary;
      Uri? uri;
      if (library != null) {
        final local = await library.track(track.id);
        if (local != null) uri = await library.audioUri(local);
      }
      checkRequest();
      if (uri == null) throw const UnavailableTrack();
      await output.playFile(File.fromUri(uri));
      streamLevel = null;
      trial = false;
      trialDuration = null;
      _streamTrack = _streamScope = null;
      return;
    }
    final processed = requireMatch ? null : await _spatialTrack(track, level);
    checkRequest();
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
    checkRequest();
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
    checkRequest();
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
    _trialStart = source.trialStart;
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

  Future<
    ({
      Uri url,
      String? level,
      bool preview,
      Duration? trialDuration,
      Duration trialStart,
    })
  >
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
      trialStart: start != null && start.isFinite && start > 0 && start < 86400
          ? Duration(milliseconds: (start * 1000).round())
          : Duration.zero,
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

  // The v1 response includes both the original line track and YRC. Keep
  // older servers and cached responses usable if the endpoint is unavailable.
  Future<Json> _catalogLyrics(String id) async {
    final generation = _cloud.sessionGeneration;
    try {
      return _body(await runFeature(NeteaseEndpoint.lyricNew, {'id': id}));
    } on Exception {
      if (_cloud.sessionGeneration != generation) return {};
      return _body(await runFeature(NeteaseEndpoint.lyric, {'id': id}));
    }
  }

  @override
  Future<String> lyrics(StudioTrack track) async {
    if (track.isLocal) {
      final library = localLibrary;
      if (library == null) return '';
      final localLyrics = await library.lyricsFor(track.id) ?? '';
      if (localLyrics.isNotEmpty) return localLyrics;
      if (await enrichLocalTrack(track.id)) {
        return await library.lyricsFor(track.id) ?? '';
      }
      return '';
    }
    final cloud = _cloud;
    final session = cloud.sessionGeneration;
    // A playlist may contain a private upload ID even if its row looks
    // like an ordinary song. Never change the playback URL or queue ID.
    Future<String> matchedAlbum(String fallback) async {
      if (cloud.sessionGeneration != session) return '';
      final match = await matchLyricAlbum(track, (endpoint, params) async {
        if (cloud.sessionGeneration != session) return {};
        return cloud.call(endpoint, params);
      });
      if (cloud.sessionGeneration != session) return '';
      if (match == null || match.remoteId == track.remoteId) return fallback;
      try {
        final body = await _catalogLyrics(match.remoteId);
        if (cloud.sessionGeneration != session) return '';
        if (body['uncollected'] == true) return fallback;
        final result = _lyricText(body);
        final lines = parseLyrics(result);
        if (lines.length < 2 ||
            lines.first.time == null ||
            lines.last.time! > track.duration + const Duration(seconds: 1)) {
          return fallback;
        }
        return result;
      } on Exception {
        return cloud.sessionGeneration == session ? fallback : '';
      }
    }

    var source = track.cloudLyricSource;
    if (source == null) {
      final body = await _catalogLyrics(track.remoteId);
      if (cloud.sessionGeneration != session) return '';
      if (body['uncollected'] != true) {
        final text = _lyricText(body);
        if (!track.isCloudDisk || parseLyrics(text).length > 1) return text;
        return matchedAlbum(text);
      }
      // Playlist uploads often have no catalog reference. Resolve from the
      // exact release before trusting a drive lyric for an unknown edition.
      if (track.isCloudDisk) {
        final verified = await matchedAlbum('');
        if (verified.isNotEmpty || cloud.sessionGeneration != session) {
          return verified;
        }
      }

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
      if (source == null) return track.isCloudDisk ? '' : _lyricText(body);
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
          if (lines.firstOrNull?.time != null &&
              !(lines.length == 1 &&
                  lines.first.time == Duration.zero &&
                  track.duration.inSeconds > 30)) {
            return uploaded;
          }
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
      if (source.catalogId == null && track.album.isEmpty) rethrow;
    }
    if (source.catalogId case final id? when id != source.uploadId) {
      final body = await _catalogLyrics(id);
      if (cloud.sessionGeneration != session) return '';
      final catalog = body['uncollected'] == true ? '' : _lyricText(body);
      if (parseLyrics(catalog).firstOrNull?.time != null) return catalog;
      if (uploaded.isEmpty) uploaded = catalog;
    }
    return track.cloudLyricSource != null || !track.isCloudDisk
        ? matchedAlbum(uploaded)
        : uploaded;
  }

  String _lyricText(dynamic body) {
    if (body is! Map || body['nolyric'] == true || body['pureMusic'] == true) {
      return '';
    }
    String text(dynamic entry) => switch (entry) {
      {'lyric': final String lyric} => lyric,
      final String lyric => lyric,
      _ => '',
    };
    final standard = text(body['lrc'] ?? body['lyric']);
    final yrc = text(body['yrc']);
    final wordTimed = yrc.trim().isEmpty ? text(body['klyric']) : yrc;
    final words = parseLyrics(wordTimed);
    final standardLines = parseLyrics(standard);
    final useWords = words.any((line) => line.words.isNotEmpty);
    final primary = useWords
        ? wordTimed
        : standardLines.firstOrNull?.time != null
        ? standard
        : words.firstOrNull?.time != null
        ? wordTimed
        : standardLines.isNotEmpty
        ? standard
        : words.isNotEmpty
        ? wordTimed
        : '';
    if (primary.trim().isEmpty) return '';
    final timedTranslation = useWords ? text(body['ytlrc']) : '';
    final translation = timedTranslation.isNotEmpty
        ? timedTranslation
        : text(body['tlyric']);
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

  /// Attempts to enrich a local track with missing artist, album, cover art,
  /// or lyrics by first parsing filename conventions and then matching online
  /// via NetEase Cloud Music (`cloudsearch` + `lyric` + cover image).
  Future<bool> enrichLocalTrack(String id, {bool force = false}) async {
    final library = localLibrary;
    if (library == null) return false;
    if (!force && _enrichedLocalIds.contains(id)) return false;
    final pending = _enrichingLocal[id];
    if (pending != null) return pending;
    final task = _doEnrichLocalTrack(library, id, force: force).whenComplete(
      () {
        _enrichingLocal.remove(id);
      },
    );
    _enrichingLocal[id] = task;
    return task;
  }

  Future<bool> _doEnrichLocalTrack(
    LocalMusicLibrary library,
    String id, {
    required bool force,
  }) async {
    final local = await library.track(id);
    if (local == null) return false;

    var updatedAny = false;
    var effectiveTitle = local.title.trim();
    var effectiveArtist = local.artist.trim();
    final filenameWasCombined =
        effectiveArtist.isEmpty && effectiveTitle.contains(' - ');

    // Step 1: offline filename split for already-indexed untagged files
    // (e.g. "坏女孩 - Six Teen" -> title="坏女孩", artist="Six Teen").
    if (filenameWasCombined) {
      final parsed = parseFilenameMetadata(effectiveTitle);
      if (parsed.title.isNotEmpty && parsed.artist.isNotEmpty) {
        effectiveTitle = parsed.title;
        effectiveArtist = parsed.artist;
        await library.updateTrackMetadata(
          id,
          title: parsed.title,
          artist: parsed.artist,
          overwriteExisting: true,
        );
        updatedAny = true;
      }
    }

    final coverExists =
        local.hasCover && await File.fromUri(local.coverUri).exists();
    final needArtist = force || effectiveArtist.isEmpty;
    final needAlbum = force || local.album.trim().isEmpty;
    final needLyrics = force || local.lyrics.trim().isEmpty;
    final needCover = force || !coverExists;
    if (!needArtist && !needAlbum && !needLyrics && !needCover) {
      _enrichedLocalIds.add(id);
      return updatedAny;
    }

    _enrichedLocalIds.add(id);

    // Step 2: online NetEase cloudsearch matching using clean title, artist, and duration.
    final cleanTitle = _cleanSearchTerm(effectiveTitle);
    final cleanArtist = _cleanSearchTerm(effectiveArtist);
    if (cleanTitle.isEmpty) return updatedAny;

    final artistTokens = effectiveArtist
        .split(RegExp(r'[/、,&]+'))
        .map(_cleanSearchTerm)
        .where((part) => part.isNotEmpty)
        .toList();
    final queries = <String>[
      if (cleanArtist.isNotEmpty) '$cleanTitle $cleanArtist',
      if (artistTokens.isNotEmpty &&
          '$cleanTitle ${artistTokens.first}' != '$cleanTitle $cleanArtist')
        '$cleanTitle ${artistTokens.first}',
      cleanTitle,
    ];

    StudioTrack? bestMatch;
    var bestScore = -999;
    for (final query in queries) {
      final candidates = await _searchOnlineCandidates(query);
      for (final candidate in candidates) {
        final score = _scoreLocalMatch(
          candidate,
          title: effectiveTitle,
          artist: effectiveArtist,
          durationMs: local.durationMs,
        );
        if (score > bestScore) {
          bestScore = score;
          bestMatch = candidate;
        }
      }
      if (bestScore >= 85) break;
    }

    if (bestMatch == null || bestScore < 50) return updatedAny;

    String? matchedLyrics;
    if (needLyrics) {
      try {
        final lyricBody = await _catalogLyrics(bestMatch.remoteId);
        if (lyricBody['uncollected'] != true) {
          final raw = _lyricText(lyricBody);
          if (raw.trim().isNotEmpty) matchedLyrics = raw;
        }
      } catch (_) {}
    }

    List<int>? matchedCover;
    if (needCover) {
      try {
        final artUri = await artwork(bestMatch, online: true);
        if (artUri != null) {
          final file = File.fromUri(artUri);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            if (isSupportedImageBytes(bytes)) matchedCover = bytes;
          }
        }
      } catch (_) {}
    }

    final titleHasPlaceholder =
        effectiveTitle.contains('_') &&
        _normalizeMatchKey(bestMatch.title) ==
            _normalizeMatchKey(effectiveTitle);
    final artistHasPlaceholder =
        effectiveArtist.contains('_') &&
        _normalizeMatchKey(bestMatch.artist) ==
            _normalizeMatchKey(effectiveArtist);
    final shouldUpdateTitle =
        force || filenameWasCombined || titleHasPlaceholder;
    final shouldUpdateArtist = needArtist || artistHasPlaceholder;
    final nextArtist = shouldUpdateArtist && bestMatch.artist.trim().isNotEmpty
        ? bestMatch.artist.trim()
        : null;
    final nextAlbum = needAlbum && bestMatch.album.trim().isNotEmpty
        ? bestMatch.album.trim()
        : null;
    final nextTitle = shouldUpdateTitle && bestMatch.title.trim().isNotEmpty
        ? bestMatch.title.trim()
        : null;

    if (nextTitle != null ||
        nextArtist != null ||
        nextAlbum != null ||
        matchedLyrics != null ||
        matchedCover != null) {
      await library.updateTrackMetadata(
        id,
        title: nextTitle,
        artist: nextArtist,
        album: nextAlbum,
        lyrics: matchedLyrics,
        coverBytes: matchedCover,
        overwriteExisting:
            force ||
            filenameWasCombined ||
            titleHasPlaceholder ||
            artistHasPlaceholder,
      );
      updatedAny = true;
    }
    return updatedAny;
  }

  Future<List<StudioTrack>> _searchOnlineCandidates(String term) async {
    try {
      final reply = await runFeature(NeteaseEndpoint.cloudsearch, {
        'keywords': term,
        'type': 1,
        'limit': 10,
      });
      final body = reply['body'];
      if (reply['status'] != 200 || body is! Map || body['code'] != 200) {
        return const [];
      }
      final result = body['result'];
      final songs = result is Map ? result['songs'] : null;
      if (songs is! List) return const [];
      return songs
          .map(StudioTrack.fromCloud)
          .whereType<StudioTrack>()
          .where((track) => !track.isLocal)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static String _cleanSearchTerm(String text) =>
      text.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _normalizeMatchKey(String text) {
    final cleaned = text
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_\-/\\()\[\]（）【】<>《》·,，.。!！?？:：;；"\x27]+'), '')
        .trim();
    // Preserve pure punctuation/symbol titles instead of collapsing them to empty.
    if (cleaned.isNotEmpty) return cleaned;
    return text.toLowerCase().replaceAll(RegExp(r'\s+'), '').trim();
  }

  static int _scoreLocalMatch(
    StudioTrack candidate, {
    required String title,
    required String artist,
    required int durationMs,
  }) {
    final normTitle = _normalizeMatchKey(title);
    final normCandTitle = _normalizeMatchKey(candidate.title);
    if (normTitle.isEmpty || normCandTitle.isEmpty) return -100;

    var score = 0;
    if (normCandTitle == normTitle) {
      score += 60;
    } else if ((normTitle.length >= 2 && normCandTitle.length >= 2 ||
            (normTitle.runes.length == 1 && normTitle.runes.first > 0x7f)) &&
        (normCandTitle.contains(normTitle) ||
            normTitle.contains(normCandTitle))) {
      score += 40;
    } else {
      final words = title
          .toLowerCase()
          .split(RegExp(r'[\s_\-/()（）<>]+'))
          .where((w) => w.length >= 2)
          .toList();
      if (words.isEmpty) return -50;
      final hits = words
          .where((w) => normCandTitle.contains(_normalizeMatchKey(w)))
          .length;
      if (hits == 0) return -50;
      score += ((hits / words.length) * 32).round();
    }

    if (artist.trim().isNotEmpty) {
      final normArtist = _normalizeMatchKey(artist);
      final normCandArtist = _normalizeMatchKey(candidate.artist);
      if (normArtist.isNotEmpty && normCandArtist.isNotEmpty) {
        if (normCandArtist == normArtist) {
          score += 40;
        } else {
          final tokens = artist
              .split(RegExp(r'[/、,&_]+'))
              .map(_normalizeMatchKey)
              .where((t) => t.length >= 2)
              .toList();
          final matched =
              tokens.any(normCandArtist.contains) ||
              normArtist.contains(normCandArtist);
          score += matched ? 30 : -15;
        }
      }
    }

    final candMs = candidate.duration.inMilliseconds;
    if (durationMs > 0 && candMs > 0) {
      final diff = (candMs - durationMs).abs();
      if (diff <= 2500) {
        score += 50;
      } else if (diff <= 6000) {
        score += 35;
      } else if (diff <= 12000) {
        score += 15;
      } else if (diff > 30000) {
        score -= 35;
      }
    }
    return score;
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

class PlaybackSelectionSuperseded implements Exception {
  const PlaybackSelectionSuperseded();
}

Future<NativeStudio> openStudio({Directory? storage}) async {
  final directory = storage ?? await studioSupportDirectory();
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
