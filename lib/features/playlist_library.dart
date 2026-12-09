part of 'social.dart';

typedef AccountPlaylists = ({SocialUser? viewer, List<SocialPlaylist> lists});
typedef PlaylistContents = ({SocialPlaylist list, List<StudioTrack> tracks});

enum PlaylistOrder {
  original('默认排序'),
  name('按名称'),
  count('按曲目数');

  const PlaylistOrder(this.label);
  final String label;

  List<SocialPlaylist> apply(List<SocialPlaylist> source, String query) {
    final match = query.trim().toLowerCase();
    final result = source
        .where((list) => list.name.toLowerCase().contains(match))
        .toList();
    if (this != original) {
      final index = {
        for (final (position, list) in result.indexed) list.id: position,
      };
      result.sort((left, right) {
        final diff = this == name
            ? left.name.toLowerCase().compareTo(right.name.toLowerCase())
            : right.count.compareTo(left.count);
        return diff != 0 ? diff : index[left.id]!.compareTo(index[right.id]!);
      });
    }
    return result;
  }
}

extension PlaylistLibrary on SocialApi {
  Future<AccountPlaylists> accountPlaylists({
    Future<SocialUser?>? account,
  }) async {
    final viewer = await (account ?? me());
    return (
      viewer: viewer,
      lists: viewer == null
          ? <SocialPlaylist>[]
          : await allPlaylists(viewer.id),
    );
  }

  Future<List<SocialPlaylist>> allPlaylists(String uid) async {
    final lists = <SocialPlaylist>[], seen = <String>{};
    var offset = 0;
    while (true) {
      final page = await playlists(uid, offset);
      final fresh = page.items.where((item) => seen.add(item.id)).toList();
      lists.addAll(fresh);
      if (fresh.isEmpty || page.next == null || page.next! <= offset) break;
      offset = page.next!;
    }
    return lists;
  }

  Future<void> createList(String name) async {
    if (name.trim().isEmpty) throw const FeatureFailure('请输入歌单名称');
    await _body(NeteaseEndpoint.playlistCreate, {
      'name': name.trim(),
      'privacy': '10',
    });
  }

  Future<void> publishList(SocialPlaylist list, String uid) async {
    if (!list.writableBy(uid) || socialId(list.id) == null) {
      throw const FeatureFailure('只有歌单创建者可以公开此私密歌单');
    }
    await _body(NeteaseEndpoint.playlistPrivacy, {'id': list.id});
  }

  Future<void> deleteList(SocialPlaylist list, String uid) async {
    if (list.isLocal) throw const FeatureFailure('请在本地歌单中操作');
    if (!list.deletableBy(uid)) throw const FeatureFailure('不能删除此歌单');
    await _body(NeteaseEndpoint.playlistDelete, {'id': list.id});
  }

  Future<void> deleteLists(List<SocialPlaylist> lists, String uid) async {
    if (lists.isEmpty ||
        lists.any(
          (list) => !list.deletableBy(uid) || socialId(list.id) == null,
        )) {
      throw const FeatureFailure('只能删除自己创建的普通歌单');
    }
    await _body(NeteaseEndpoint.playlistDelete, {
      'id': lists.map((list) => list.id).toSet().join(','),
    });
  }

  Future<void> subscribeList(SocialPlaylist list, bool subscribe) async {
    if (list.isLocal || socialId(list.id) == null) {
      throw const FeatureFailure('仅支持收藏或取消收藏云端歌单');
    }
    await _body(NeteaseEndpoint.playlistSubscribe, {
      'id': list.id,
      't': subscribe ? 1 : 2,
    });
  }

  Future<PlaylistContents> openPlaylist(SocialPlaylist source) async {
    if (source.isLocal) {
      final raw = _map(
        (await _body(NeteaseEndpoint.playlistDetail, {
          'id': source.id,
        }))['playlist'],
      );
      final tracks = [
        for (final song in _list(raw['tracks']).map(StudioTrack.fromCloud))
          ?song,
      ];
      return (
        list: SocialPlaylist.local(
          _text(raw['id']).isEmpty ? source.id : _text(raw['id']),
          _text(raw['name']).isEmpty ? source.name : _text(raw['name']),
          tracks.length,
        ),
        tracks: tracks,
      );
    }
    final body = await _body(NeteaseEndpoint.playlistDetail, {'id': source.id});
    final raw = _map(body['playlist']);
    final detail = SocialPlaylist.parse(raw);
    if (detail != null && detail.id != source.id) {
      throw const FeatureFailure('歌单信息不匹配');
    }
    final list = detail != null && raw['subscribed'] == null && source.subscribed
        ? detail.copyWith(subscribed: true)
        : (detail ?? source);
    final songsById = <String, StudioTrack>{};
    void collect(dynamic rows) {
      for (final song in _list(
        rows,
      ).map(StudioTrack.fromCloud).whereType<StudioTrack>()) {
        songsById[song.remoteId] = song;
      }
    }

    collect(raw['tracks']);
    final ordered = _list(raw['trackIds'])
        .map((item) => socialId(item is Map ? item['id'] : item))
        .whereType<String>()
        .toSet();
    final count = list.count > 0 ? list.count : source.count;
    if (ordered.isNotEmpty) {
      final missing = ordered
          .where((id) => !songsById.containsKey(id))
          .toList();
      for (var start = 0; start < missing.length; start += 300) {
        collect(
          (await _body(NeteaseEndpoint.songDetail, {
            'ids': missing.skip(start).take(300).join(','),
          }))['songs'],
        );
      }
      if (count <= 0 || ordered.length >= count) {
        return (list: list, tracks: [for (final id in ordered) ?songsById[id]]);
      }
    }
    if (raw['tracks'] is List && count > 0 && songsById.length >= count) {
      return (
        list: list,
        tracks: [
          for (final id in {...ordered, ...songsById.keys}) ?songsById[id],
        ],
      );
    }
    var offset = 0;
    final pagedOrder = <String>{};
    while (true) {
      final result = await _body(NeteaseEndpoint.playlistTrackAll, {
        'id': source.id,
        'offset': offset,
        'limit': 300,
      });
      final rows = _list(result['songs']);
      final before = pagedOrder.length;
      pagedOrder.addAll(
        rows
            .whereType<Map>()
            .map((row) => socialId(row['id']))
            .whereType<String>(),
      );
      collect(rows);
      final cursor = result['nextOffset'];
      final next = cursor is int ? cursor : offset + rows.length;
      if (next <= offset ||
          result['more'] == false ||
          (pagedOrder.length == before && cursor == null) ||
          (count > 0
              ? pagedOrder.length >= count
              : rows.length < 300 && result['more'] != true)) {
        break;
      }
      offset = next;
    }
    return (
      list: list,
      tracks: [
        for (final id in {...ordered, ...pagedOrder, ...songsById.keys})
          ?songsById[id],
      ],
    );
  }

  Future<void> addSong(
    SocialPlaylist list,
    String uid,
    StudioTrack song,
  ) async {
    if (list.isLocal) throw const FeatureFailure('请在本地歌单中操作');
    if (!list.writableBy(uid)) throw const FeatureFailure('不能修改此歌单');
    await _body(NeteaseEndpoint.playlistTracks, {
      'pid': list.id,
      'op': 'add',
      'tracks': song.remoteId,
    });
  }
}
