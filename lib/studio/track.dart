import 'dart:convert';

import 'package:crypto/crypto.dart';

String? officialImage(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  final raw = value.trim();
  final uri = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort && uri.port != 443 && uri.port != 80 ||
      !const [
        'music.126.net',
        'music.163.com',
        'music.127.net',
      ].any((host) => uri.host == host || uri.host.endsWith('.$host'))) {
    return null;
  }
  return uri.replace(scheme: 'https', port: 443).toString();
}

String? _albumArt(Map record, dynamic album) {
  return cloudImage(
    [
      if (album is Map) album['picUrl'],
      if (album is Map) album['blurPicUrl'],
      record['picUrl'],
      record['coverUrl'],
      record['coverImgUrl'],
    ],
    [
      if (album is Map) ...[
        album['pic_str'],
        album['picId_str'],
        album['pic'],
        album['picId'],
      ],
    ],
  );
}

const cloudImageHeaders = {'Referer': 'https://music.163.com/'};

Iterable<String> cloudImageCandidates(String? source) sync* {
  final url = officialImage(source);
  if (url == null) return;
  final uri = Uri.parse(url);
  if (!RegExp(r'^p\d+\.music\.126\.net$').hasMatch(uri.host)) {
    yield url;
    return;
  }
  for (final host in {
    if (uri.host == 'p1.music.126.net') 'p3.music.126.net',
    uri.host,
    'p3.music.126.net',
    'p4.music.126.net',
  }) {
    yield uri.replace(host: host).toString();
  }
}

String? cloudThumbnail(String? source, int pixels) {
  final url = officialImage(source);
  if (url == null) return null;
  final uri = Uri.parse(url);
  final size = pixels.clamp(48, 1200);
  return uri
      .replace(
        queryParameters: {...uri.queryParameters, 'param': '${size}y$size'},
      )
      .toString();
}

String? cloudImage(List<dynamic> urls, [List<dynamic> ids = const []]) {
  for (final item in urls) {
    final url = officialImage(item);
    if (url != null) return url;
  }
  final number = ids
      .map((id) => '$id')
      .where(RegExp(r'^[1-9]\d{0,22}$').hasMatch)
      .firstOrNull;
  if (number == null) return null;
  const salt = '3go8&\$8*3*3h0k(2)2';
  final hash = base64Url.encode(
    md5.convert([
      for (var index = 0; index < number.length; index++)
        number.codeUnitAt(index) ^ salt.codeUnitAt(index % salt.length),
    ]).bytes,
  );
  return 'https://p3.music.126.net/$hash/$number.jpg';
}

class ArtistCredit {
  const ArtistCredit(this.name, {this.artistId, this.userId, this.avatar});
  final String name;
  final String? artistId, userId, avatar;
  bool get linked => artistId != null || userId != null;
  static String? identifier(dynamic value) =>
      RegExp(r'^[1-9]\d{0,21}$').hasMatch('$value') ? '$value' : null;
  static ArtistCredit? parse(dynamic row) {
    if (row is! Map || row['name'] is! String) return null;
    final name = (row['name'] as String).trim();
    return name.isEmpty
        ? null
        : ArtistCredit(
            name,
            artistId: identifier(row['id']),
            userId: identifier(row['userId'] ?? row['accountId']),
            avatar: cloudImage([
              row['img1v1Url'],
              row['avatar'],
              row['picUrl'],
            ]),
          );
  }

  Map<String, dynamic> toRecord() => {
    'name': name,
    'id': ?artistId,
    'userId': ?userId,
    'img1v1Url': ?avatar,
  };
}

typedef CloudLyricSource = ({String uploadId, String? catalogId});

class StudioTrack {
  const StudioTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.credits = const [],
    this.album = '',
    this.duration = Duration.zero,
    this.art,
    this.mvId,
    this.cloudLyricSource,
    this.isCloudDisk = false,
    this.hasLocalCover = false,
  });
  final String id, title, artist, album;
  final List<ArtistCredit> credits;
  final Duration duration;

  final String? art, mvId;
  final CloudLyricSource? cloudLyricSource;
  final bool isCloudDisk;
  final bool hasLocalCover;

  bool get hasMv => mvId != null;
  bool get isLocal => id.startsWith('local:');
  /// Whether this track belongs to NetEase's public online catalog and can be
  /// synchronized across members in a Listen Together room.
  bool get canSyncTogether => !isLocal && !isCloudDisk;
  String get credit => artist.isEmpty ? '未知艺术家' : artist;
  String get remoteId =>
      id.startsWith('cloud:') ? id.substring('cloud:'.length) : id;
  Map<String, dynamic> toRecord() => {
    'id': remoteId,
    if (isLocal) 'local': true,
    if (isLocal && hasLocalCover) 'hasCover': true,
    'name': title,
    'dt': duration.inMilliseconds,
    'ar': credits.isEmpty
        ? [
            if (artist.isNotEmpty) {'name': artist},
          ]
        : credits.map((item) => item.toRecord()).toList(),
    'al': {'name': album, 'picUrl': ?officialImage(art)},
    'mv': ?mvId,
    if (isCloudDisk) 'cloudDisk': true,
    if (cloudLyricSource case final source?)
      'cloudLyricSource': {
        'upload': source.uploadId,
        'catalog': ?source.catalogId,
      },
  };

  static StudioTrack? fromCloudUpload(dynamic row) {
    if (row is! Map) return null;
    final simple = row['simpleSong'] is Map
        ? row['simpleSong'] as Map
        : const {};
    final uploadId = ArtistCredit.identifier(row['songId']);
    final catalogId = ArtistCredit.identifier(simple['id']);
    bool named(dynamic value) => value is String && value.trim().isNotEmpty;
    final artists = simple['ar'] ?? simple['artists'];
    return fromCloud({
      ...simple,
      'id': uploadId ?? catalogId,
      'name': [
        simple['name'],
        row['songName'],
        row['fileName'],
      ].where(named).firstOrNull,
      if ((artists is! List || artists.isEmpty) && named(row['artist']))
        'ar': [
          {'name': row['artist']},
        ],
      if (simple['al'] == null &&
          simple['album'] == null &&
          named(row['album']))
        'al': {'name': row['album']},
      'cloudDisk': true,
      if (uploadId != null)
        'cloudLyricSource': {'upload': uploadId, 'catalog': ?catalogId},
    });
  }

  static StudioTrack? fromCloud(dynamic record) {
    if (record is! Map ||
        record['name'] is! String ||
        (record['name'] as String).trim().isEmpty) {
      return null;
    }
    final rawId = '${record['id']}';
    final isLocal = record['local'] == true || rawId.startsWith('local:');
    if (isLocal
        ? !RegExp(r'^local:[a-f0-9]{64}$').hasMatch(rawId)
        : !RegExp(r'^\d+$').hasMatch(rawId)) {
      return null;
    }
    final artists = record['ar'] ?? record['artists'];
    final credits = artists is List
        ? artists
              .map(ArtistCredit.parse)
              .whereType<ArtistCredit>()
              .toList(growable: false)
        : const <ArtistCredit>[];
    final album = record['al'] ?? record['album'];
    final millis = int.tryParse('${record['dt'] ?? record['duration']}') ?? 0;
    final source = record['cloudLyricSource'];
    final upload = source is Map
        ? ArtistCredit.identifier(source['upload'])
        : null;
    final hasCloudSource = upload != null && upload == rawId;
    final cloudDisk =
        !isLocal &&
        (record['cloudDisk'] == true ||
            record['pc'] is Map ||
            record['t'] == 1 ||
            record['t'] == '1' ||
            hasCloudSource);
    return StudioTrack(
      id: isLocal ? rawId : 'cloud:$rawId',
      title: record['name'],
      artist: credits.map((item) => item.name).join(' / '),
      credits: credits,
      album: album is Map && album['name'] is String ? album['name'] : '',
      duration: Duration(milliseconds: millis < 0 ? 0 : millis),

      art: _albumArt(record, album),
      mvId: isLocal
          ? null
          : ArtistCredit.identifier(record['mv']) ??
                ArtistCredit.identifier(record['mvid']),
      cloudLyricSource: !hasCloudSource
          ? null
          : (
              uploadId: upload,
              catalogId: ArtistCredit.identifier(source['catalog']),
            ),
      isCloudDisk: cloudDisk,
      hasLocalCover: isLocal && record['hasCover'] == true,
    );
  }
}

String clockText(Duration value) =>
    '${value.inMinutes}:${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';
