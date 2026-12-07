import '../../library/local_music_library.dart';
import '../netease_endpoint.dart';
import 'module_context.dart';
import 'wire.dart';

const _mediaEndpoints = {
  NeteaseEndpoint.songDetail,
  NeteaseEndpoint.playlistDetail,
  NeteaseEndpoint.playlistTrackAll,
  NeteaseEndpoint.like,
  NeteaseEndpoint.likeV1,
  NeteaseEndpoint.songLike,
  NeteaseEndpoint.lyric,
  NeteaseEndpoint.lyricNew,
  NeteaseEndpoint.songUrl,
  NeteaseEndpoint.songUrlV1,
  NeteaseEndpoint.songUrlV1302,
  NeteaseEndpoint.songUrlMatch,
  NeteaseEndpoint.checkMusic,
};

bool targetsLocalMedia(NeteaseEndpoint endpoint, Json query) {
  if (!_mediaEndpoints.contains(endpoint)) return false;
  final value = query[endpoint == NeteaseEndpoint.songDetail ? 'ids' : 'id'];
  return (value is List ? value : '$value'.split(',')).any(
    (id) => '$id'.trim().startsWith('local:'),
  );
}

Future<Json?> readLibrary(
  LocalMusicLibrary library,
  NeteaseEndpoint endpoint,
  Json query,
) async {
  final id = '${query['id'] ?? ''}';
  int integer(String key, int fallback) =>
      int.tryParse('${query[key]}') ?? fallback;
  List<LocalTrack> page(List<LocalTrack> tracks) => tracks
      .skip(integer('offset', 0).clamp(0, tracks.length))
      .take(integer('limit', 30).clamp(0, tracks.length))
      .toList();
  List<String> ids(dynamic values) =>
      (values is List ? values : '$values'.split(','))
          .map((value) => '$value'.trim())
          .toList();

  switch (endpoint) {
    case NeteaseEndpoint.search:
    case NeteaseEndpoint.cloudsearch:
      if ('${query['type'] ?? 1}' != '1') return null;
      final hits = await library.tracks(search: '${query['keywords'] ?? ''}');
      return answer({
        'code': 200,
        'result': {
          'songCount': hits.length,
          'songs': page(hits).map((track) => track.song).toList(),
        },
      });
    case NeteaseEndpoint.songDetail:
      final byId = {
        for (final track in await library.tracks()) track.id: track,
      };
      final requested = ids(query['ids']);
      if (!requested.every((id) => id.startsWith('local:'))) return null;
      return answer({
        'code': 200,
        'songs': [
          for (final key in requested)
            if (byId.containsKey(key)) byId[key]!.song,
        ],
      });
    case NeteaseEndpoint.playlistDetail:
    case NeteaseEndpoint.playlistTrackAll:
      List<LocalTrack> tracks;
      String playlistName;
      if (id == LocalMusicLibrary.all || id == LocalMusicLibrary.favorites) {
        final liked = id == LocalMusicLibrary.favorites;
        tracks = await library.tracks(favoritesOnly: liked);
        playlistName = liked ? '我喜欢' : '本地音乐';
      } else if (id.startsWith('local:playlist:')) {
        final pid = id.substring('local:playlist:'.length);
        final list = (await library.playlists())
            .where((item) => item.pid == pid)
            .firstOrNull;
        if (list == null) return failure(404, '本地歌单不存在');
        tracks = await library.playlistTracks(pid);
        playlistName = list.name;
      } else {
        return null;
      }
      if (endpoint == NeteaseEndpoint.playlistTrackAll) {
        return answer({
          'code': 200,
          'songs': page(tracks).map((track) => track.song).toList(),
        });
      }
      return answer({
        'code': 200,
        'playlist': {
          'id': id,
          'name': playlistName,
          'trackCount': tracks.length,
          'trackIds': tracks.map((track) => {'id': track.id}).toList(),
          'tracks': tracks.map((track) => track.song).toList(),
        },
      });
    case NeteaseEndpoint.like:
    case NeteaseEndpoint.likeV1:
    case NeteaseEndpoint.songLike:
      if (!id.startsWith('local:')) return null;
      return await library.setFavorite(
            id,
            optionBool(query['like'] ?? true) == true,
          )
          ? answer({'code': 200, 'playlistId': LocalMusicLibrary.favorites})
          : failure(404, '本地歌曲不存在');
    case NeteaseEndpoint.likelist:
      return answer({
        'code': 200,
        'ids': (await library.tracks(favoritesOnly: true))
            .map((track) => track.id)
            .toList(),
      });
    case NeteaseEndpoint.lyric:
    case NeteaseEndpoint.lyricNew:
      if (!id.startsWith('local:')) return null;
      final track = (await library.tracks())
          .where((track) => track.id == id)
          .firstOrNull;
      return track == null
          ? failure(404, '本地歌曲不存在')
          : answer({
              'code': 200,
              'lrc': {'lyric': track.lyrics},
            });
    case NeteaseEndpoint.songUrl:
    case NeteaseEndpoint.songUrlV1:
    case NeteaseEndpoint.checkMusic:
    case NeteaseEndpoint.songUrlMatch:
    case NeteaseEndpoint.songUrlV1302:
      final requested = ids(id);
      if (!requested.every((key) => key.startsWith('local:'))) return null;
      final tracks = {
        for (final track in await library.tracks()) track.id: track,
      };
      final data = <Json>[];
      for (final key in requested) {
        final track = tracks[key];
        final uri = track == null ? null : await library.audioUri(track);
        data.add({
          'id': key,
          'url': uri?.toString(),
          'type': track?.extension,
          'code': uri == null ? 404 : 200,
        });
      }
      if (endpoint == NeteaseEndpoint.checkMusic) {
        return answer({'code': 200, 'success': data.first['code'] == 200});
      }
      if (endpoint == NeteaseEndpoint.songUrlV1302) {
        return data.first['code'] == 404
            ? failure(404, '本地音频不存在')
            : {...answer('', status: 302), 'redirectUrl': data.first['url']};
      }
      if (endpoint == NeteaseEndpoint.songUrlMatch) {
        return data.first['code'] == 404
            ? failure(404, '本地音频不存在')
            : answer({'code': 200, 'data': data.first['url'], 'proxyUrl': ''});
      }
      return answer({'code': 200, 'data': data});
    default:
      return null;
  }
}
