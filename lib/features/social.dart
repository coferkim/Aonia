import 'dart:async';
import 'dart:convert';

import '../api/netease.dart';
import '../studio/track.dart';
import 'service.dart';

part 'profile_activity.dart';
part 'playlist_library.dart';
part 'listening_shelves.dart';

String? socialId(dynamic value) =>
    RegExp(r'^[1-9]\d{0,21}$').hasMatch('$value') ? '$value' : null;
int _integer(dynamic value) => int.tryParse('$value') ?? 0;
String _text(dynamic value) => value is String ? value.trim() : '';
Map _map(dynamic value) => value is Map ? value : const {};
List _list(dynamic value) => value is List ? value : const [];

class SocialUser {
  const SocialUser(
    this.id,
    this.name, {
    this.avatar,
    this.signature = '',
    this.follows,
    this.followers,
    this.cover,
    this.pendant,
    this.avatarBadge,
    this.level,
    this.membership,
    this.artistId,
    this.followed = false,
  });
  final String id, name, signature;
  final String? avatar, cover, pendant, avatarBadge;
  final int? follows, followers, level;
  final Membership? membership;
  final String? artistId;
  final bool followed;
  static SocialUser? parse(dynamic raw, {Map detail = const {}}) {
    final user = _map(raw), id = socialId(user['userId'] ?? user['id']);
    if (id == null) return null;
    final name = _text(user['nickname']);
    return SocialUser(
      id,
      name.isEmpty ? '网易云用户' : name,
      avatar: cloudImage(
        [user['avatarUrl']],
        [user['avatarImgIdStr'], user['avatarImgId_str'], user['avatarImgId']],
      ),
      cover: preferredCover([
        profileBackground(user),
        profileBackground(detail),
      ]),
      signature: _text(user['signature']),
      follows: _count(user['follows']),
      followers: _count(user['followeds']),
      level: _count(detail['level'] ?? user['level']),
      membership: Membership.fromProfile(user),
      artistId:
          socialId(user['artistId']) ??
          socialId(detail['artistId']) ??
          socialId(_map(detail['artist'])['id']),
      followed: user['followed'] == true || user['followed'] == 1,
      pendant: _pendant(user) ?? _pendant(detail),
      avatarBadge: officialImage(_map(user['avatarDetail'])['identityIconUrl']),
    );
  }
}

class SocialPlaylist {
  const SocialPlaylist(
    this.id,
    this.name,
    this.cover,
    this.count, {
    this.owner,
    this.ownerName,
    this.special = 0,
    this.privacy = 0,
    this.subscribed = false,
  });
  final String id, name;
  final String? owner;
  final String? ownerName;
  final int special;
  final int privacy;
  final bool subscribed;
  bool get isPrivate => privacy != 0;
  bool get isLocal => id.startsWith('local:');
  bool writableBy(String? uid) => isLocal || (uid != null && owner == uid);
  bool deletableBy(String? uid) => writableBy(uid) && special == 0;
  SocialPlaylist copyWith({bool? subscribed}) => SocialPlaylist(
    id,
    name,
    cover,
    count,
    owner: owner,
    ownerName: ownerName,
    special: special,
    privacy: privacy,
    subscribed: subscribed ?? this.subscribed,
  );
  static SocialPlaylist local(String id, String name, int count) =>
      SocialPlaylist(id, name, null, count, owner: 'local');
  final String? cover;
  final int count;
  static SocialPlaylist? parse(dynamic raw) {
    final item = _map(raw), id = socialId(item['id']);
    if (id == null) return null;
    return SocialPlaylist(
      id,
      _text(item['name']),
      cloudImage(
        [item['coverImgUrl'], item['picUrl'], item['coverUrl'], item['cover']],
        [
          item['coverImgId_str'],
          item['coverImgIdStr'],
          item['coverImgId'],
          item['picId_str'],
          item['picId'],
        ],
      ),
      _integer(item['trackCount']),
      owner: socialId(
        item['userId'] ?? item['creatorId'] ?? _map(item['creator'])['userId'],
      ),
      ownerName: _text(
        _map(item['creator'])['nickname'] ??
            _map(item['user'])['nickname'] ??
            item['creatorName'],
      ),
      special: _integer(item['specialType']),
      privacy: _integer(item['privacy']),
      subscribed: item['subscribed'] == true || item['subscribed'] == 1,
    );
  }
}

class SocialComment {
  const SocialComment(
    this.id,
    this.author,
    this.content,
    this.count,
    this.time, {
    this.liked = false,
    this.quotes = const [],
    this.replies = 0,
  });
  final String id, content;
  final SocialUser? author;
  final int count, time, replies;
  final bool liked;
  final List<String> quotes;
  static SocialComment? parse(dynamic raw) {
    final item = _map(raw),
        id = socialId(item['commentId']),
        content = _text(item['content']);
    return id == null || content.isEmpty
        ? null
        : SocialComment(
            id,
            SocialUser.parse(item['user']),
            content,
            _integer(item['likedCount']),
            _integer(item['time']),
            liked: item['liked'] == true,
            replies:
                _count(item['replyCount']) ??
                _count(_map(item['showFloorComment'])['replyCount']) ??
                0,
            quotes: [
              for (final parent in _list(item['beReplied']).whereType<Map>())
                '${SocialUser.parse(parent['user'])?.name ?? '用户'}：${_text(parent['content']).isEmpty ? '原评论已删除' : _text(parent['content'])}',
            ],
          );
  }
}

bool _validRoomToken(dynamic value) =>
    value != null && RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch('$value');

bool _trustedNeteaseUri(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'orpheus') return true;
  if (scheme != 'https' && scheme != 'http') return false;
  final host = uri.host.toLowerCase();
  return host == 'music.163.com' || host.endsWith('.music.163.com');
}

String _decodeSafely(String value) {
  try {
    return Uri.decodeComponent(value);
  } catch (_) {
    return value;
  }
}

final _neteaseLinkPattern = RegExp(
  r'''(?:https?://(?:[a-z0-9-]+\.)*music\.163\.com|orpheus://)[^\s<>"'\u3000\uFF0C\u3002]+''',
  caseSensitive: false,
);

/// Extracts and unpacks trusted NetEase deep links (including single- and
/// double-URL-encoded `orpheus://open?url1=...` wrappers).
List<Uri> _expandNeteaseUris(Iterable<String?> sources) {
  final queue = <String>[];
  final seen = <String>{};
  void enqueue(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || queue.length >= 24) return;
    if (seen.add(trimmed)) queue.add(trimmed);
  }

  for (final raw in sources) {
    if (raw == null) continue;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    enqueue(trimmed);
    for (final match in _neteaseLinkPattern.allMatches(trimmed)) {
      enqueue(match.group(0)!);
    }
  }

  final out = <Uri>[];
  for (var i = 0; i < queue.length && i < 24; i++) {
    final current = queue[i];
    final uri = Uri.tryParse(current);
    if (uri == null || !_trustedNeteaseUri(uri)) {
      final decoded = _decodeSafely(current);
      if (decoded != current) enqueue(decoded);
      continue;
    }
    out.add(uri);
    for (final key in const [
      'url1',
      'url2',
      'url',
      'scheme',
      'targetUrl',
      'redirectUrl',
    ]) {
      final nested = uri.queryParameters[key];
      if (nested == null || nested.trim().isEmpty) continue;
      enqueue(nested);
      final once = _decodeSafely(nested);
      enqueue(once);
      final twice = _decodeSafely(once);
      enqueue(twice);
    }
    if (uri.fragment.isNotEmpty) {
      final frag = uri.fragment.startsWith('/')
          ? uri.fragment
          : '/${uri.fragment}';
      enqueue('https://music.163.com$frag');
    }
  }
  return out;
}

class SocialMessageInvite {
  const SocialMessageInvite({
    required this.roomId,
    required this.inviterId,
    this.songId,
    this.title = '一起听邀请',
    this.subtitle = '邀请你一起听歌',
    this.cover,
  });

  final String roomId;
  final String inviterId;
  final String? songId;
  final String title;
  final String subtitle;
  final String? cover;

  Uri get shareUri => Uri.https('st.music.163.com', '/listen-together/share/', {
    'roomId': roomId,
    'inviterId': inviterId,
    'songId': ?songId,
  });

  static SocialMessageInvite? parseSources(
    Iterable<String?> sources, {
    String? title,
    String? subtitle,
    String? cover,
  }) {
    for (final uri in _expandNeteaseUris(sources)) {
      final full = '${uri.host}${uri.path}'.toLowerCase();
      final isTogether =
          full.contains('listen-together') || full.contains('listentogether');
      if (!isTogether) continue;
      final room =
          uri.queryParameters['roomId'] ?? uri.queryParameters['room_id'];
      final inviter = socialId(
        uri.queryParameters['inviterId'] ??
            uri.queryParameters['inviter_id'] ??
            uri.queryParameters['creatorId'] ??
            uri.queryParameters['uid'],
      );
      if (_validRoomToken(room) && inviter != null) {
        final song = socialId(
          uri.queryParameters['songId'] ?? uri.queryParameters['song_id'],
        );
        final cleanTitle = _text(title);
        final cleanSub = _text(subtitle);
        return SocialMessageInvite(
          roomId: room!,
          inviterId: inviter,
          songId: song,
          title: cleanTitle.isEmpty ? '一起听邀请' : cleanTitle,
          subtitle: cleanSub.isEmpty ? '邀请你同步听歌' : cleanSub,
          cover: cover,
        );
      }
    }
    return null;
  }
}

class SocialMessageMv {
  const SocialMessageMv({
    required this.id,
    required this.name,
    this.artist = '',
    this.cover,
  });

  final String id;
  final String name;
  final String artist;
  final String? cover;

  StudioTrack toTrack() => StudioTrack(
    id: 'cloud:mv:$id',
    title: name.isEmpty ? 'MV' : name,
    artist: artist.isEmpty ? '网易云音乐' : artist,
    album: '',
    duration: Duration.zero,
    mvId: id,
    art: cover,
  );

  static SocialMessageMv? parse(dynamic raw) {
    final item = _map(raw);
    final id = socialId(item['id'] ?? item['mvId']);
    if (id == null) return null;
    final artists = _list(item['artists'])
        .whereType<Map>()
        .map((a) => _text(a['name']))
        .where((part) => part.isNotEmpty)
        .join(' / ');
    final artist = _text(item['artistName']).isNotEmpty
        ? _text(item['artistName'])
        : _text(_map(item['artist'])['name']).isNotEmpty
        ? _text(_map(item['artist'])['name'])
        : artists;
    return SocialMessageMv(
      id: id,
      name: _text(item['name']).isEmpty ? '分享的 MV' : _text(item['name']),
      artist: artist,
      cover: cloudImage([
        item['imgurl16v9'],
        item['imgurl'],
        item['cover'],
        item['picUrl'],
      ]),
    );
  }
}

class SocialMessageCard {
  const SocialMessageCard({
    required this.title,
    this.subtitle = '',
    this.cover,
    this.url,
    this.tag = '',
  });

  final String title;
  final String subtitle;
  final String? cover;
  final String? url;
  final String tag;
}

({String kind, String id})? _extractNeteaseResource(Iterable<String?> sources) {
  for (final uri in _expandNeteaseUris(sources)) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (scheme == 'orpheus') {
      if (const {'song', 'playlist', 'album', 'mv'}.contains(host)) {
        final id = socialId(
          (segments.isNotEmpty ? segments.first : null) ??
              uri.queryParameters['id'],
        );
        if (id != null) return (kind: host, id: id);
      }
      for (var i = 0; i < segments.length; i++) {
        final seg = segments[i].toLowerCase();
        if (const {'song', 'playlist', 'album', 'mv'}.contains(seg)) {
          final id = socialId(
            (i + 1 < segments.length ? segments[i + 1] : null) ??
                uri.queryParameters['id'],
          );
          if (id != null) return (kind: seg, id: id);
        }
      }
    } else {
      for (var i = 0; i < segments.length; i++) {
        final seg = segments[i].toLowerCase();
        if (const {'song', 'playlist', 'album', 'mv'}.contains(seg)) {
          final id = socialId(
            uri.queryParameters['id'] ??
                (i + 1 < segments.length ? segments[i + 1] : null),
          );
          if (id != null) return (kind: seg, id: id);
        }
      }
    }
  }
  return null;
}

String _stripMatchedLink(String text) {
  return text
      .replaceAll(_neteaseLinkPattern, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String messagePreview(dynamic raw) {
  dynamic payload = raw;
  if (raw is String) {
    try {
      payload = jsonDecode(raw);
    } on FormatException {
      final trimmed = raw.trim();
      if (SocialMessageInvite.parseSources([trimmed]) != null) {
        return '[一起听邀请]';
      }
      return trimmed;
    }
  }
  if (payload is String) {
    final trimmed = payload.trim();
    if (SocialMessageInvite.parseSources([trimmed]) != null) {
      return '[一起听邀请]';
    }
    return trimmed;
  }
  final item = _map(payload), text = _text(item['msg'] ?? item['text']);
  final general = _map(item['generalMsg']);
  final promo = _map(item['promotionUrl']);
  if (SocialMessageInvite.parseSources([
        general['nativeUrl']?.toString(),
        general['webUrl']?.toString(),
        promo['url']?.toString(),
        text,
      ]) !=
      null) {
    return '[一起听邀请]';
  }
  if (text.isNotEmpty) return text;
  if (item['song'] is Map) return '分享单曲 · ${_text(item['song']['name'])}';
  if (item['playlist'] is Map) {
    return '分享歌单 · ${_text(item['playlist']['name'])}';
  }
  if (item['album'] is Map) return '分享专辑 · ${_text(item['album']['name'])}';
  if (item['mv'] is Map) return '分享MV · ${_text(item['mv']['name'])}';
  if (general.isNotEmpty) {
    final gTitle = _text(general['title']);
    final gTag = _text(general['tag']);
    if (gTitle.isNotEmpty) {
      return gTag.isNotEmpty ? '[$gTag] $gTitle' : gTitle;
    }
  }
  return item['picInfo'] != null || item['picUrl'] != null ? '[图片]' : '[消息]';
}

class SocialMessage {
  const SocialMessage(
    this.id,
    this.sender,
    this.text,
    this.time, {
    this.song,
    this.playlist,
    this.album,
    this.mv,
    this.invite,
    this.image,
    this.card,
  });
  final String id, sender, text;
  final int time;
  final StudioTrack? song;
  final SocialPlaylist? playlist;
  final HeardAlbum? album;
  final SocialMessageMv? mv;
  final SocialMessageInvite? invite;
  final String? image;
  final SocialMessageCard? card;

  bool get hasAttachment =>
      song != null ||
      playlist != null ||
      album != null ||
      mv != null ||
      invite != null ||
      image != null ||
      card != null;

  static SocialMessage? parse(dynamic raw) {
    final item = _map(raw),
        sender = socialId(
          _map(item['fromUser'])['userId'] ?? item['fromUserId'],
        );
    if (sender == null || item['msg'] == null) return null;
    final payload = _payload(item['msg']);
    final general = _map(payload['generalMsg']);
    final promo = _map(payload['promotionUrl']);
    final rawText = payload.isNotEmpty
        ? _text(payload['msg'] ?? payload['text'])
        : (item['msg'] is String ? _text(item['msg']) : '');
    final generalCover = cloudImage([
      general['cover'],
      promo['coverUrl'],
      promo['picUrl'],
    ]);
    final generalTitle = _text(general['title']).isNotEmpty
        ? _text(general['title'])
        : _text(promo['title']);
    final generalSubtitle = _text(general['subTitle']).isNotEmpty
        ? _text(general['subTitle'])
        : _text(general['subTag']);
    final urlSources = <String?>[
      general['nativeUrl']?.toString(),
      general['webUrl']?.toString(),
      promo['url']?.toString(),
      rawText,
    ];

    var song = StudioTrack.fromCloud(payload['song']);
    var playlist = SocialPlaylist.parse(payload['playlist']);
    var album = payload['album'] is Map
        ? HeardAlbum.parse(payload['album'])
        : null;
    var mv = SocialMessageMv.parse(payload['mv']);
    final image = cloudImage([
      _map(payload['picInfo'])['picUrl'],
      payload['picUrl'],
    ]);
    final invite = SocialMessageInvite.parseSources(
      urlSources,
      title: generalTitle,
      subtitle: generalSubtitle,
      cover: generalCover,
    );
    SocialMessageCard? card;

    if (song == null &&
        playlist == null &&
        album == null &&
        mv == null &&
        invite == null) {
      final linked = _extractNeteaseResource(urlSources);
      if (linked != null) {
        switch (linked.kind) {
          case 'song':
            song = StudioTrack(
              id: 'cloud:${linked.id}',
              title: generalTitle.isEmpty ? '分享单曲' : generalTitle,
              artist: generalSubtitle.isEmpty ? '点击播放' : generalSubtitle,
              album: '',
              duration: Duration.zero,
              art: generalCover,
            );
          case 'playlist':
            playlist = SocialPlaylist(
              linked.id,
              generalTitle.isEmpty ? '分享歌单' : generalTitle,
              generalCover,
              0,
              ownerName: generalSubtitle.replaceFirst(RegExp(r'^by\s+'), ''),
            );
          case 'album':
            album = HeardAlbum(
              linked.id,
              generalTitle.isEmpty ? '分享专辑' : generalTitle,
              generalSubtitle,
              generalCover,
            );
          case 'mv':
            mv = SocialMessageMv(
              id: linked.id,
              name: generalTitle.isEmpty ? '分享 MV' : generalTitle,
              artist: generalSubtitle,
              cover: generalCover,
            );
        }
      } else if (generalTitle.isNotEmpty) {
        final rawUrl = _text(general['webUrl']).isNotEmpty
            ? _text(general['webUrl'])
            : _text(promo['url']);
        card = SocialMessageCard(
          title: generalTitle,
          subtitle: generalSubtitle,
          cover: generalCover,
          url: rawUrl.isEmpty ? null : rawUrl,
          tag: _text(general['tag']),
        );
      }
    }

    final hasRich =
        song != null ||
        playlist != null ||
        album != null ||
        mv != null ||
        invite != null ||
        image != null ||
        card != null;

    var text = hasRich ? rawText : messagePreview(item['msg']);
    if (invite != null) {
      final stripped = _stripMatchedLink(text);
      text =
          stripped.isEmpty ||
              stripped == '邀请你一起听歌' ||
              stripped == '邀请你一起听'
          ? ''
          : stripped;
    } else if (playlist != null) {
      final stripped = _stripMatchedLink(text);
      if (stripped.isEmpty ||
          stripped == '分享歌单' ||
          stripped == '分享歌单「${playlist.name}」') {
        text = '';
      } else {
        text = stripped;
      }
    } else if (song != null) {
      final stripped = _stripMatchedLink(text);
      if (stripped == '分享单曲' || stripped == '分享单曲「${song.title}」') {
        text = '';
      } else {
        text = stripped;
      }
    } else if (album != null || mv != null) {
      text = _stripMatchedLink(text);
    } else if (image != null && text == '[图片]') {
      text = '';
    }

    final time = _integer(item['time']);
    final suffix = song != null
        ? ':${song.id}'
        : playlist != null
        ? ':pl:${playlist.id}'
        : album != null
        ? ':al:${album.id}'
        : mv != null
        ? ':mv:${mv.id}'
        : invite != null
        ? ':inv:${invite.roomId}'
        : image != null
        ? ':img:$image'
        : card != null
        ? ':card:${card.title}'
        : '';
    return SocialMessage(
      socialId(item['id'] ?? item['msgId'] ?? item['msg_id']) ??
          '$sender:$time:$text$suffix',
      sender,
      text,
      time,
      song: song,
      playlist: playlist,
      album: album,
      mv: mv,
      invite: invite,
      image: image,
      card: card,
    );
  }
}

class SocialThread {
  const SocialThread(
    this.peer,
    this.preview,
    this.unread, [
    this.stamp = '',
    this.lastTime = 0,
    this.lastSender,
    this.lastInvite,
  ]);
  final SocialUser peer;
  final String preview;
  final int unread;
  final String stamp;
  final int lastTime;
  final String? lastSender;
  final SocialMessageInvite? lastInvite;
}

class SocialPage<T> {
  const SocialPage(this.items, {this.next, this.cursor = ''});
  final List<T> items;
  final int? next;
  final String cursor;
}

class SocialApi {
  const SocialApi(this.call);
  final FeatureCall call;
  static const pageSize = 20;
  Future<Map> _body(NeteaseEndpoint endpoint, Json args) async {
    final result = FeatureReply(await call(endpoint, args));
    result.requireSuccess();
    if (result.body is! Map) throw const FeatureFailure('网易云返回的数据无法读取');
    return result.body as Map;
  }

  Future<SocialUser?> me() async {
    final result = FeatureReply(await call(NeteaseEndpoint.loginStatus, {}));
    if (result.code == 301 ||
        result.code == 401 ||
        result.envelope['status'] == 301 ||
        result.envelope['status'] == 401) {
      return null;
    }
    result.requireSuccess();
    return SocialUser.parse(
      _map(result.data)['profile'] ?? _map(result.body)['profile'],
    );
  }

  Future<SocialUser> profile(String uid) async {
    final body = await _body(NeteaseEndpoint.userDetail, {'uid': uid});
    final user = SocialUser.parse(body['profile'], detail: body);
    if (user == null || user.id != uid) throw const FeatureFailure('没有找到这位用户');
    return user;
  }

  Future<void> follow(String uid, bool value) async {
    if (socialId(uid) == null) throw const FeatureFailure('无效的用户');
    await _body(NeteaseEndpoint.follow, {'id': uid, 't': value ? 1 : 0});
  }

  Future<List<String>> searchSuggestions(String term) async {
    final clean = term.trim();
    if (clean.isEmpty) return const [];
    try {
      final body = await _body(NeteaseEndpoint.searchSuggest, {
        'keywords': clean,
        'type': 'mobile',
      });
      final result = _map(body['result']);
      final out = <String>[];
      final seen = <String>{};
      for (final item in _list(result['allMatch'])) {
        final keyword = _text(_map(item)['keyword']);
        if (keyword.isNotEmpty && seen.add(keyword)) out.add(keyword);
      }
      if (out.isNotEmpty) return out;
      for (final key in const ['songs', 'artists', 'albums']) {
        for (final item in _list(result[key])) {
          final name = _text(_map(item)['name']);
          if (name.isNotEmpty && seen.add(name)) out.add(name);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<SocialPage<SocialUser>> findUsers(String term, int offset) async {
    if (term.trim().isEmpty) return const SocialPage([]);
    final data = _map(
      (await _body(NeteaseEndpoint.cloudsearch, {
        'keywords': term.trim(),
        'type': 1002,
        'limit': pageSize,
        'offset': offset,
      }))['result'],
    );
    final raw = _list(data['userprofiles']);
    final next = offset + raw.length;
    return SocialPage(
      raw.map(SocialUser.parse).whereType<SocialUser>().toList(),
      next:
          raw.isNotEmpty &&
              (data['userprofileCount'] != null
                  ? next < _integer(data['userprofileCount'])
                  : raw.length == pageSize)
          ? next
          : null,
    );
  }

  Future<SocialPage<ArtistCredit>> findArtists(String term, int offset) async {
    if (term.trim().isEmpty) return const SocialPage([]);
    final result = _map(
      (await _body(NeteaseEndpoint.cloudsearch, {
        'keywords': term.trim(),
        'type': 100,
        'limit': pageSize,
        'offset': offset,
      }))['result'],
    );
    final rows = _list(result['artists']);
    final end = offset + rows.length;
    return SocialPage(
      rows
          .map(ArtistCredit.parse)
          .whereType<ArtistCredit>()
          .where((artist) => artist.artistId != null)
          .toList(),
      next:
          rows.isNotEmpty &&
              (result['artistCount'] != null
                  ? end < _integer(result['artistCount'])
                  : rows.length == pageSize)
          ? end
          : null,
    );
  }

  Future<SocialPage<SocialPlaylist>> playlists(String uid, int offset) async {
    final data = await _body(NeteaseEndpoint.userPlaylist, {
      'uid': uid,
      'offset': offset,
      'limit': pageSize,
    });
    final raw = _list(data['playlist']);
    return SocialPage(
      raw.map(SocialPlaylist.parse).whereType<SocialPlaylist>().toList(),
      next:
          raw.isNotEmpty &&
              (data['more'] == true ||
                  data['more'] == null && raw.length == pageSize)
          ? offset + raw.length
          : null,
    );
  }

  Future<SocialPage<SocialUser>> connections(
    String uid,
    int offset, {
    required bool followers,
  }) async {
    final body = await _body(
      followers ? NeteaseEndpoint.userFolloweds : NeteaseEndpoint.userFollows,
      {'uid': uid, 'offset': offset, 'limit': pageSize},
    );
    final raw = _list(body[followers ? 'followeds' : 'follow']);
    return SocialPage(
      raw.map(SocialUser.parse).whereType<SocialUser>().toList(),
      next:
          raw.isNotEmpty &&
              (body['more'] == true ||
                  body['more'] == null && raw.length == pageSize)
          ? offset + raw.length
          : null,
    );
  }

  Future<SocialPage<SocialComment>> eventComments(
    String thread,
    int offset,
    String before,
  ) async {
    final body = await _body(NeteaseEndpoint.commentEvent, {
      'threadId': thread,
      'offset': offset,
      'limit': pageSize,
      'before': before.isEmpty ? 0 : before,
    });
    final rows = _list(body['comments']);
    final items = rows
        .map(SocialComment.parse)
        .whereType<SocialComment>()
        .toList();
    return SocialPage(
      items,
      next: body['more'] == true && rows.isNotEmpty
          ? offset + rows.length
          : null,
      cursor: '${_map(rows.lastOrNull)['time'] ?? 0}',
    );
  }

  Future<void> likeComment(
    String resource,
    String comment,
    bool liked, {
    String? thread,
  }) async {
    await _body(NeteaseEndpoint.commentLike, {
      'type': thread == null ? 0 : 6,
      'id': resource,
      'threadId': ?thread,
      'cid': comment,
      't': liked ? 1 : 0,
    });
  }

  Future<void> likePost(SocialPost post, bool liked) async {
    await _body(NeteaseEndpoint.resourceLike, {
      'type': 6,
      'id': post.id,
      'threadId': post.threadId,
      't': liked ? 1 : 0,
    });
  }

  Future<SocialPage<SocialComment>> floor(
    String song,
    String parent,
    String cursor,
  ) async {
    final data = _map(
      (await _body(NeteaseEndpoint.commentFloor, {
        'type': 0,
        'id': song,
        'parentCommentId': parent,
        'time': cursor.isEmpty ? -1 : cursor,
        'limit': pageSize,
      }))['data'],
    );
    final raw = _list(data['comments']);
    final stamp = _integer(data['time'] ?? _map(raw.lastOrNull)['time']);
    final more =
        data['hasMore'] == true &&
        raw.isNotEmpty &&
        stamp > 0 &&
        '$stamp' != cursor;
    return SocialPage(
      raw
          .map(SocialComment.parse)
          .whereType<SocialComment>()
          .where((entry) => entry.id != parent)
          .toList(),
      next: more ? stamp : null,
      cursor: '$stamp',
    );
  }

  Future<void> writeComment(String song, String text, {String? parent}) async {
    if (text.trim().isEmpty) throw const FeatureFailure('请先填写评论');
    await _body(
      parent == null
          ? NeteaseEndpoint.commentAdd
          : NeteaseEndpoint.commentReply,
      {'type': 0, 'id': song, 'cid': ?parent, 'content': text.trim()},
    );
  }

  Future<List<StudioTrack>> recommendedSongs({
    required bool daily,
    bool afresh = false,
  }) async {
    final body = await _body(
      daily
          ? NeteaseEndpoint.recommendSongs
          : NeteaseEndpoint.personalizedNewsong,
      daily ? (afresh ? {'afresh': true} : {}) : {'limit': 12},
    );
    final rows = daily
        ? _list(_map(body['data'])['dailySongs'])
        : _list(body['result']);
    return [
      for (final row in rows)
        if (StudioTrack.fromCloud(daily ? row : _map(row)['song'])
            case final StudioTrack song)
          song,
    ];
  }

  Future<SocialPage<SocialPlaylist>> recommendations({
    bool daily = false,
  }) async {
    final body = await _body(
      daily ? NeteaseEndpoint.recommendResource : NeteaseEndpoint.personalized,
      daily ? {} : {'limit': 30},
    );
    final raw = _list(body['recommend'] ?? body['result'] ?? body['playlists']);
    return SocialPage(
      raw.map(SocialPlaylist.parse).whereType<SocialPlaylist>().toList(),
    );
  }

  Future<SocialPage<SocialPlaylist>> charts() async {
    final body = await _body(NeteaseEndpoint.toplistDetail, {});
    final raw = _list(body['list'] ?? body['data']);
    return SocialPage(
      raw.map(SocialPlaylist.parse).whereType<SocialPlaylist>().toList(),
    );
  }

  Future<List<StudioTrack>> likedTracks(String uid) async =>
      tracksForLikes(await likedIds(uid));
  Future<List<StudioTrack>> tracksForLikes(List<String> ids) async {
    final songs = <StudioTrack>[];
    for (var offset = 0; offset < ids.length; offset += 100) {
      final batch = ids.skip(offset).take(100).toList();
      final detail = await _body(NeteaseEndpoint.songDetail, {
        'ids': batch.join(','),
      });
      songs.addAll(
        _list(detail['songs'])
            .map(StudioTrack.fromCloud)
            .whereType<StudioTrack>(),
      );
    }
    final order = {for (final (index, id) in ids.indexed) 'cloud:$id': index};
    songs.sort(
      (a, b) =>
          (order[a.id] ?? ids.length).compareTo(order[b.id] ?? ids.length),
    );
    return songs;
  }

  Future<List<String>> likedIds(String uid) async {
    final body = await _body(NeteaseEndpoint.likelist, {'uid': uid});
    final ids = body['ids'];
    if (ids is! List) throw const FeatureFailure('网易云未返回喜欢列表');
    return ids.map(socialId).whereType<String>().toSet().toList();
  }

  Future<void> setLiked(String uid, String song, bool liked) async {
    if (socialId(uid) == null || socialId(song) == null) {
      throw const FeatureFailure('歌曲或账号信息无效');
    }
    await _body(NeteaseEndpoint.songLike, {
      'uid': uid,
      'id': song,
      'like': liked ? 'true' : 'false',
    });
  }

  Future<int?> songRedCount(String song) async {
    if (socialId(song) == null) return null;
    final body = await _body(NeteaseEndpoint.songRedCount, {'id': song});
    final data = _map(body['data']);
    final raw = data['count'] ?? body['count'];
    if (raw is int) return raw < 0 ? 0 : raw;
    if (raw is num) return raw < 0 ? 0 : raw.toInt();
    if (raw is String) {
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) return parsed < 0 ? 0 : parsed;
    }
    return null;
  }

  Future<SocialPage<StudioTrack>> songs(String id, int offset) async {
    final raw = _list(
      (await _body(NeteaseEndpoint.playlistTrackAll, {
        'id': id,
        'offset': offset,
        'limit': pageSize,
      }))['songs'],
    );
    return SocialPage(
      raw.map(StudioTrack.fromCloud).whereType<StudioTrack>().toList(),
      next: raw.length == pageSize ? offset + raw.length : null,
    );
  }

  Future<void> removeSongs(
    SocialPlaylist playlist,
    String uid,
    Iterable<StudioTrack> songs,
  ) async {
    if (playlist.isLocal) throw const FeatureFailure('请在本地歌单中操作');
    if (!playlist.writableBy(uid)) {
      throw const FeatureFailure('不能修改此歌单');
    }
    final ids = songs.map((song) => song.remoteId).toList();
    if (ids.isEmpty) return;
    await _body(NeteaseEndpoint.playlistTracks, {
      'pid': playlist.id,
      'op': 'del',
      'tracks': ids.join(','),
    });
  }

  Future<void> writeEventReply(
    SocialPost post,
    String text, {
    String? parent,
  }) async {
    if (text.trim().isEmpty) throw const FeatureFailure('请先填写回复');
    await _body(NeteaseEndpoint.comment, {
      't': parent == null ? 1 : 2,
      'type': '6',
      'id': post.id,
      'threadId': post.threadId,
      'commentId': ?parent,
      'content': text.trim(),
    });
  }

  Future<void> publishNote(String text, {StudioTrack? song}) async {
    if (text.trim().isEmpty && song == null) {
      throw const FeatureFailure('请先填写内容');
    }
    if (song != null &&
        (!song.id.startsWith('cloud:') || socialId(song.remoteId) == null)) {
      throw const FeatureFailure('请选择网易云单曲');
    }
    await _body(NeteaseEndpoint.shareResource, {
      'type': song == null ? 'noresource' : 'song',
      if (song != null) 'id': song.remoteId,
      'msg': text.trim(),
    });
  }

  Future<SocialPage<SocialComment>> comments(
    String song, {
    required bool newest,
    int page = 1,
    String cursor = '',
  }) async {
    final data = _map(
      (await _body(NeteaseEndpoint.commentNew, {
        'id': song,
        'type': 0,
        'sortType': newest ? 3 : 2,
        'pageNo': page,
        'pageSize': pageSize,
        'cursor': cursor.isEmpty ? '0' : cursor,
      }))['data'],
    );
    final raw = _list(data['comments']), next = '${data['cursor'] ?? ''}';
    return SocialPage(
      raw.map(SocialComment.parse).whereType<SocialComment>().toList(),
      next:
          raw.isNotEmpty &&
              data['hasMore'] == true &&
              (!newest || next.isNotEmpty && next != cursor)
          ? page + 1
          : null,
      cursor: next,
    );
  }

  Future<SocialPage<SocialThread>> inbox(String viewer, int offset) async {
    final body = await _body(NeteaseEndpoint.msgPrivate, {
      'offset': offset,
      'limit': pageSize,
    });
    final raw = _list(body['msgs']);
    final items = <SocialThread>[];
    for (final entry in raw.whereType<Map>()) {
      final from = SocialUser.parse(entry['fromUser']),
          to = SocialUser.parse(entry['toUser']);
      final peer = from?.id == viewer ? to : from;
      if (peer != null && peer.id != viewer) {
        final lastPayload = _payload(entry['lastMsg']);
        final lastGeneral = _map(lastPayload['generalMsg']);
        final lastPromo = _map(lastPayload['promotionUrl']);
        final lastRawText = lastPayload.isNotEmpty
            ? _text(lastPayload['msg'] ?? lastPayload['text'])
            : (entry['lastMsg'] is String ? _text(entry['lastMsg']) : '');
        final lastInvite = SocialMessageInvite.parseSources(
          [
            lastGeneral['nativeUrl']?.toString(),
            lastGeneral['webUrl']?.toString(),
            lastPromo['url']?.toString(),
            lastRawText,
          ],
          title: _text(lastGeneral['title']),
          subtitle: _text(lastGeneral['subTitle']),
          cover: cloudImage([lastGeneral['cover']]),
        );
        items.add(
          SocialThread(
            peer,
            messagePreview(entry['lastMsg']),
            _integer(entry['newMsgCount']),
            '${entry['lastMsgTime'] ?? entry['time'] ?? ''}:${entry['lastMsgId'] ?? ''}:${entry['lastMsg']}',
            _integer(entry['lastMsgTime'] ?? entry['time']),
            from?.id,
            lastInvite,
          ),
        );
      }
    }
    return SocialPage(
      items,
      next:
          raw.isNotEmpty &&
              (body['more'] == true ||
                  body['more'] == null && raw.length == pageSize)
          ? offset + raw.length
          : null,
    );
  }

  Future<SocialPage<SocialMessage>> history(String peer, int before) async {
    final data = await _body(NeteaseEndpoint.msgPrivateHistory, {
      'uid': peer,
      'before': before,
      'limit': pageSize,
    });
    final raw = _list(data['msgs']);
    final items =
        raw.map(SocialMessage.parse).whereType<SocialMessage>().toList()
          ..sort((left, right) => right.time.compareTo(left.time));
    final times = raw
        .whereType<Map>()
        .map((item) => _integer(item['time']))
        .where((time) => time > 0 && (before == 0 || time < before));
    return SocialPage(
      items,
      next:
          (data['more'] == true ||
                  data['more'] == null && raw.length == pageSize) &&
              times.isNotEmpty
          ? times.reduce((left, right) => left < right ? left : right)
          : null,
    );
  }

  Future<void> send(String peer, String text) async {
    if (socialId(peer) == null || text.trim().isEmpty) {
      throw const FeatureFailure('请填写收件人和消息');
    }
    await _body(NeteaseEndpoint.sendText, {
      'user_ids': peer,
      'msg': text.trim(),
    });
  }

  Future<void> sendSong(
    String peer,
    StudioTrack song, {
    String text = '',
  }) async {
    if (socialId(peer) == null || socialId(song.remoteId) == null) {
      throw const FeatureFailure('歌曲或收件人无效');
    }
    await _body(NeteaseEndpoint.sendSong, {
      'user_ids': peer,
      'id': song.remoteId,
      'msg': text.trim(),
    });
  }

  Future<void> sendPlaylist(
    String peer,
    SocialPlaylist playlist, {
    String text = '',
  }) async {
    if (socialId(peer) == null || socialId(playlist.id) == null) {
      throw const FeatureFailure('歌单或收件人无效');
    }
    final note = text.trim();
    await _body(NeteaseEndpoint.sendPlaylist, {
      'user_ids': peer,
      'playlist': playlist.id,
      'msg': note.isEmpty ? '分享歌单「${playlist.name}」' : note,
    });
  }

  Future<void> sharePlaylist(
    SocialPlaylist playlist, {
    String text = '',
  }) async {
    if (socialId(playlist.id) == null) {
      throw const FeatureFailure('歌单无效');
    }
    final note = text.trim();
    await _body(NeteaseEndpoint.shareResource, {
      'type': 'playlist',
      'id': playlist.id,
      'msg': note.isEmpty ? '分享歌单「${playlist.name}」' : note,
    });
  }
}
