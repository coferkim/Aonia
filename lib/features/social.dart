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

String messagePreview(dynamic raw) {
  dynamic payload = raw;
  if (raw is String) {
    try {
      payload = jsonDecode(raw);
    } on FormatException {
      return raw.trim();
    }
  }
  if (payload is String) return payload.trim();
  final item = _map(payload), text = _text(item['msg'] ?? item['text']);
  if (text.isNotEmpty) return text;
  if (item['song'] is Map) return '分享单曲 · ${_text(item['song']['name'])}';
  if (item['playlist'] is Map) {
    return '分享歌单 · ${_text(item['playlist']['name'])}';
  }
  return item['picInfo'] != null || item['picUrl'] != null ? '[图片]' : '[消息]';
}

class SocialMessage {
  const SocialMessage(this.id, this.sender, this.text, this.time, {this.song});
  final String id, sender, text;
  final int time;
  final StudioTrack? song;
  static SocialMessage? parse(dynamic raw) {
    final item = _map(raw),
        sender = socialId(
          _map(item['fromUser'])['userId'] ?? item['fromUserId'],
        );
    if (sender == null || item['msg'] == null) return null;
    final payload = _payload(item['msg']),
        song = StudioTrack.fromCloud(payload['song']);
    final time = _integer(item['time']),
        text = song == null
            ? messagePreview(item['msg'])
            : _text(payload['msg'] ?? payload['text']);
    return SocialMessage(
      socialId(item['id'] ?? item['msgId'] ?? item['msg_id']) ??
          '$sender:$time:$text${song == null ? '' : ':${song.id}'}',
      sender,
      text,
      time,
      song: song,
    );
  }
}

class SocialThread {
  const SocialThread(this.peer, this.preview, this.unread, [this.stamp = '']);
  final SocialUser peer;
  final String preview;
  final int unread;
  final String stamp;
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
        items.add(
          SocialThread(
            peer,
            messagePreview(entry['lastMsg']),
            _integer(entry['newMsgCount']),
            '${entry['lastMsgTime'] ?? entry['time'] ?? ''}:${entry['lastMsgId'] ?? ''}:${entry['lastMsg']}',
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
