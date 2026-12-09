part of 'social.dart';

int? _count(dynamic value) {
  final number = int.tryParse('$value');
  return number != null && number >= 0 ? number : null;
}

Map _payload(dynamic value) {
  if (value is! String) return _map(value);
  try {
    return _map(jsonDecode(value));
  } on FormatException {
    return const {};
  }
}

const _stockCoverId = '109951162868128395';

String? preferredCover(Iterable<String?> candidates) {
  for (final image in candidates.whereType<String>()) {
    if (Uri.parse(image).pathSegments.lastOrNull?.split('.').first !=
        _stockCoverId) {
      return image;
    }
  }
  return null;
}

String? profileBackground(Map data) => preferredCover([
  for (final key in ['backgroundUrl', 'backgroundImgUrl', 'backgroundImageUrl'])
    officialImage(data[key]),
  for (final key in [
    'backgroundImgIdStr',
    'backgroundImgId_str',
    'backgroundImgId',
  ])
    cloudImage([], [data[key]]),
]);

String? _pendant(Map profile) {
  for (final item in [
    profile['avatarDecoration'],
    profile['avatarPendant'],
    profile['pendantData'],
    profile['avatarDetail'],
  ]) {
    final data = _map(item);
    for (final image in [
      item,
      data['decorationUrl'],
      data['pendantUrl'],
      data['imageUrl'],
      data['imgUrl'],
      data['url'],
    ]) {
      final url = officialImage(image);
      if (url != null) return url;
    }
  }
  return officialImage(profile['avatarDecorationUrl']) ??
      officialImage(profile['pendantUrl']);
}

enum MemberTier { standard, vip, svip }

class Membership {
  const Membership(this.tier, [this.level]);
  final MemberTier tier;
  final int? level;
  String get label => switch (tier) {
    MemberTier.standard => '普通用户',
    MemberTier.vip => 'VIP',
    MemberTier.svip => 'SVIP',
  };
  static Membership? fromProfile(Map data) => switch (_count(data['vipType'])) {
    0 => const Membership(MemberTier.standard),
    10 || 11 => const Membership(MemberTier.vip),
    _ => null,
  };
  static Membership? fromVip(Map data, DateTime now) {
    bool active(Map item) {
      final expiry = _count(item['expireTime']);
      if (expiry != null) return expiry > now.millisecondsSinceEpoch;
      return item['isMember'] == true ||
          item['isSign'] == true && (_count(item['vipLevel']) ?? 0) > 0;
    }

    final plus = _map(data['redplus'] ?? data['redPlus']);
    final basic = _map(data['associator']);
    final level = _count(data['redVipLevel']);
    if (active(plus) || data['isSvip'] == true) {
      return Membership(MemberTier.svip, level);
    }
    if (active(basic) || data['isVip'] == true) {
      return Membership(MemberTier.vip, level);
    }
    return fromProfile(data);
  }
}

class SocialPost {
  SocialPost(
    this.id,
    this.author,
    this.time,
    this.text,
    this.pictures,
    this.shared,
    this.repost, {
    this.song,
    this.likes = 0,
    this.comments = 0,
    this.liked = false,
    this.threadId,
  });
  final String id, text, shared, repost;
  final SocialUser author;
  final int time;
  final List<String> pictures;
  final StudioTrack? song;
  int likes, comments;
  bool liked, liking = false;
  final _changes = StreamController<void>.broadcast(sync: true);
  Stream<void> get changes => _changes.stream;
  Future<void> toggleLike(SocialApi api) async {
    if (liking) return;
    final next = !liked;
    liking = true;
    _changes.add(null);
    try {
      await api.likePost(this, next);
      liked = next;
      likes = (likes + (next ? 1 : -1)).clamp(0, 1 << 52);
    } finally {
      liking = false;
      _changes.add(null);
    }
  }

  void replied() {
    comments++;
    _changes.add(null);
  }

  final String? threadId;
  static SocialPost? parse(dynamic raw) {
    final item = _map(raw),
        author = SocialUser.parse(item['user']),
        id = socialId(item['id']);
    if (id == null || author == null) return null;
    final content = _payload(item['json']);
    final original = _map(content['event']);
    final song =
        StudioTrack.fromCloud(content['song']) ??
        StudioTrack.fromCloud(_payload(original['json'])['song']);
    final info = _map(item['info']);
    final thread = _text(
      _map(info['commentThread'])['id'] ??
          info['threadId'] ??
          item['threadId'] ??
          item['commentThreadId'],
    );
    final originalAuthor = SocialUser.parse(original['user']);
    final originalText = _text(_payload(original['json'])['msg']);
    final text = _text(content['msg'] ?? item['msg']);
    final pictures = [
      for (final pic in _list(item['pics']).whereType<Map>())
        if ((officialImage(pic['originUrl']) ??
                officialImage(pic['squareUrl']) ??
                officialImage(pic['rectangleUrl']))
            case final String url)
          url,
    ];
    final shared =
        [
          for (final kind in const {
            'song': '单曲',
            'album': '专辑',
            'playlist': '歌单',
            'video': '视频',
            'mv': 'MV',
          }.entries)
            if (_text(
                  _map(content[kind.key])['name'] ??
                      _map(content[kind.key])['title'],
                )
                case final name when name.isNotEmpty)
              '${kind.value} · $name',
        ].firstOrNull ??
        '';
    final repost = original.isEmpty
        ? ''
        : [
            if (originalAuthor != null) '@${originalAuthor.name}',
            originalText,
          ].where((part) => part.isNotEmpty).join('：');
    if (text.isEmpty &&
        pictures.isEmpty &&
        shared.isEmpty &&
        repost.isEmpty &&
        song == null) {
      return null;
    }
    return SocialPost(
      id,
      author,
      _integer(item['showTime'] ?? item['eventTime']),
      text,
      pictures,
      shared,
      repost,
      song: song,
      likes: _integer(info['likedCount'] ?? item['likedCount']),
      comments: _integer(info['commentCount'] ?? item['commentCount']),
      liked: info['liked'] == true,
      threadId: RegExp(r'^A_EV_2_\d+(?:_\d+)?$').hasMatch(thread)
          ? thread
          : 'A_EV_2_${id}_${author.id}',
    );
  }
}

class HeardTrack {
  const HeardTrack(this.track, this.time, [this.count, this.deviceCount = 0]);
  final StudioTrack track;
  final int time;
  final int? count;
  final int deviceCount;
}

class HeardAlbum {
  const HeardAlbum(this.id, this.name, this.artist, this.cover);
  final String id, name, artist;
  final String? cover;
  static HeardAlbum? parse(dynamic raw) {
    final item = _map(raw),
        nested = _map(item['data']),
        album = nested.isNotEmpty ? nested : item,
        id = socialId(album['id'] ?? item['resourceId']);
    final name = _text(album['name']);
    if (id == null || name.isEmpty) return null;
    final primaryArtist = _text(_map(album['artist'])['name']);
    final artistList = _list(album['artists'])
        .whereType<Map>()
        .map((entry) => _text(entry['name']))
        .where((part) => part.isNotEmpty)
        .join(' / ');
    return HeardAlbum(
      id,
      name,
      primaryArtist.isNotEmpty ? primaryArtist : artistList,
      cloudImage(
        [album['picUrl'], album['blurPicUrl'], album['cover']],
        [album['picId_str'], album['picId']],
      ),
    );
  }
}

Duration? _listeningTime(Map data) {
  for (final (key, multiplier) in const [
    ('totalDurationMs', 1),
    ('totalListenTimeMs', 1),
    ('totalTimeMs', 1),
    ('totalListenTimeSeconds', 1000),
    ('totalListenSeconds', 1000),
    ('totalDurationSeconds', 1000),
    ('totalSeconds', 1000),
    ('totalListenMinutes', 60000),
    ('totalListenTimeMinutes', 60000),
    ('totalMinutes', 60000),
    ('totalListenHours', 3600000),
  ]) {
    final number = _count(data[key]);
    if (number != null) return Duration(milliseconds: number * multiplier);
  }
  final unit = _text(data['timeUnit'] ?? data['unit']).toLowerCase();
  final raw =
      data['totalListenTime'] ??
      data['totalTime'] ??
      data['totalDuration'] ??
      data['listenTime'];
  final number = num.tryParse('$raw');
  final multiplier = switch (unit) {
    'ms' || 'milliseconds' || '毫秒' => 1,
    's' || 'seconds' || '秒' => 1000,
    'min' || 'minutes' || '分钟' => 60000,
    'h' || 'hours' || '小时' => 3600000,
    _ => null,
  };
  return number != null && number.isFinite && number >= 0 && multiplier != null
      ? Duration(milliseconds: (number * multiplier).round())
      : null;
}

String listeningLabel(Duration value) {
  final hours = value.inMilliseconds / Duration.millisecondsPerHour;
  if (hours > 0 && hours < .01) return '<0.01 小时';
  return '${hours.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} 小时';
}

String? _durationLabel(Map data) {
  final parsed = _listeningTime(data);
  if (parsed != null) return listeningLabel(parsed);
  for (final field in [
    'totalListenTimeDesc',
    'totalListenTime',
    'totalListenDuration',
    'totalTimeDesc',
    'totalTime',
    'durationText',
  ]) {
    final text = _text(data[field]);
    if (RegExp(r'^(?:\d+(?:\.\d+)?\s*(?:天|小时|分钟|秒)\s*)+$').hasMatch(text)) {
      var seconds = 0.0;
      for (final part in RegExp(
        r'(\d+(?:\.\d+)?)\s*(天|小时|分钟|秒)',
      ).allMatches(text)) {
        seconds +=
            double.parse(part[1]!) *
            const {'天': 86400, '小时': 3600, '分钟': 60, '秒': 1}[part[2]]!;
      }
      return listeningLabel(Duration(milliseconds: (seconds * 1000).round()));
    }
  }
  return null;
}

String? _reportedTime(dynamic raw, [int depth = 0]) {
  if (depth > 3) return null;
  if (raw is! Map) return _durationLabel({'totalTime': raw});
  final direct = _durationLabel(raw);
  if (direct != null) return direct;
  final measured = _listeningTime({
    'totalTime': raw['value'] ?? raw['time'] ?? raw['duration'],
    'unit': raw['timeUnit'] ?? raw['unit'],
  });
  if (measured != null) return listeningLabel(measured);
  final parts = <String>[];
  for (final (key, label) in const [
    ('day', '天'),
    ('hour', '小时'),
    ('minute', '分钟'),
    ('second', '秒'),
  ]) {
    final value = _count(raw[key] ?? raw['${key}s']);
    if (value != null) parts.add('$value$label');
  }
  if (parts.isNotEmpty) return _durationLabel({'durationText': parts.join('')});
  for (final key in [
    'total',
    'totalListenTime',
    'totalListenDuration',
    'totalDuration',
    'totalTime',
    'listenTime',
  ]) {
    if (raw[key] is Map) {
      final label = _reportedTime(raw[key], depth + 1);
      if (label != null) return label;
    }
  }
  return null;
}

extension ProfileActivity on SocialApi {
  Future<Membership?> membership(String uid) async {
    final data = _map(
      (await _body(NeteaseEndpoint.vipInfoV2, {'uid': uid}))['data'],
    );
    if (data['userId'] != null && socialId(data['userId']) != uid) return null;
    return Membership.fromVip(data, DateTime.now());
  }

  Future<({String? background, String? pendant})?> decoration(
    String uid,
  ) async {
    final body = await _body(NeteaseEndpoint.userDetailNew, {'uid': uid});
    final data = body['data'] is Map ? _map(body['data']) : body;
    final profile = _map(data['profile'] ?? data['userProfile']);
    if (socialId(profile['userId'] ?? data['userId']) != uid) return null;
    return (
      background: preferredCover([
        profileBackground(profile),
        profileBackground(data),
      ]),
      pendant: _pendant(profile) ?? _pendant(data),
    );
  }

  Future<String?> pendant(String uid) async => (await decoration(uid))?.pendant;

  Future<SocialPage<SocialPost>> posts(int before, {String? author}) async {
    final body = author == null
        ? await _body(NeteaseEndpoint.event, {
            'pagesize': SocialApi.pageSize,
            'lasttime': before,
          })
        : await _body(NeteaseEndpoint.userEvent, {
            'uid': author,
            'limit': SocialApi.pageSize,
            'lasttime': before,
          });
    final rows = _list(body['events'] ?? body['event']);
    final next = _count(body['lasttime'] ?? body['lastTime']);
    return SocialPage(
      rows
          .map(SocialPost.parse)
          .whereType<SocialPost>()
          .where((post) => author == null || post.author.id == author)
          .toList(),
      next:
          rows.isNotEmpty &&
              body['more'] == true &&
              next != null &&
              next > 0 &&
              (before < 0 || next < before)
          ? next
          : null,
    );
  }

  Future<String?> listeningTotal() async {
    final body = await _body(NeteaseEndpoint.listenDataTotal, {});
    final data = _map(body['data']);
    if (data['totalDuration'] != null &&
        data['unit'] == null &&
        data['timeUnit'] == null) {
      final seconds = num.tryParse('${data['totalDuration']}');
      if (seconds != null && seconds.isFinite && seconds >= 0) {
        return listeningLabel(Duration(milliseconds: (seconds * 1000).round()));
      }
    }
    return _reportedTime(data);
  }

  /// 上报单曲有效听歌时长，供网易云统计「累计听歌时长」与听歌记录。
  /// 优先走新版 `scrobble_v1`（加密 NCBL 日志），失败时回退传统 `scrobble` 接口。
  Future<bool> reportPlay({
    required String songId,
    required int playedSeconds,
    int? totalSeconds,
    String? sourceId,
    String? level,
    bool completed = false,
  }) async {
    if (socialId(songId) == null || playedSeconds <= 0) return false;
    final total = totalSeconds != null && totalSeconds > 0
        ? totalSeconds
        : playedSeconds;
    final clampedPlayed = playedSeconds > total ? total : playedSeconds;
    final src = (sourceId != null && socialId(sourceId) != null)
        ? sourceId
        : songId;
    try {
      final reply = await call(NeteaseEndpoint.scrobbleV1, {
        'id': songId,
        'sourceid': src,
        'time': clampedPlayed,
        'total': total,
        if (level != null && level.isNotEmpty) 'level': level,
        'end': completed ? 'playend' : 'interrupt',
      });
      final body = reply['body'];
      if (reply['status'] == 200 && body is Map && body['code'] == 200) {
        return true;
      }
    } catch (_) {
      // Fall through to legacy scrobble endpoint.
    }
    try {
      final fallback = await call(NeteaseEndpoint.scrobble, {
        'id': songId,
        'sourceid': src,
        'time': clampedPlayed,
      });
      final body = fallback['body'];
      return fallback['status'] == 200 && body is Map && body['code'] == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<HeardTrack>> footprints() async {
    final data = _map(
      (await _body(NeteaseEndpoint.recordRecentSong, {'limit': 100}))['data'],
    );
    return [
      for (final row in _list(data['list']).whereType<Map>())
        if (StudioTrack.fromCloud(row['data']) case final StudioTrack track)
          HeardTrack(
            track,
            _integer(row['playTime']),
            _count(row['playCount']),
          ),
    ];
  }

  Future<List<HeardTrack>> countedFootprints(String uid) async {
    final recent = await footprints();
    if (recent.every((row) => row.count != null)) return recent;
    final counts = <String, int>{};
    try {
      final result = await _body(NeteaseEndpoint.userRecord, {
        'uid': uid,
        'type': 0,
      });
      for (final entry in _list(result['allData']).whereType<Map>()) {
        final id = socialId(_map(entry['song'])['id']),
            count = _count(entry['playCount']);
        if (id != null && count != null) counts[id] = count;
      }
    } on Exception {
      return recent;
    }
    return [
      for (final row in recent)
        HeardTrack(
          row.track,
          row.time,
          row.count ?? counts[row.track.remoteId],
        ),
    ];
  }

  Future<List<HeardAlbum>> records() async {
    final data = _map(
      (await _body(NeteaseEndpoint.recordRecentAlbum, {'limit': 100}))['data'],
    );
    final ids = <String>{};
    return _list(data['list'])
        .map(HeardAlbum.parse)
        .whereType<HeardAlbum>()
        .where((album) => ids.add(album.id))
        .toList();
  }

  Future<List<StudioTrack>> albumSongs(String id) async =>
      _list((await _body(NeteaseEndpoint.album, {'id': id}))['songs'])
          .map(StudioTrack.fromCloud)
          .whereType<StudioTrack>()
          .toList();
}
