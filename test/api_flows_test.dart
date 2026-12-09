import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:aonia/api/netease.dart';
import 'package:aonia/api/src/module_context.dart' show answer;
import 'package:flutter_test/flutter_test.dart';

typedef Endpoint = NeteaseEndpoint;

NeteaseMusic client({
  RequestSender? sender,
  ResourceSender? resource,
  VerificationProvider? verification,
}) {
  final music = NeteaseMusic(
    offline: false,
    verification: verification,
    random: Random(42),
    clock: () => DateTime.utc(2026),
    sender:
        sender ??
        (path, data, options) async => fail('unexpected route: $path'),
    resource:
        resource ??
        (method, uri, {headers = const {}, bytes}) async =>
            fail('unexpected resource: $uri'),
  );
  addTearDown(music.close);
  return music;
}

ResourceReply textReply(
  String text, [
  Map<String, String> headers = const {},
]) => ResourceReply(200, Uint8List.fromList(utf8.encode(text)), headers);

void main() {
  test('QR creation is local, escapes keys, renders a PNG, propagates 800–803 and login cookies', () async {
    final music = client(
      sender: (path, data, options) async {
        if (path.endsWith('unikey')) {
          return answer({'code': 200, 'unikey': 'a&b'});
        }
        expect(path, '/api/login/qrcode/client/login');
        expect(data['type'], 3);
        final state = data['key'];
        return answer({
          'code': state,
        }, cookies: state == 803 ? ['MUSIC_U=sample'] : []);
      },
    );
    final token = (await music.call(
      Endpoint.loginQrKey,
    ))['body']['data']['unikey'];
    final offline = NeteaseMusic();
    addTearDown(offline.close);
    expect((await offline.call(Endpoint.loginQrCreate))['status'], 400);
    final qr = (await offline.call(Endpoint.loginQrCreate, {
      'key': token,
      'qrimg': true,
      'platform': 'web',
      'cookie': {'sDeviceId': 'fixture'},
    }))['body']['data'];
    final link = Uri.parse(qr['qrurl']);
    expect(link.host, 'music.163.com');
    expect(link.queryParameters['codekey'], token);
    expect(
      link.queryParameters['chainId'],
      startsWith('v1_fixture_web_login_'),
    );
    expect(base64Decode((qr['qrimg'] as String).split(',').last).take(8), [
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
    ]);
    for (final state in [800, 801, 802, 803]) {
      final response = await music.call(Endpoint.loginQrCheck, {'key': state});
      expect(response['body'], {
        'code': state,
        'cookie': state == 803 ? 'MUSIC_U=sample' : '',
      });
    }
  });

  test('verification delegates to a supplied verifier; verification link preserves signed query values', () async {
    final music = client(
      verification: (version) async => version == 'v3' ? 'verified' : null,
      sender: (path, data, options) async {
        expect(jsonDecode(data['params']), {'event_id': 'a&b', 'sign': '+'});
        return answer({
          'code': 200,
          'data': {'qrCode': 'x/y'},
        });
      },
    );
    expect(
      (await music.call(Endpoint.registerChecktokenV2))['body']['registered'],
      false,
    );
    expect(
      (await music.call(Endpoint.registerChecktokenV3))['body']['token'],
      'verified',
    );
    final qr = (await music.call(Endpoint.verifyGetQr, {
      'evid': 'a&b',
      'sign': '+',
      'token': 't&1',
      'vid': 1,
      'type': 2,
    }))['body']['data'];
    expect(Uri.parse(qr['qrurl']).queryParameters['verifyToken'], 't&1');
    expect(qr['qrimg'], startsWith('data:image/png;base64,'));
  });

  test('event pagination deduplicates ids, preserves anonymous events and reports partial availability', () async {
    final cursors = <int>[];
    final music = client(
      sender: (path, data, options) async {
        if (path == '/api/nuser/account/get') {
          return answer(
            {
              'code': 200,
              'profile': {'userId': 17},
            },
            cookies: ['session=a'],
          );
        }
        expect(path, '/api/event/get/17');
        expect(data['limit'], 100);
        cursors.add(data['time']);
        final first = cursors.length == 1;
        return answer(
          {
            'code': 200,
            'size': 5,
            'events': first
                ? [
                    {'id': 1},
                    {},
                  ]
                : [
                    {'id': 1},
                    {'id': 2},
                  ],
            'more': first,
            'lasttime': first ? 100 : 50,
          },
          cookies: ['page=${cursors.length}'],
        );
      },
    );
    final result = await music.call(Endpoint.userEventAll);
    expect(cursors, [-1, 100]);
    expect(result['cookie'], ['session=a', 'page=1', 'page=2']);
    expect(result['body'], {
      'code': 200,
      'events': [
        {'id': 1},
        {},
        {'id': 2},
      ],
      'size': 5,
      'retrievedCount': 3,
      'unavailableCount': 2,
      'sizeMismatch': true,
      'pageCount': 2,
      'more': false,
      'lasttime': 50,
    });
  });

  test('event paging stops at missing account, repeated cursor, failed page or safety cap', () async {
    for (final scenario in ['no account', 'stalled', 'failure', 'cap']) {
      var pages = 0;
      final music = client(
        sender: (path, data, options) async {
          if (path.endsWith('account/get')) {
            return answer({
              'code': 200,
              if (scenario != 'no account') 'account': {'id': 12},
            });
          }
          pages++;
          if (scenario == 'failure') throw const MusicFailure(403, 'private');
          return answer({
            'code': 200,
            'events': [],
            'more': true,
            'lasttime': scenario == 'stalled' ? 2 : pages,
          });
        },
      );
      final result = await music.call(Endpoint.userEventAll);
      expect(
        result['status'],
        {
          'no account': 401,
          'failure': 403,
          'stalled': 502,
          'cap': 502,
        }[scenario],
      );
      expect(
        pages,
        {'no account': 0, 'failure': 1, 'stalled': 2, 'cap': 1000}[scenario],
      );
    }
  });

  test('playlist pages respect slice boundaries; track edit retry is limited to business code 512', () async {
    final arguments = <dynamic>[];
    final music = client(
      sender: (path, data, options) async {
        if (path.endsWith('/playlist/detail')) {
          return answer({
            'code': 200,
            'playlist': {
              'trackIds': [
                for (final id in [1, 2, 3, 4]) {'id': id},
              ],
            },
          });
        }
        if (path.endsWith('/song/detail')) {
          return answer({'code': 200, 'songs': jsonDecode(data['c'])});
        }
        arguments.add(jsonDecode(data['trackIds']));
        if (arguments.length == 1) {
          throw const MusicFailure(512, 'repeat', {'code': 512});
        }
        return answer({'code': 200});
      },
    );
    expect(
      (await music.playlistTracks('9', offset: 1, limit: 2))['body']['songs'],
      [
        {'id': 2},
        {'id': 3},
      ],
    );
    expect(
      (await music.playlistTracks('9', offset: 99))['body']['songs'],
      isEmpty,
    );
    expect(
      (await music.call(Endpoint.playlistTracks, {
        'pid': 9,
        'op': 'add',
        'tracks': '1,3',
      }))['body']['code'],
      200,
    );
    expect(arguments, [
      ['1', '3'],
      ['1', '3', '1', '3'],
    ]);
    expect((await music.call(Endpoint.playlistTracks))['status'], 400);
    final denied = client(
      sender: (path, data, options) async =>
          throw const MusicFailure(403, 'private'),
    );
    expect(
      (await denied.call(Endpoint.playlistTracks, {
        'tracks': '1',
      }))['body']['code'],
      403,
    );
  });

  test('playback orders ids, reports missing rights, preserves quality and only uses authorized sources', () async {
    final calls = <String>[];
    final music = client(
      sender: (path, data, options) async {
        calls.add(path);
        if (path.contains('/download/')) {
          return answer({'code': 200, 'data': {}});
        }
        if (path.endsWith('/v1')) {
          if (data['level'] == 'vivid') {
            expect(data['encodeType'], 'mp3');
            expect(options['cookie']['os'], 'android');
          }
          if (data['level'] == 'sky') expect(data['immerseType'], 'c51');
          return answer({
            'code': 200,
            'data': [
              {'url': 'https://music.163.com/sample'},
            ],
          });
        }
        return answer({
          'code': 200,
          'data': [
            {'id': 2, 'code': 404, 'url': null},
            {'id': 1, 'code': 200, 'url': 'https://music.163.com/sample'},
          ],
        });
      },
    );
    expect(
      (await music.call(Endpoint.songUrl, {
        'id': '1,2',
      }))['body']['data'].first['id'],
      1,
    );
    expect(
      (await music.call(Endpoint.checkMusic, {'id': 2}))['body']['success'],
      false,
    );
    expect(
      (await music.call(Endpoint.songUrlMatch, {'id': '1,2'}))['body']['data'],
      'https://music.163.com/sample',
    );
    expect((await music.playbackUrl('1', level: 'vivid'))['body']['code'], 200);
    final redirect = await music.call(Endpoint.songUrlV1302, {
      'id': 1,
      'level': 'sky',
    });
    expect(redirect['status'], 302);
    expect(redirect['redirectUrl'], 'https://music.163.com/sample');
    expect(calls.sublist(calls.length - 2), [
      '/api/song/enhance/download/url/v1',
      '/api/song/enhance/player/url/v1',
    ]);
    final count = calls.length;
    expect(
      (await music.call(Endpoint.songUrlMatch, {
        'source': 'external',
      }))['status'],
      422,
    );
    expect(
      (await music.call(Endpoint.songUrlV1, {'unblock': true}))['status'],
      422,
    );
    expect(calls, hasLength(count));
  });

  test('batched requests, custom route and anonymous registration pass through only expected fields', () async {
    final music = client(
      sender: (path, data, options) async {
        if (path.endsWith('anonimous')) {
          expect(base64Decode(data['username']), isNotEmpty);
          return answer({'code': 200}, cookies: ['demo=sample']);
        }
        return answer({
          'code': 200,
          'payload': data,
          'cookies': options['cookie'],
        });
      },
    );
    expect(
      (await music.call(Endpoint.batch, {
        '/api/song/detail': '{}',
        'other': 1,
      }))['body']['payload'],
      {'/api/song/detail': '{}'},
    );
    expect(
      (await music.call(Endpoint.api, {
        'uri': 'https://example.com',
      }))['status'],
      400,
    );
    expect(
      (await music.call(Endpoint.api, {
        'uri': '/api/test',
        'data': '{"cookie":"a=b"}',
      }))['body']['cookies'],
      {'a': 'b'},
    );
    expect(
      (await music.call(Endpoint.registerAnonimous))['body']['cookie'],
      'demo=sample',
    );
  });

  test(
    'audio fingerprint and related playlists parse direct resources',
    () async {
      final music = client(
        resource: (method, uri, {headers = const {}, bytes}) async {
          expect(method, 'GET');
          if (uri.path.contains('/match')) {
            expect(uri.queryParameters['rawdata'], 'a+/=&');
            return textReply('{"data":[1]}');
          }
          return textReply(
            '<div class="cver u-cover u-cover-3"><img src="https://p1.music.126.net/a?param=50y50"><a class="sname f-fs1 s-fc0" href="/playlist?id=1">潮</a><a class="nm nm f-thide s-fc3" href="/user/home?id=2">海</a>',
          );
        },
      );
      expect(
        (await music.call(Endpoint.audioMatch, {
          'audioFP': 'a+/=&',
          'duration': 2,
        }))['body']['data'],
        [1],
      );
      final item = (await music.call(Endpoint.relatedPlaylist, {
        'id': 3,
      }))['body']['playlists'].single;
      expect(item, {
        'id': '1',
        'name': '潮',
        'coverImgUrl': 'https://p1.music.126.net/a',
        'creator': {'userId': '2', 'nickname': '海'},
      });
    },
  );

  test(
    'ad claims require callback fields and never generate receipts',
    () async {
      var requests = 0;
      final music = client(
        sender: (path, data, options) async {
          requests++;
          expect(jsonDecode(data['reqParam'])['reqUid'], 'fixture');
          expect(options['checkToken'], 'v3');
          return answer({'code': 200});
        },
      );
      expect((await music.call(Endpoint.adListeningRightsGain))['status'], 400);
      expect(requests, 0);
      expect(
        (await music.call(Endpoint.adListeningRightsGain, {
          'reqUid': 'fixture',
          'exposureTime': 1,
          'contextInfo': {'sample': true},
        }))['body']['data']['code'],
        200,
      );
      expect(requests, 1);
    },
  );

  test('listening reports validate login and require acknowledgements for both multipart uploads', () async {
    var confirms = false;
    final submitted = <String>[], actions = <String>[];
    final music = client(
      sender: (path, data, options) async {
        expect(options['host'], 'clientlog.music.163.com');
        actions.add(jsonDecode(data['logs']).single['action']);
        return answer({'code': 200});
      },
      resource: (method, uri, {headers = const {}, bytes}) async {
        final contents = latin1.decode(bytes!);
        final filename = RegExp('filename="([^"]+)"').firstMatch(contents)![1]!;
        expect(uri.host, 'clientlog3.music.163.com');
        expect(
          headers['Content-Type'],
          startsWith('multipart/form-data; boundary='),
        );
        expect(headers['User-Agent'], contains('NeteaseMusicDesktop/'));
        expect(headers['Cookie'], contains('_ntes_nnid=,'));
        expect(headers['Cookie'], isNot(contains('_ntes_nnid=%2C')));
        expect(
          RegExp(r'deviceId=[0-9A-F]{32}').hasMatch(headers['Cookie'] ?? ''),
          isTrue,
        );
        final start = contents.indexOf('\r\n\r\n') + 4;
        expect(contents.substring(start, start + 4), 'NCBL');
        submitted.add(filename);
        return textReply(
          jsonEncode({
            'code': 200,
            'data': {'successfiles': ifConfirmed(filename, confirms)},
          }),
        );
      },
    );
    expect((await music.call(Endpoint.scrobbleV1))['status'], 400);
    const parameters = {'id': 11, 'sourceid': 12, 'time': 7, 'total': 6};
    expect((await music.call(Endpoint.scrobbleV1, parameters))['status'], 401);
    music.restoreSession({'MUSIC_U': 'test'});
    expect(
      (await music.call(Endpoint.scrobbleV1, parameters))['body']['code'],
      -1,
    );
    confirms = true;
    final result = await music.call(Endpoint.scrobbleV1, parameters);
    expect(result['body']['details'].keys, unorderedEquals(['plv', 'pld']));
    expect(submitted.toSet(), hasLength(3));
    await music.call(Endpoint.scrobble, parameters);
    expect(actions, ['startplay', 'play']);
  });
}

List<String> ifConfirmed(String name, bool confirmed) =>
    confirmed ? [name] : [];
