import 'dart:async';

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/lyric_match.dart';
import 'package:aonia/studio/track.dart';
import 'package:flutter_test/flutter_test.dart';

const artist = {'id': 51, 'name': '潮汐'};
const album = {'id': 73, 'name': 'Low Tide'};
const song = {
  'id': 100,
  'name': '海风',
  'dt': 181500,
  'ar': [artist],
  'al': album,
};
const upload = StudioTrack(
  id: 'cloud:998',
  artist: '潮汐',
  album: ' LOW  TIDE ',
  title: '海风',
  duration: Duration(minutes: 3),
  isCloudDisk: true,
);

class Catalog {
  final calls = <(NeteaseEndpoint, Json)>[];
  List<Json> artists = [
    {'id': 52, 'name': '潮汐乐队'},
    artist,
  ];
  List<Json> albums = [
    {'id': 74, 'name': 'Low Tide (Live)'},
    album,
  ];
  List<Json> songs = [song];

  Future<Json> request(NeteaseEndpoint endpoint, Json parameters) async {
    calls.add((endpoint, parameters));
    final Json data = switch (endpoint) {
      NeteaseEndpoint.cloudsearch => {
        'result': {'artists': artists},
      },
      NeteaseEndpoint.artistAlbum => {'artist': artist, 'hotAlbums': albums},
      NeteaseEndpoint.album => {'album': album, 'songs': songs},
      _ => throw StateError('Unexpected endpoint $endpoint'),
    };
    return {
      'status': 200,
      'body': {'code': 200, ...data},
    };
  }
}

void main() {
  test(
    'artist search, exact album and complete title yield a catalog ID',
    () async {
      final api = Catalog();
      final result = await matchLyricAlbum(upload, api.request);
      expect(result?.remoteId, '100');
      expect(result?.isCloudDisk, isFalse);
      expect(api.calls.map((call) => call.$1), [
        NeteaseEndpoint.cloudsearch,
        NeteaseEndpoint.artistAlbum,
        NeteaseEndpoint.album,
      ]);
      expect(api.calls[0].$2['keywords'], upload.artist);
      expect(api.calls[0].$2['type'], 100);
      expect(api.calls[1].$2['id'], artist['id']);
      expect(api.calls[2].$2['id'], album['id']);
    },
  );

  test('missing upload fields short-circuit before any request', () async {
    final api = Catalog();
    for (final missing in ['ar', 'al', 'dt']) {
      final record = upload.toRecord()..remove(missing);
      expect(
        await matchLyricAlbum(StudioTrack.fromCloud(record)!, api.request),
        isNull,
      );
    }
    expect(api.calls, isEmpty);
  });

  test(
    'ambiguous artist, album or recording does not select the first row',
    () async {
      final api = Catalog()..artists.add({...artist, 'id': 99});
      expect(await matchLyricAlbum(upload, api.request), isNull);
      expect(api.calls, hasLength(1));
      api.artists.removeLast();
      api.albums.add({...album, 'id': 98});
      expect(await matchLyricAlbum(upload, api.request), isNull);
      expect(api.calls, hasLength(3));
      api.albums.removeLast();
      api.songs.add({...song, 'id': 97, 'dt': 180000});
      expect(await matchLyricAlbum(upload, api.request), isNull);
    },
  );

  test('reject covers, extra artists, remixes, unrelated releases and invalid rows', () async {
    for (final patch in <Json>[
      {'name': '海风 (Remix)'},
      {'name': '海风（翻唱）'},
      {
        'ar': [
          {'name': '翻唱者'},
        ],
      },
      {
        'ar': [
          artist,
          {'name': '嘉宾'},
        ],
      },
      {
        'ar': [
          {...artist, 'id': 91},
        ],
      },
      {'ar': []},
      {
        'al': {...album, 'id': 92},
      },
      {
        'al': {...album, 'name': 'Low Tide (Live)'},
      },
      {'id': 0},
      {'dt': null},
      {'dt': 178499},
      {'dt': 181501},
    ]) {
      final api = Catalog()
        ..songs = [
          {...song, ...patch},
        ];
      expect(
        await matchLyricAlbum(upload, api.request),
        isNull,
        reason: '$patch',
      );
    }
  });

  test(
    'accept both edges of a 1.5 second gap and preserve version suffixes',
    () async {
      final api = Catalog()
        ..songs = [
          {...song, 'id': 300, 'name': '海风 (Live)'},
          {...song, 'dt': 178500},
        ];
      expect((await matchLyricAlbum(upload, api.request))?.remoteId, '100');
      api.songs = [song];
      expect((await matchLyricAlbum(upload, api.request))?.remoteId, '100');
    },
  );

  test(
    'network errors, malformed results and failed API codes are nonfatal',
    () async {
      for (final endpoint in [
        NeteaseEndpoint.cloudsearch,
        NeteaseEndpoint.artistAlbum,
        NeteaseEndpoint.album,
      ]) {
        final api = Catalog();
        for (final broken in <Json?>[
          null,
          {},
          {
            'status': 200,
            'body': {'code': 200, 'result': 'bad'},
          },
        ]) {
          final result = await matchLyricAlbum(upload, (key, params) async {
            if (key != endpoint) return api.request(key, params);
            if (broken == null) throw TimeoutException('offline');
            return broken;
          });
          expect(result, isNull);
        }
        expect(
          await matchLyricAlbum(upload, (key, params) async {
            final reply = await api.request(key, params);
            if (key == endpoint) reply['body']['code'] = 403;
            return reply;
          }),
          isNull,
        );
      }
    },
  );
}
