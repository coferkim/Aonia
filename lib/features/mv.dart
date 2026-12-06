import '../api/netease.dart';
import '../studio/track.dart';
import 'service.dart';

const _mvMediaDomains = [
  '126.net',
  '127.net',
  '163.com',
  '163yun.com',
  'netease.com',
];

const _defaultResolutions = [1080, 720, 480, 240];

/// Validates a NetEase MV media URL (video stream or cover) to official CDN domains.
String? officialMvMediaUrl(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  final raw = value.trim();
  final uri = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 80 && uri.port != 443)) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final allowed = _mvMediaDomains.any(
    (domain) => host == domain || host.endsWith('.$domain'),
  );
  return allowed ? uri.toString() : null;
}

class SongMv {
  const SongMv({
    required this.id,
    required this.title,
    required this.artist,
    required this.streamUrl,
    required this.resolution,
    required this.resolutions,
    this.cover,
    this.publishTime = '',
    this.description = '',
    this.playCount = 0,
    this.duration = Duration.zero,
    this.fallbackUrls = const {},
  });

  final String id, title, artist, streamUrl, publishTime, description;
  final String? cover;
  final int resolution, playCount;
  final List<int> resolutions;
  final Duration duration;
  final Map<int, String> fallbackUrls;

  String get pageUrl => 'https://music.163.com/#/mv?id=$id';
}

({List<int> resolutions, Map<int, String> fallbackUrls}) _parseBrs(
  dynamic raw,
) {
  final resolutions = <int>{};
  final fallbackUrls = <int, String>{};
  if (raw is List) {
    for (final item in raw) {
      if (item is Map) {
        final br = int.tryParse('${item['br']}');
        if (br != null && br > 0) {
          resolutions.add(br);
          final url = officialMvMediaUrl(item['url']);
          if (url != null) fallbackUrls[br] = url;
        }
      }
    }
  } else if (raw is Map) {
    for (final entry in raw.entries) {
      final br = int.tryParse('${entry.key}');
      if (br != null && br > 0) {
        resolutions.add(br);
        final url = officialMvMediaUrl(entry.value);
        if (url != null) fallbackUrls[br] = url;
      }
    }
  }
  final sorted = resolutions.toList()..sort((a, b) => b.compareTo(a));
  return (resolutions: sorted, fallbackUrls: fallbackUrls);
}

String _mvArtistText(Map detail, String fallback) {
  final artists = detail['artists'];
  if (artists is List) {
    final names = artists
        .whereType<Map>()
        .map((item) => item['name'])
        .whereType<String>()
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    if (names.isNotEmpty) return names.join(' / ');
  }
  final single = detail['artistName'];
  if (single is String && single.trim().isNotEmpty) return single.trim();
  return fallback;
}

/// Fetches a single resolution stream URL for [mvId].
Future<({int resolution, String url})> loadMvStreamUrl(
  FeatureCall call,
  String mvId,
  int resolution, {
  Map<int, String> fallbackUrls = const {},
}) async {
  final reply = FeatureReply(
    await call(NeteaseEndpoint.mvUrl, {'id': mvId, 'r': resolution}),
  );
  reply.requireSuccess();
  final data = reply.data is Map ? reply.data as Map : const {};
  final resolvedUrl =
      officialMvMediaUrl(data['url']) ?? fallbackUrls[resolution];
  if (resolvedUrl != null) {
    final actual = int.tryParse('${data['r']}') ?? resolution;
    return (resolution: actual > 0 ? actual : resolution, url: resolvedUrl);
  }
  final msg = data['msg'];
  if (msg is String && msg.trim().isNotEmpty) {
    throw FeatureFailure(msg.trim());
  }
  throw const FeatureFailure('暂时无法获取该清晰度的 MV 视频地址');
}

/// Loads MV metadata via `/mv/detail` and resolves the highest playable stream via `/mv/url`.
Future<SongMv> loadSongMv(
  FeatureCall call,
  String mvId, {
  int? preferredResolution,
  String fallbackTitle = '',
  String fallbackArtist = '',
  String? fallbackCover,
}) async {
  Map detail = const {};
  try {
    final detailReply = FeatureReply(
      await call(NeteaseEndpoint.mvDetail, {'mvid': mvId}),
    );
    if (detailReply.ok && detailReply.data is Map) {
      detail = detailReply.data as Map;
    }
  } catch (_) {
    // Proceed to fetch the playable MV URL even if metadata fails transiently.
  }

  final parsedBrs = _parseBrs(detail['brs']);
  final candidates = <int>[
    if (preferredResolution != null && preferredResolution > 0)
      preferredResolution,
    ...parsedBrs.resolutions,
    ..._defaultResolutions,
  ];
  final ordered = <int>[];
  for (final br in candidates) {
    if (!ordered.contains(br)) ordered.add(br);
  }

  String? streamUrl;
  var activeResolution = ordered.first;
  String? lastError;
  for (final br in ordered) {
    try {
      final result = await loadMvStreamUrl(
        call,
        mvId,
        br,
        fallbackUrls: parsedBrs.fallbackUrls,
      );
      streamUrl = result.url;
      activeResolution = result.resolution;
      break;
    } on FeatureFailure catch (failure) {
      lastError = failure.message;
    }
  }
  if (streamUrl == null) {
    throw FeatureFailure(lastError ?? '暂时无法获取该 MV 的播放地址');
  }

  final resolutions = <int>{...parsedBrs.resolutions, activeResolution}
      .toList()
    ..sort((a, b) => b.compareTo(a));
  final rawName = detail['name'];
  final title = rawName is String && rawName.trim().isNotEmpty
      ? rawName.trim()
      : fallbackTitle;
  final artist = _mvArtistText(detail, fallbackArtist);
  final cover =
      officialImage(detail['cover']) ??
      officialImage(detail['coverUrl']) ??
      officialImage(fallbackCover);
  final publish = detail['publishTime'];
  final desc = detail['desc'];
  final durationMs = int.tryParse('${detail['duration']}') ?? 0;

  return SongMv(
    id: mvId,
    title: title,
    artist: artist,
    cover: cover,
    streamUrl: streamUrl,
    resolution: activeResolution,
    resolutions: resolutions,
    publishTime: publish is String ? publish.trim() : '',
    description: desc is String ? desc.trim() : '',
    playCount: int.tryParse('${detail['playCount']}') ?? 0,
    duration: Duration(milliseconds: durationMs > 0 ? durationMs : 0),
    fallbackUrls: parsedBrs.fallbackUrls,
  );
}
