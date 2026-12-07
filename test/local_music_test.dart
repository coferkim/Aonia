import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/audio_tags.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/track.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:http/testing.dart';

void main() {
  late Directory root;
  late Directory home;
  late File wav;
  late int networkCalls;
  late NeteaseMusic client;

  NeteaseMusic open() => NeteaseMusic.local(
    home,
    httpClient: MockClient((_) async {
      networkCalls++;
      throw StateError('离线操作尝试联网');
    }),
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('aonia-local-test-');
    home = Directory.fromUri(root.uri.resolve('library/'));
    wav = File.fromUri(root.uri.resolve('海 岸.wav'));
    final header = ByteData(48)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, 40, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, 8000, Endian.little)
      ..setUint32(28, 16000, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, 4, Endian.little);
    await wav.writeAsBytes(header.buffer.asUint8List());
    networkCalls = 0;
    client = open();
  });
  tearDown(() async {
    client.close();
    await root.delete(recursive: true);
    expect(networkCalls, 0);
  });

  test(
    'repairTagText restores GBK and UTF-8 mojibake without touching clean text',
    () {
      final gbkGarbled = latin1.decode(gbk.encode('周杰伦'));
      expect(repairTagText(gbkGarbled), '周杰伦');
      final utf8Garbled = latin1.decode(utf8.encode('十一月的萧邦'));
      expect(repairTagText(utf8Garbled), '十一月的萧邦');
      expect(repairTagText('Jay Chou'), 'Jay Chou');
      expect(repairTagText('Café'), 'Café');
      expect(repairTagText('七里香'), '七里香');
      expect(repairTagText(''), '');
    },
  );

  for (final version in [3, 4]) {
    test('ID3v2.$version import keeps embedded cover and lyrics', () async {
      final audio = File.fromUri(root.uri.resolve('试听.mp3'));
      await audio.writeAsBytes(_taggedMp3(version));
      final library = client.library!;
      final track = await library.importFile(audio);
      expect(track.title, 'Test title');
      final cover = await track.artwork();
      expect(cover?.scheme, 'file');
      expect(await File.fromUri(cover!).readAsBytes(), _coverJpeg);
      expect(await library.lyricsFor(track.id), _embeddedLyrics);

      if (version == 4) {
        // Re-importing can repair an older entry that missed its picture.
        final index = File.fromUri(home.uri.resolve('library.json'));
        final document = jsonDecode(await index.readAsString());
        document['tracks'][0]['hasCover'] = false;
        await index.writeAsString(jsonEncode(document));
        await File.fromUri(cover).delete();
        expect((await library.importFile(audio)).id, track.id);
      }

      await audio.delete();
      final reopened = LocalMusicLibrary(home);
      final saved = (await reopened.tracks()).single;
      expect(await saved.artwork(), cover);
      expect(await File.fromUri(cover).readAsBytes(), _coverJpeg);
      expect(await reopened.lyricsFor(saved.id), _embeddedLyrics);
      expect(await reopened.audioUri(saved), isNotNull);
    });
  }

  test('a UTF-16 sidecar with a Unicode name survives file import', () async {
    const lyric = '[00:01.00]沿着海岸\n[00:02.30]继续走';
    final sidecar = File.fromUri(wav.uri.resolve('海%20岸.lrc'));
    await sidecar.writeAsBytes([
      0xff,
      0xfe,
      for (final unit in lyric.codeUnits) ...[unit & 0xff, unit >> 8],
    ]);
    final track = await client.library!.importFile(wav);
    await wav.delete();
    await sidecar.delete();
    expect(await LocalMusicLibrary(home).lyricsFor(track.id), lyric);
  });

  test(
    'directory scans and legacy entries read a GBK sidecar in place',
    () async {
      const lyric = '[00:01.00]海岸\n[00:03.40]灯火';
      final music = Directory.fromUri(root.uri.resolve('music/'));
      await music.create();
      final audio = await wav.copy(music.uri.resolve('歌曲.wav').toFilePath());
      final sidecar = File.fromUri(audio.uri.resolve('歌曲.lrc'));
      await sidecar.writeAsBytes(gbk.encode(lyric));
      final library = client.library!;
      expect(await library.scanDirectory(music), (added: 1, skipped: 0));
      final track = (await library.tracks()).single;
      expect(track.lyrics, lyric);
      expect(await library.audioUri(track), audio.uri);

      final index = File.fromUri(home.uri.resolve('library.json'));
      final document = jsonDecode(await index.readAsString());
      document['tracks'][0].remove('lyrics');
      await index.writeAsString(jsonEncode(document));
      expect((await client.lyrics(track.id))['body']['lrc']['lyric'], lyric);
      await sidecar.delete();
      expect((await LocalMusicLibrary(home).tracks()).single.lyrics, lyric);
    },
  );

  test('a fresh library works offline; imported media, lyrics and likes survive restarting and deleting the source', () async {
    expect((await client.searchSongs(''))['body']['result']['songCount'], 0);
    final library = client.library!;
    final track = await library.importFile(
      wav,
      title: '潮 汐',
      artist: 'Echo',
      album: '湾',
      lyrics: '[00:01.00]海岸',
    );
    expect((await library.importFile(wav)).id, track.id);
    final before = await wav.readAsBytes();
    await wav.delete();
    await client.call(NeteaseEndpoint.like, {'id': track.id});
    client.close();
    client = open();
    expect(
      (await client.searchSongs(
        ' ecHO ',
      ))['body']['result']['songs'].single['name'],
      '潮 汐',
    );
    expect(
      (await client.searchSongs('湾', offset: 1))['body']['result']['songs'],
      isEmpty,
    );
    expect(
      (await client.playlistTracks(
        LocalMusicLibrary.favorites,
      ))['body']['songs'].single['id'],
      track.id,
    );
    expect(
      (await client.call(NeteaseEndpoint.playlistDetail, {
        'id': LocalMusicLibrary.all,
      }))['body']['playlist']['trackCount'],
      1,
    );
    expect(
      (await client.lyrics(track.id))['body']['lrc']['lyric'],
      '[00:01.00]海岸',
    );
    final reply = await client.playbackUrl(track.id);
    final url = Uri.parse(reply['body']['data'].single['url']);
    expect(url.scheme, 'file');
    expect(await File.fromUri(url).readAsBytes(), before);
    expect(
      (await client.call(NeteaseEndpoint.songDetail, {
        'ids': '${track.id},local:absent',
      }))['body']['songs'],
      hasLength(1),
    );
    expect(
      (await client.call(NeteaseEndpoint.checkMusic, {
        'id': track.id,
      }))['body']['success'],
      true,
    );
    expect(
      (await client.call(NeteaseEndpoint.songUrlMatch, {
        'id': track.id,
      }))['body']['data'],
      url.toString(),
    );
    await client.call(NeteaseEndpoint.songLike, {
      'id': track.id,
      'like': false,
    });
    expect(
      (await client.call(NeteaseEndpoint.likelist))['body']['ids'],
      isEmpty,
    );
    await File.fromUri(url).delete();
    expect(
      (await client.playbackUrl(track.id))['body']['data'].single['url'],
      isNull,
    );
    expect(
      (await client.call(NeteaseEndpoint.songUrlMatch, {
        'id': track.id,
      }))['status'],
      404,
    );
  });

  test('concurrent writers do not lose tracks or favorites', () async {
    final other = LocalMusicLibrary(home);
    final second = File.fromUri(root.uri.resolve('second.wav'));
    await second.writeAsBytes([...await wav.readAsBytes(), 1]);
    final imports = await Future.wait([
      client.library!.importFile(wav),
      other.importFile(second),
      other.importFile(wav),
    ]);
    expect(imports.first.title, '海 岸');
    expect(imports.first.id, imports.last.id);
    await Future.wait(
      imports.map((track) => other.setFavorite(track.id, true)),
    );
    expect(await other.tracks(favoritesOnly: true), hasLength(2));
    expect(await other.setFavorite('local:not-found', true), isFalse);
    expect(
      (await client.call(NeteaseEndpoint.like, {
        'id': 'local:absent',
      }))['status'],
      404,
    );
  });

  test('failed import and invalid or incompatible index do not destroy existing data', () async {
    final library = client.library!;
    final empty = File.fromUri(root.uri.resolve('empty.mp3'));
    await empty.create();
    await expectLater(library.importFile(empty), throwsFormatException);
    await expectLater(
      library.importFile(File.fromUri(root.uri.resolve('bad.txt'))),
      throwsFormatException,
    );
    await expectLater(
      library.importFile(wav, duration: const Duration(seconds: -1)),
      throwsFormatException,
    );
    expect(await library.tracks(), isEmpty);
    await library.importFile(wav);
    final index = File.fromUri(home.uri.resolve('library.json'));
    final document = jsonDecode(await index.readAsString());
    document['tracks'][0]['extension'] = '../wav';
    final bad = jsonEncode(document);
    await index.writeAsString(bad);
    await expectLater(library.importFile(wav), throwsFormatException);
    expect(await index.readAsString(), bad);
    await index.writeAsString('{"schema":999}');
    await expectLater(library.tracks(), throwsFormatException);
  });

  test(
    'unavailable account and online-only data never fall through to HTTP',
    () async {
      expect((await client.call(NeteaseEndpoint.loginStatus))['status'], 503);
      expect(
        (await client.call(NeteaseEndpoint.search, {'type': 100}))['status'],
        503,
      );
      expect((await client.playbackUrl('123'))['status'], 503);
      expect((await client.lyrics('local:unknown'))['status'], 404);
      expect(
        (await client.call(
          NeteaseEndpoint.innerVersion,
        ))['body']['data']['version'],
        upstreamVersion,
      );
      client.close();
      await expectLater(client.searchSongs(''), throwsStateError);
    },
  );

  test(
    'all registered operations refuse to start networking in default mode',
    () async {
      final local = NeteaseMusic(
        httpClient: MockClient((_) async {
          networkCalls++;
          throw StateError('network');
        }),
      );
      addTearDown(local.close);
      for (final endpoint in NeteaseEndpoint.values) {
        final result = await local.call(endpoint);
        final expected = switch (endpoint) {
          NeteaseEndpoint.innerVersion => 200,
          NeteaseEndpoint.loginQrCreate ||
          NeteaseEndpoint.decrypt ||
          NeteaseEndpoint.eapiDecrypt => 400,
          _ => 503,
        };
        expect(result['status'], expected, reason: endpoint.module);
      }
    },
  );

  test(
    'opt-in networking never sends local ids upstream, including mixed batches',
    () async {
      final online = NeteaseMusic.local(
        home,
        offline: false,
        httpClient: MockClient((_) async {
          networkCalls++;
          throw StateError('network');
        }),
      );
      addTearDown(online.close);
      final track = await online.library!.importFile(wav);
      final result = await online.call(NeteaseEndpoint.songUrlV1302, {
        'id': track.id,
      });
      expect(result['status'], 302);
      expect(Uri.parse(result['redirectUrl']).scheme, 'file');
      expect((await online.lyrics(track.id))['body']['code'], 200);
      expect(
        (await online.call(NeteaseEndpoint.songDetail, {
          'ids': ['123', track.id],
        }))['status'],
        400,
      );
      expect((await online.playbackUrl('123,${track.id}'))['status'], 400);
      final absent = NeteaseMusic(offline: false);
      addTearDown(absent.close);
      expect((await absent.playbackUrl(track.id))['status'], 404);
    },
  );

  test('public cache is available on a local search miss; signed media and sessions never persist', () async {
    final cache = client.catalog!;
    final query = {'keywords': 'sea', 'limit': 30, 'offset': 0, 'type': 1};
    final search = {
      'status': 200,
      'body': {
        'code': 200,
        'result': {
          'songCount': 1,
          'songs': [
            {'id': 7},
          ],
        },
      },
    };
    await cache.write(
      NeteaseEndpoint.cloudsearch,
      query,
      search,
      DateTime.now(),
    );
    expect((await client.searchSongs('sea'))['fromCache'], true);
    await client.library!.importFile(wav, title: 'Sea');
    expect(
      (await client.searchSongs(
        'sea',
      ))['body']['result']['songs'].first['local'],
      true,
    );
    for (final url in [
      'https://m7.music.126.net/test.mp3',
      'https://music.163.com/stream?signature=secret',
    ]) {
      await cache.write(
        NeteaseEndpoint.album,
        {'id': 7},
        {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'url': url},
          },
        },
        DateTime.now(),
      );
      expect(await cache.read(NeteaseEndpoint.album, {'id': 7}), isNull);
    }
    client.restoreSession({'MUSIC_A': 'demo'});
    expect(
      (await client.call(NeteaseEndpoint.album, {'id': 7}))['status'],
      503,
    );
  });

  test('public metadata cache is durable, canonical, sanitized, and does not store authenticated results', () async {
    final catalog = OfflineCatalog(
      Directory.fromUri(root.uri.resolve('cache/')),
    );
    final gateway = NeteaseMusic(
      offline: false,
      catalog: catalog,
      sender: (path, data, options) async => {
        'status': 200,
        'body': {
          'code': 200,
          'lrc': {'lyric': 'wave'},
        },
        'cookie': ['SECRET=test'],
      },
    );
    addTearDown(gateway.close);
    await gateway.call(NeteaseEndpoint.lyric, {
      'id': 1,
      'nested': {'b': 2, 'a': 1},
    });
    final local = NeteaseMusic(
      catalog: catalog,
      httpClient: MockClient((_) async {
        networkCalls++;
        throw StateError('network');
      }),
    );
    addTearDown(local.close);
    final response = await local.call(NeteaseEndpoint.lyric, {
      'nested': {'a': 1, 'b': 2},
      'id': 1,
    });
    expect(response['fromCache'], true);
    expect(response['body']['lrc']['lyric'], 'wave');
    expect(response['cookie'], isEmpty);
    final stored = await catalog.directory
        .list()
        .where((file) => file is File)
        .cast<File>()
        .single;
    expect(await stored.readAsString(), isNot(contains('SECRET')));
    gateway.restoreSession({'MUSIC_U': 'test'});
    await gateway.lyrics('private');
    expect(
      await catalog.read(NeteaseEndpoint.lyric, {'id': 'private'}),
      isNull,
    );
    expect(
      catalog.accepts(NeteaseEndpoint.lyric, {
        'x': [
          {'Token': 'secret'},
        ],
      }),
      false,
    );
    expect(catalog.accepts(NeteaseEndpoint.songUrlV1, {}), false);
    await catalog.write(
      NeteaseEndpoint.lyric,
      {'id': 2},
      {
        'status': 200,
        'body': {'code': 200, 'cookie': 'secret'},
      },
      DateTime.now(),
    );
    expect(await catalog.read(NeteaseEndpoint.lyric, {'id': 2}), isNull);
    await stored.writeAsString('corrupt');
    expect(
      (await local.call(NeteaseEndpoint.lyric, {
        'id': 1,
        'nested': {'b': 2, 'a': 1},
      }))['status'],
      503,
    );
  });

  test('local playlists survive restarts and serve playlist routes', () async {
    final library = client.library!;
    final track = await library.importFile(wav, title: '潮汐');
    final second = File.fromUri(root.uri.resolve('second.wav'));
    await second.writeAsBytes([...await wav.readAsBytes(), 1]);
    final other = await library.importFile(second);
    final created = await library.createPlaylist('  通勤  ');
    expect(created.name, '通勤');
    expect(created.id, LocalMusicLibrary.playlistId(created.pid));
    expect(await library.playlists(), hasLength(1));
    expect(await library.addToPlaylist(created.pid, track.id), isTrue);
    expect(await library.addToPlaylist(created.pid, track.id), isTrue);
    expect(await library.addToPlaylist(created.pid, other.digest), isTrue);
    expect(await library.playlistTracks(created.pid), hasLength(2));
    expect(await library.addToPlaylist(created.pid, 'local:absent'), isFalse);
    expect(await library.addToPlaylist('ffffffffffff', track.id), isFalse);
    expect(await library.renamePlaylist(created.pid, ' 夜车 '), isTrue);
    expect((await library.playlists()).single.name, '夜车');
    final detail = await client.call(NeteaseEndpoint.playlistDetail, {
      'id': created.id,
    });
    expect(detail['body']['playlist']['name'], '夜车');
    expect(detail['body']['playlist']['trackCount'], 2);
    expect(detail['body']['playlist']['tracks'].first['local'], true);
    final paged = await client.call(NeteaseEndpoint.playlistTrackAll, {
      'id': created.id,
      'limit': 1,
    });
    expect(paged['body']['songs'], hasLength(1));
    expect(
      (await client.call(NeteaseEndpoint.playlistDetail, {
        'id': 'local:playlist:ffffffffffff',
      }))['status'],
      404,
    );
    expect(await library.removeFromPlaylist(created.pid, other.id), isTrue);
    expect(await library.removeFromPlaylist(created.pid, other.id), isFalse);
    client.close();
    client = open();
    final reopened = client.library!;
    expect((await reopened.playlists()).single.name, '夜车');
    expect(await reopened.playlistTracks(created.pid), hasLength(1));
    expect((await reopened.track(track.id))?.id, track.id);
    expect(await reopened.track('local:absent'), isNull);
    expect(await reopened.deletePlaylist(created.pid), isTrue);
    expect(await reopened.deletePlaylist(created.pid), isFalse);
    expect(await reopened.playlists(), isEmpty);
  });

  test('a corrupt playlists.json never damages the track library', () async {
    final library = client.library!;
    await library.importFile(wav);
    await library.createPlaylist('坏');
    final file = File.fromUri(home.uri.resolve('playlists.json'));
    await file.writeAsString('{"schema":9}');
    await expectLater(library.playlists(), throwsFormatException);
    await expectLater(
      client.call(NeteaseEndpoint.playlistDetail, {
        'id': 'local:playlist:aaaaaaaaaaaa',
      }),
      throwsFormatException,
    );
    expect(await library.tracks(), hasLength(1));
    await file.writeAsString(
      '{"schema":1,"playlists":[{"pid":"zz","name":"x","digests":["z"],"createdAt":0}]}',
    );
    await expectLater(library.playlists(), throwsFormatException);
    final danglingPid = 'a' * 12, missingDigest = 'b' * 64;
    await file.writeAsString(
      '{"schema":1,"playlists":[{"pid":"$danglingPid","name":"x","digests":["$missingDigest"],"createdAt":0}]}',
    );
    final stored = await library.playlists();
    expect(stored.single.digests, hasLength(1));
    expect(await library.playlistTracks(stored.single.pid), isEmpty);
  });

  test('playlist writes serialize with imports and favorites', () async {
    final other = LocalMusicLibrary(home);
    final second = File.fromUri(root.uri.resolve('second.wav'));
    await second.writeAsBytes([...await wav.readAsBytes(), 1]);
    final results = await Future.wait([
      client.library!.importFile(wav),
      other.createPlaylist('通勤'),
      other.importFile(second),
      other.createPlaylist('夜车'),
    ]);
    final tracks = results.whereType<LocalTrack>();
    expect(tracks, hasLength(2));
    final lists = await other.playlists();
    expect(lists.map((list) => list.name).toSet(), {'通勤', '夜车'});
    final first = tracks.first;
    expect(await other.addToPlaylist(lists.first.pid, first.id), isTrue);
    await Future.wait(tracks.map((track) => other.setFavorite(track.id, true)));
    expect(await other.tracks(favoritesOnly: true), hasLength(2));
    expect(await other.playlistTracks(lists.first.pid), hasLength(1));
  });

  test(
    'scanDirectory imports a tree once, skips known files on rescan',
    () async {
      final music = Directory.fromUri(root.uri.resolve('media-scan/'));
      await music.create();
      final nested = Directory.fromUri(music.uri.resolve('专辑 A/'));
      await nested.create();
      final deep = Directory.fromUri(nested.uri.resolve('disc 2/'));
      await deep.create();
      final bytes = await wav.readAsBytes();
      await File.fromUri(music.uri.resolve('a.wav')).writeAsBytes(bytes);
      await File.fromUri(nested.uri.resolve('b.wav'))
          .writeAsBytes([...bytes, 1]);
      for (final (index, name) in const ['c.wav', 'd.wav', 'e.wav'].indexed) {
        await File.fromUri(deep.uri.resolve(name))
            .writeAsBytes([...bytes, index + 5]);
      }
      await File.fromUri(music.uri.resolve('notes.txt'))
          .writeAsBytes([1, 2, 3]);
      await File.fromUri(nested.uri.resolve('empty.mp3')).create();
      final totals = <int>[];
      // workers 少于文件数，验证哈希池任务续派协议覆盖全部目录
      final first = await client.library!.scanDirectory(
        music,
        workers: 2,
        onProgress: (done, total, _) => totals.add(total),
      );
      expect(first.added, 5);
      expect(first.skipped, 1);
      expect(totals.any((total) => total == 0), isTrue);
      expect(
        totals.where((total) => total > 0).every((total) => total == 6),
        isTrue,
      );
      expect(await client.library!.tracks(), hasLength(5));
      // 原地索引：播放地址指向原始文件，而不是复制到 media/ 的副本
      final scanned = (await client.library!.tracks()).first;
      final uri = await client.library!.audioUri(scanned);
      expect(uri, isNotNull);
      expect(uri!.toFilePath().toLowerCase(), contains('media-scan'));
      // 旧版本遗留的 C 盘副本会被清理，源文件保持原盘不动
      final copies = Directory.fromUri(home.uri.resolve('media/'));
      await copies.create(recursive: true);
      final copy = File.fromUri(
        copies.uri.resolve('${scanned.digest}.${scanned.extension}'),
      );
      await copy.writeAsBytes([1, 2, 3]);
      expect(await client.library!.pruneCopies(), 3);
      expect(await copy.exists(), isFalse);
      expect(await File.fromUri(Uri.file(scanned.source)).exists(), isTrue);
      final second = await client.library!.scanDirectory(music);
      expect((second.added, second.skipped), (0, 6));
      expect(await client.library!.tracks(), hasLength(5));
      // 修改一个文件后重扫：mtime/大小增量比对只处理变化的文件
      await File.fromUri(music.uri.resolve('a.wav'))
          .writeAsBytes([...bytes, 9]);
      final third = await client.library!.scanDirectory(music, workers: 2);
      expect((third.added, third.skipped), (1, 5));
      expect(await client.library!.tracks(), hasLength(6));
      final cancelled = await client.library!.scanDirectory(
        music,
        keepGoing: () => false,
      );
      expect((cancelled.added, cancelled.skipped), (0, 0));
      expect(LocalMusicLibrary.supportsExtension('x.FLaC'), isTrue);
      expect(LocalMusicLibrary.supportsExtension('no_dot_wav'), isFalse);
    },
  );

  test(
    'local songs round-trip through StudioTrack and playback memory',
    () async {
      final track = await client.library!.importFile(
        wav,
        title: '潮汐',
        artist: 'Echo',
        album: '湾',
        duration: const Duration(seconds: 30),
      );
      final song = StudioTrack.fromCloud(track.song);
      expect(song, isNotNull);
      expect(song!.isLocal, isTrue);
      expect(song.id, track.id);
      expect(song.remoteId, track.id);
      expect(song.title, '潮汐');
      expect(
        StudioTrack.fromCloud({'id': 'local:nothex', 'name': 'x'}),
        isNull,
      );
      expect(StudioTrack.fromCloud({'id': track.id, 'name': '潮汐'}), isNotNull);
      expect(StudioTrack.fromCloud({'id': 'cloud:123', 'name': 'x'}), isNull);
      final memory = PlaybackMemory(root);
      await memory.write(
        [song],
        song,
        const Duration(seconds: 3),
        QueueMode.sequential,
        false,
      );
      final restored = await memory.read();
      expect(restored?.queue.single.id, track.id);
      expect(restored?.current?.isLocal, true);
      expect(restored?.position, const Duration(seconds: 3));
    },
  );
}

const _embeddedLyrics = '[00:00.26]潮汐\n[00:01.04]海岸';
final _coverJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAgAAAQABAAD//gAPTGF2YzYzLjEuMTAyAP/bAEMACAQEBAQEBQUF'
  'BQUFBgYGBgYGBgYGBgYGBgcHBwgICAcHBwYGBwcICAgICQkJCAgICAkJCgoKDAwLCw4O'
  'DhERFP/EAE0AAQEAAAAAAAAAAAAAAAAAAAAFAQEBAQAAAAAAAAAAAAAAAAAABQcQAQAA'
  'AAAAAAAAAAAAAAAAAAARAQAAAAAAAAAAAAAAAAAAAAD/wAARCABAAEADASIAAhEAAxEA'
  '/9oADAMBAAIRAxEAPwCUA0NBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAf/2Q==',
);

List<int> _taggedMp3(int version) {
  List<int> size(int length, {required bool syncSafe}) {
    final bits = syncSafe ? 7 : 8;
    return [
      for (final part in [3, 2, 1, 0])
        (length >> (bits * part)) & ((1 << bits) - 1),
    ];
  }

  List<int> frame(String name, List<int> bytes) => [
    ...name.codeUnits,
    ...size(bytes.length, syncSafe: version == 4),
    0,
    0,
    ...bytes,
  ];

  final id3 = [
    ...frame('TIT2', [0, ...'Test title'.codeUnits]),
    ...frame('APIC', [0, ...'image/jpeg'.codeUnits, 0, 3, 0, ..._coverJpeg]),
    if (version == 3)
      ...frame('USLT', [
        1,
        ...'zho'.codeUnits,
        0xff,
        0xfe,
        0,
        0,
        0xff,
        0xfe,
        for (final unit in _embeddedLyrics.codeUnits) ...[
          unit & 0xff,
          unit >> 8,
        ],
      ])
    else
      ...frame('TXXX', [
        3,
        ...'USLT'.codeUnits,
        0,
        ...utf8.encode(_embeddedLyrics),
      ]),
  ];
  return [
    ...'ID3'.codeUnits,
    version,
    0,
    0,
    ...size(id3.length, syncSafe: true),
    ...id3,
    for (var i = 0; i < 3; i++) ...[0xff, 0xfb, 0x90, 0x64, ...Uint8List(413)],
  ];
}
