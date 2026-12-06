import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:aonia/api/netease.dart';
import 'package:aonia/api/src/neapi.dart';
import 'package:aonia/api/src/protocol.dart';
import 'package:aonia/api/src/session.dart';
import 'package:aonia/api/src/transport.dart';
import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final samples = jsonDecode(
    File('test/fixtures/protocol_4_41_1.json').readAsStringSync(),
  ) as Json;
  final protocol = MusicProtocol(Random(41));
  final time = DateTime.utc(2026);
  const plain = {'name': '潮汐', 'id': 42};
  const decoded = {'code': 200, 'data': '潮汐'};
  const route = '/api/fixture';

  test('envelopes match independent upstream vectors; decrypt helpers validate inputs offline', () async {
    expect(protocol.eapi(route, plain)['params'], samples['eapi']);
    expect(protocol.linuxapi(plain)['eparams'], samples['linux']);
    expect(protocol.weapi(plain, secret: 'aaaaaaaaaaaaaaaa'), samples['weapi']);
    expect(protocol.signExchange('123', '456'), samples['sign']);
    expect(protocol.openExchange(samples['handshake'])['version'], 7);
    final music = NeteaseMusic();
    addTearDown(music.close);
    Future<Json> decrypt(String mode, dynamic value, {bool request = true}) =>
        music.call(NeteaseEndpoint.decrypt, {
          'crypto': mode,
          'data': value,
          'isReq': request,
        });
    expect(
      (await music.call(NeteaseEndpoint.eapiDecrypt, {
        'hexString': samples['eapi'],
      }))['body']['data'],
      {'url': route, 'data': plain},
    );
    expect((await decrypt('api', jsonEncode(plain)))['body']['data'], plain);
    expect(
      (await decrypt('linuxapi', samples['linux']))['body']['data'],
      plain,
    );
    expect(
      (await decrypt(
        'linuxapi',
        jsonEncode(plain),
        request: false,
      ))['body']['data'],
      plain,
    );
    expect(
      (await decrypt('eapi', samples['body'], request: false))['body']['data'],
      decoded,
    );
    expect(
      (await decrypt('weapi', samples['gzip'], request: false))['body']['data'],
      decoded,
    );
    expect(
      (await decrypt(
        'xeapi',
        base64Encode(hexBytes(samples['gzip'])),
        request: false,
      ))['body']['data'],
      decoded,
    );
    for (final (mode, value) in [
      ('weapi', 'a'),
      ('xeapi', 'a'),
      ('other', 'a'),
      ('eapi', 'xx'),
      ('eapi', ''),
    ]) {
      expect((await decrypt(mode, value))['status'], 400);
    }
  });

  test('direct transports encode a single HTTPS origin per mode; never follow redirects or override domain', () async {
    for (final (mode, host, path) in [
      ('api', 'interface.music.163.com', route),
      ('weapi', 'music.163.com', '/weapi/fixture'),
      ('eapi', 'interfacepc.music.163.com', '/eapi/fixture'),
      ('linuxapi', 'music.163.com', '/api/linux/forward'),
    ]) {
      final transport = DirectTransport(
        MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.host, host);
          expect(request.url.path, path);
          expect(request.followRedirects, false);
          final data = request.bodyFields;
          if (mode == 'eapi') {
            final sent = protocol.eapiRequest(data['params']!)['data'];
            expect(sent['header']['MUSIC_U'], 'sample');
            expect(sent['name'], '潮汐');
          }
          if (mode == 'linuxapi') {
            expect(protocol.linuxRequest(data['eparams']!)['params']['id'], 42);
          }
          if (mode == 'api') expect(data['name'], '潮汐');
          if (mode == 'weapi') {
            expect(data.keys, unorderedEquals(['params', 'encSecKey']));
          }
          return http.Response(
            '{"code":"200"}',
            200,
            headers: {
              'set-cookie':
                  '__csrf=received; Domain=.music.163.com; Path=/; HttpOnly',
            },
          );
        }),
        () => time,
        Random(2),
        const Duration(seconds: 1),
        null,
      );
      addTearDown(transport.close);
      final result = await transport.request(route, plain, {
        'crypto': mode,
        'cookie': {'MUSIC_U': 'sample'},
        'domain': 'https://example.com',
      });
      expect(result['body']['code'], 200);
      expect(transport.session.cookies['__csrf'], 'received');
    }
  });

  test('invalid route and unsupported mode reject before first request; verifier token is optional', () async {
    var requests = 0;
    final music = NeteaseMusic(
      offline: false,
      httpClient: MockClient((request) async {
        requests++;
        expect(request.headers.containsKey('X-antiCheatToken'), isFalse);
        return http.Response('{"code":200}', 200);
      }),
    );
    addTearDown(music.close);
    expect(
      (await music.call(NeteaseEndpoint.api, {
        'uri': '/api/test',
        'crypto': 'unknown',
      }))['status'],
      422,
    );
    expect(
      (await music.call(NeteaseEndpoint.api, {
        'uri': 'https://example.com/test',
      }))['status'],
      400,
    );
    expect(requests, 0);
    // Without a verifier token, checkToken endpoints still reach NetEase
    // without attaching X-antiCheatToken (matching upstream behavior).
    expect(
      (await music.call(NeteaseEndpoint.likeV1, {
        'id': 31,
        'crypto': 'api',
      }))['status'],
      200,
    );
    expect(requests, 1);
    for (final uri in [
      'http://music.163.com/x',
      'https://music.163.com.example.com/',
      'https://user@music.163.com/',
      'https://music.163.com:9000/',
    ]) {
      expect(DirectTransport.allowedResource(Uri.parse(uri)), false);
    }
    final verified = NeteaseMusic(
      offline: false,
      verification: (version) async =>
          version == 'v3' ? 'completed-by-user' : null,
      httpClient: MockClient((request) async {
        expect(request.headers['X-antiCheatToken'], 'completed-by-user');
        return http.Response('{"code":200}', 200);
      }),
    );
    addTearDown(verified.close);
    expect(
      (await verified.call(NeteaseEndpoint.likeV1, {
        'id': 31,
        'crypto': 'api',
      }))['status'],
      200,
    );
  });

  test('maps timeouts, network failures, HTTP and parse errors without leaking credentials', () async {
    for (final (kind, status) in [
      ('timeout', 504),
      ('network', 503),
      ('bad json', 502),
      ('http', 401),
      ('business', 403),
      ('redirect', 302),
    ]) {
      final music = NeteaseMusic(
        offline: false,
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient((request) async {
          switch (kind) {
            case 'timeout':
              return Completer<http.Response>().future;
            case 'network':
              throw http.ClientException('fixture');
            case 'http':
              return http.Response('{"code":401}', 401);
            case 'business':
              return http.Response('{"code":403}', 200);
            case 'redirect':
              return http.Response(
                '',
                302,
                headers: {'location': 'https://example.com'},
              );
            default:
              return http.Response('not json', 200);
          }
        }),
      );
      addTearDown(music.close);
      expect(
        (await music.call(NeteaseEndpoint.api, {
          'uri': route,
          'crypto': 'api',
        }))['status'],
        status,
        reason: kind,
      );
    }
  });

  test('cookies expire, Max-Age overrides Expires, old responses cannot restore a logged-out session', () async {
    var now = time;
    final session = MusicSession(() => now)..restore({'a': 'old'});
    session.receive([
      'a=short; Max-Age=2; Expires=Thu, 01 Jan 1970 00:00:00 GMT',
      'foreign=bad; Domain=example.com',
      'b=keep; Domain=.music.163.com',
    ], session.generation);
    expect(session.cookies, {'a': 'short', 'b': 'keep'});
    now = time.add(const Duration(seconds: 2));
    expect(session.cookies, {'b': 'keep'});
    session.receive(['b=; Max-Age=0'], session.generation);
    expect(session.cookies, isEmpty);
    final entered = Completer<void>(), release = Completer<http.Response>();
    final music = NeteaseMusic(
      offline: false,
      httpClient: MockClient((request) {
        entered.complete();
        return release.future;
      }),
    );
    addTearDown(music.close);
    music.restoreSession({'MUSIC_U': 'old'});
    final pending = music.call(NeteaseEndpoint.logout, {'crypto': 'api'});
    await entered.future;
    music.restoreSession({'MUSIC_U': 'new'});
    release.complete(
      http.Response(
        '{"code":200}',
        200,
        headers: {'set-cookie': 'MUSIC_U=stale; Path=/'},
      ),
    );
    await pending;
    expect(music.sessionCookies, {'MUSIC_U': 'new'});
    music.clearSession();
    expect(music.sessionCookies, isEmpty);
  });

  test('XEAPI checks signed response, retries failed handshake, caches good exchange and reuses session', () async {
    var attempts = 0;
    final envelopes = <Map<String, String>>[];
    final music = NeteaseMusic(
      offline: false,
      random: Random(10),
      clock: () => time,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/bsr/sk/get')) {
          attempts++;
          final fields = request.bodyFields;
          expect(
            fields['signature'],
            protocol.signExchange(fields['timestamp']!, fields['nonce']!),
          );
          return http.Response(
            jsonEncode({
              'code': 200,
              'data': {
                'timestamp': '123',
                'signature': attempts == 1
                    ? 'incorrect'
                    : protocol.signExchange('123', fields['nonce']!),
                'encryptedData': samples['handshake'],
              },
            }),
            200,
          );
        }
        expect(request.url.path, '/xeapi/fixture');
        envelopes.add(request.bodyFields);
        return http.Response.bytes(
          hexBytes(samples['gzip']),
          200,
          headers: {'x-encr-ssid': 'sid', 'x-encr-sskey': '1234567890123456'},
        );
      }),
    );
    addTearDown(music.close);
    Future<Json> send() => music.call(NeteaseEndpoint.api, {
      'uri': route,
      'crypto': 'xeapi',
      'data': {'msg': 'test'},
    });
    expect((await send())['status'], 502);
    final exchanged = await Future.wait([
      music.call(NeteaseEndpoint.registerXeapikey),
      music.call(NeteaseEndpoint.registerXeapikey),
    ]);
    expect(exchanged.first['body']['version'], 7);
    expect(attempts, 2);
    expect((await send())['body'], decoded);
    expect((await send())['body'], decoded);
    expect(attempts, 2);
    expect(envelopes.first.keys, unorderedEquals(['C', 'S', 'R']));
    expect(envelopes.last['R'], isNot(envelopes.first['R']));
    music.clearSession();
    await send();
    expect(attempts, 3);
    expect(envelopes.last['R'], envelopes.first['R']);
  });

  test('NEAPI config rotation coalesces refreshes, retries once, and rejects corrupted packets', () async {
    var refreshes = 0, requests = 0, now = time;
    var corrupt = false, rotate = true;
    final key = Uint8List.fromList(List.generate(32, (index) => index));
    final transport = DirectTransport(
      MockClient((request) async {
        if (request.url.path.endsWith('/algorithm/record')) {
          refreshes++;
          expect(
            request.url.queryParameters['behavior'],
            refreshes == 1 ? 'open' : 'update',
          );
          return http.Response(
            jsonEncode({
              'code': 200,
              'data': {
                'circleTime': 1000,
                'version': refreshes,
                'file': base64Encode([refreshes]),
              },
            }),
            200,
          );
        }
        requests++;
        final keys = NeapiKeys(refreshes, key, key);
        expect(request.headers['X-ER'], '$refreshes');
        final sent = base64Decode(request.body);
        final box = crypto.SecretBox.fromConcatenation(
          [...sent.sublist(8, 20), ...sent.sublist(41)],
          nonceLength: 12,
          macLength: 16,
        );
        final packed = await crypto.Chacha20.poly1305Aead().decrypt(
          box,
          secretKey: crypto.SecretKey(key),
          aad: sent.sublist(21, 37),
        );
        expect(utf8.decode(ZstdDecoder().decodeBytes(packed)), 'id=42');
        final packet = await keys.seal('{"code":200}{"extra":true}', protocol);
        final bytes = base64Decode(packet);
        if (corrupt) bytes[bytes.length - 1] ^= 1;
        return http.Response(
          base64Encode(bytes),
          200,
          headers: {if (rotate) 'x-user-status': '777'},
        );
      }),
      () => now,
      Random(3),
      const Duration(seconds: 5),
      null,
      decodeConfig: (bytes) => NeapiKeys(bytes.single, key, key),
    );
    addTearDown(transport.close);
    await Future.wait([transport.refreshNeapi(), transport.refreshNeapi()]);
    expect(refreshes, 1);
    Future<Json> send() =>
        transport.request(route, {'id': 42}, {'crypto': 'neapi'});
    expect((await send())['body']['code'], 200);
    expect(requests, 2);
    expect(refreshes, 2);
    rotate = false;
    now = time.add(const Duration(seconds: 3));
    corrupt = true;
    await expectLater(
      send(),
      throwsA(
        isA<MusicFailure>().having((error) => error.status, 'status', 502),
      ),
    );
    expect(refreshes, 3);
  });

  test('configuration errors never fall back to plaintext for NEAPI', () async {
    for (final config in [
      null,
      {},
      {'file': 'not base64'},
      {'version': 7, 'circleTime': 1000, 'file': ''},
    ]) {
      final music = NeteaseMusic(
        offline: false,
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/gorilla/algorithm/record');
          return http.Response(jsonEncode({'code': 200, 'data': config}), 200);
        }),
      );
      addTearDown(music.close);
      if (config is Map && config['file'] == '') {
        expect(
          (await music.call(
            NeteaseEndpoint.registerNeapikey,
          ))['body']['updated'],
          false,
        );
      }
      expect(
        (await music.call(NeteaseEndpoint.api, {
          'uri': route,
          'crypto': 'neapi',
        }))['status'],
        502,
      );
    }
    for (final malformed in [
      Uint8List(3),
      Uint8List(68),
      Uint8List(70),
      Uint8List.fromList(List.filled(90, 255)),
    ]) {
      expect(() => NeapiKeys.decode(malformed), throwsFormatException);
    }
  });
}
