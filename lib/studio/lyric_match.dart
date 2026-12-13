import '../api/netease.dart';
import 'track.dart';

// Keep punctuation, version suffixes and the complete artist credit intact.
String _name(Object? value) => value is String
    ? value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')
    : '';

Object? _uniqueId(Object? rows, String name) {
  if (rows is! List) return null;
  Object? found;
  for (final row in rows) {
    if (row is! Map || _name(row['name']) != name) continue;
    final id = row['id'];
    if (ArtistCredit.identifier(id) == null ||
        (found != null && '$id' != '$found')) {
      return null;
    }
    found = id;
  }
  return found;
}

bool _consistent(Object? row, String name, Object id) =>
    row == null ||
    (row is Map &&
        (row['id'] == null || '${row['id']}' == '$id') &&
        (row['name'] == null || _name(row['name']) == name));

/// A conservative fallback for uploads without usable timed lyrics. The caller
/// uses only the returned catalog identity for lyrics, preserving the upload.
Future<StudioTrack?> matchLyricAlbum(
  StudioTrack track,
  Future<Json> Function(NeteaseEndpoint, Json) request,
) async {
  final artist = track.credits.firstOrNull?.name.trim() ?? track.artist.trim();
  final title = _name(track.title), album = _name(track.album);
  if (artist.isEmpty ||
      _name(track.artist).isEmpty ||
      title.isEmpty ||
      album.isEmpty ||
      track.duration <= Duration.zero) {
    return null;
  }

  Future<Json?> get(NeteaseEndpoint endpoint, Json query) async {
    final reply = await request(endpoint, query);
    final body = reply['body'];
    return reply['status'] == 200 && body is Json && body['code'] == 200
        ? body
        : null;
  }

  try {
    final search = await get(NeteaseEndpoint.cloudsearch, {
      'keywords': artist,
      'type': 100,
      'limit': 20,
    });
    final result = search?['result'];
    if (result is! Map) return null;
    final artistId = _uniqueId(result['artists'], _name(artist));
    final creditId = track.credits.firstOrNull?.artistId;
    if (artistId == null || (creditId != null && creditId != '$artistId')) {
      return null;
    }

    final releases = await get(NeteaseEndpoint.artistAlbum, {
      'id': artistId,
      'limit': 100,
    });
    if (releases == null ||
        !_consistent(releases['artist'], _name(artist), artistId)) {
      return null;
    }
    final albumId = _uniqueId(releases['hotAlbums'], album);
    if (albumId == null) return null;
    final record = await get(NeteaseEndpoint.album, {'id': albumId});
    final songs = record?['songs'];
    if (songs is! List || !_consistent(record?['album'], album, albumId)) {
      return null;
    }
    StudioTrack? match;
    for (final song in songs) {
      if (song is! Map ||
          _name(song['name']) != title ||
          ArtistCredit.identifier(song['id']) == null ||
          !_consistent(song['al'] ?? song['album'], album, albumId)) {
        continue;
      }
      final artists = song['ar'] ?? song['artists'];
      if (artists is! List ||
          artists.isEmpty ||
          !_consistent(artists.first, _name(artist), artistId)) {
        continue;
      }
      final candidate = StudioTrack.fromCloud(song);
      if (candidate == null ||
          candidate.isCloudDisk ||
          candidate.isLocal ||
          candidate.credits.length != artists.length ||
          _name(candidate.artist) != _name(track.artist) ||
          candidate.duration <= Duration.zero ||
          (candidate.duration - track.duration).abs() >
              const Duration(milliseconds: 1500)) {
        continue;
      }
      if (match != null && match.id != candidate.id) return null;
      match = candidate;
    }
    return match;
  } on Exception {
    // A lookup failure must never prevent playback or erase existing lyrics.
    return null;
  }
}
