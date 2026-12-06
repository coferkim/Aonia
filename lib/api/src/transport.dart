import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'module_context.dart';
import 'neapi.dart';
import 'protocol.dart';
import 'session.dart';
import 'wire.dart';

const _webHost = 'music.163.com';
const _apiHost = 'interface.music.163.com';
const _eapiHost = 'interfacepc.music.163.com';
const _xeapiHost = 'interface3.music.163.com';
const _androidAgent =
    'NeteaseMusic/9.5.61.260802021928(9005061);Dalvik/2.1.0 (Linux; U; Android 12; HBN-AL00 Build/cd737a2.0)';
const _webAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const _iphoneAgent = 'NeteaseMusic 9.0.90/5038 (iPhone; iOS 16.2; zh_CN)';
const _businessCodes = {201, 302, 400, 502, 800, 801, 802, 803};

class MusicFailure implements Exception {
  const MusicFailure(this.status, this.message, [this.body]);
  final int status;
  final String message;
  final dynamic body;
  Json get result =>
      answer(body ?? {'code': status, 'message': message}, status: status);
  @override
  String toString() => 'MusicFailure($status): $message';
}

class DirectTransport {
  DirectTransport(
    this.client,
    this.now,
    Random random,
    this.timeout,
    this.verification, {
    this.decodeConfig = NeapiKeys.decode,
  }) : protocol = MusicProtocol(random),
       _random = random,
       session = MusicSession(now);
  final http.Client client;
  final DateTime Function() now;
  final Random _random;
  final MusicProtocol protocol;
  final Duration timeout;
  final VerificationProvider? verification;
  final NeapiKeys Function(Uint8List) decodeConfig;
  final MusicSession session;
  late final String device = hexText(protocol.bytes(26)).toUpperCase();
  late final String _nuid = hexText(protocol.bytes(32));
  Future<Json>? _keyExchange;
  NeapiKeys? _neapiKeys;
  Future<Json>? _neapiRefresh;
  int _refreshAt = 0;
  String _neapiStatus = '';
  String _sessionId = '', _sessionKey = '';
  bool _closed = false;

  void clear() {
    session.clear();
    _sessionId = _sessionKey = _neapiStatus = '';
    _keyExchange = null;
  }

  void close() {
    _closed = true;
    clear();
    client.close();
  }

  static bool allowedResource(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443) &&
      const [
        'music.163.com',
        'music.126.net',
        '127.net',
        '163yun.com',
      ].any((domain) => uri.host == domain || uri.host.endsWith('.$domain'));

  Future<http.Response> _send(
    String method,
    Uri uri,
    Map<String, String> headers,
    List<int>? bytes,
  ) async {
    if (_closed) throw StateError('客户端已关闭');
    if (!allowedResource(uri)) throw const MusicFailure(400, '无效的网易云资源地址');
    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: abort.future,
    )..followRedirects = false;
    request.headers.addAll(headers);
    if (bytes != null) request.bodyBytes = bytes;
    try {
      return await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            timeout,
            onTimeout: () {
              abort.complete();
              throw const MusicFailure(504, '网易云请求超时');
            },
          );
    } on http.ClientException {
      throw const MusicFailure(503, '无法连接网易云');
    }
  }

  Future<ResourceReply> resource(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? bytes,
  }) async {
    final response = await _send(method, uri, headers, bytes);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MusicFailure(response.statusCode, '资源请求失败');
    }
    return ResourceReply(
      response.statusCode,
      response.bodyBytes,
      response.headers,
    );
  }

  Future<Json> _fetchKey(Json query) async {
    final nonce = List.generate(16, (_) => _random.nextInt(10)).join();
    final timestamp = '${now().millisecondsSinceEpoch}';
    final deviceId = '${query['deviceId'] ?? device}';
    final response = await resource(
      'POST',
      Uri.https(_apiHost, '/api/bsr/sk/get'),
      headers: {
        'User-Agent': _androidAgent,
        'Cookie': 'deviceId=${Uri.encodeComponent(deviceId)}',
        'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8',
      },
      bytes: utf8.encode(
        formBody({
          'appVersion': '9.5.61',
          'currentKeyVersion': query['currentKeyVersion'] ?? '',
          'deviceId': deviceId,
          'nonce': nonce,
          'os': 'android',
          'requestType': 'active',
          'signature': protocol.signExchange(timestamp, nonce),
          't1': '',
          't2': '',
          'timestamp': timestamp,
          'uid': '',
        }),
      ),
    );
    try {
      final body = asFields(jsonDecode(utf8.decode(response.bytes)));
      final data = asFields(body['data']);
      if (body['code'] != 200 ||
          data['signature'] !=
              protocol.signExchange('${data['timestamp']}', nonce) ||
          data['encryptedData'] is! String) {
        throw const MusicFailure(502, '网易云密钥握手校验失败');
      }
      final key = protocol.openExchange(data['encryptedData']);
      if (key['sk'] is! String ||
          (key['sk'] as String).isEmpty ||
          key['publicKey'] is! String ||
          base64Decode(key['publicKey']).length != 32) {
        throw const MusicFailure(502, '网易云密钥无效');
      }
      return {...key, 'deviceId': deviceId};
    } on MusicFailure {
      rethrow;
    } catch (_) {
      throw const MusicFailure(502, '网易云密钥无效');
    }
  }

  Future<Json> exchange([Json query = const {}]) async {
    final pending = query.isEmpty
        ? (_keyExchange ??= _fetchKey(query))
        : _fetchKey(query);
    try {
      return await pending;
    } catch (_) {
      if (identical(pending, _keyExchange)) _keyExchange = null;
      rethrow;
    }
  }

  Future<Json> refreshNeapi([Json query = const {}]) async {
    final pending = _neapiRefresh ??= _loadNeapi(query);
    try {
      return await pending;
    } finally {
      if (identical(pending, _neapiRefresh)) _neapiRefresh = null;
    }
  }

  Future<Json> _loadNeapi(Json query) async {
    final result = await resource(
      'GET',
      Uri.https(_apiHost, '/api/gorilla/algorithm/record', {
        'version': '${query['version'] ?? _neapiKeys?.version ?? 0}',
        'behavior': query['behavior'] == 'update' || _neapiKeys != null
            ? 'update'
            : 'open',
      }),
      headers: {'User-Agent': _androidAgent},
    );
    try {
      final body = asFields(jsonDecode(utf8.decode(result.bytes))),
          config = asFields(body['data']);
      if (body['code'] != 200 || config.isEmpty) {
        throw const MusicFailure(502, '网易云协议配置不可用');
      }
      final encoded = config['file'];
      final updated = encoded is String && encoded.isNotEmpty;
      if (updated) _neapiKeys = decodeConfig(base64Decode(encoded));
      _refreshAt =
          now().millisecondsSinceEpoch +
          (int.tryParse('${config['circleTime']}') ?? 300000).clamp(
            1000,
            86400000,
          );
      return {
        'version': updated ? _neapiKeys!.version : config['version'],
        'updated': updated,
        'circleTime': config['circleTime'],
        'keyOffsets': updated ? _neapiKeys!.offsets : <String, int>{},
      };
    } on MusicFailure {
      rethrow;
    } catch (_) {
      throw const MusicFailure(502, '网易云协议配置校验失败');
    }
  }

  Future<Json> request(String path, dynamic input, Json options) =>
      _request(path, input, options, retry: true);

  Future<Json> _request(
    String path,
    dynamic input,
    Json options, {
    required bool retry,
  }) async {
    final route = Uri.tryParse(path);
    if (route == null ||
        route.hasScheme ||
        route.hasAuthority ||
        route.hasFragment ||
        !route.path.startsWith('/api/') ||
        route.pathSegments.any(
          (segment) => segment == '.' || segment == '..',
        )) {
      throw const MusicFailure(400, '无效的网易云接口路径');
    }
    final generation = session.generation;
    final mode = truth(options['crypto']) ? options['crypto'] : 'eapi';
    final supplied = {...session.cookies, ...parseCookies(options['cookie'])};
    final time = now().millisecondsSinceEpoch;
    final deviceId = supplied['deviceId'] ?? device;
    final csrf = supplied['__csrf'] ?? '';
    final os = supplied['os'] ?? 'pc';
    final cookie = <String, dynamic>{
      '__remember_me': 'true',
      'ntes_kaola_ad': '1',
      '_ntes_nuid': _nuid,
      '_ntes_nnid': '$_nuid,$time',
      'WEVNSM': '1.0.0',
      'os': os,
      'osver': os == 'android'
          ? '16'
          : 'Microsoft-Windows-10-Professional-build-19045-64bit',
      'channel': os == 'android' ? 'xiaomi' : 'netease',
      'appver': os == 'android' ? '9.5.61' : '3.1.17.204416',
      'deviceId': deviceId,
      ...supplied,
    };
    if (input is! Map && (mode != 'weapi' || input is! String)) {
      throw const MusicFailure(400, '无效的请求数据');
    }
    final fields = asFields(input);
    final encryptedResponse =
        optionBool(options['e_r'] ?? fields['e_r'] ?? false) == true;
    final data = <String, dynamic>{...fields, 'e_r': encryptedResponse};
    final headers = <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8',
      if (options['uploadToken'] is String)
        'x-nos-token': options['uploadToken'],
    };
    final tokenVersion = options['checkToken'];
    if (tokenVersion == 'v2' || tokenVersion == 'v3') {
      final token = await verification?.call(tokenVersion as String);
      if (token == null || token.isEmpty) {
        throw const MusicFailure(403, '此操作需要完成网易云安全验证');
      }
      headers['X-antiCheatToken'] = token;
    }
    String host, actualPath;
    Json payload = {};
    String? rawBody;
    NeapiKeys? packetKeys;
    final meta = <String, dynamic>{
      for (final key in ['osver', 'deviceId', 'os', 'appver']) key: cookie[key],
      'versioncode': cookie['versioncode'] ?? '140',
      'mobilename': cookie['mobilename'] ?? '',
      'buildver': cookie['buildver'] ?? '${time ~/ 1000}',
      'resolution': cookie['resolution'] ?? '1920x1080',
      '__csrf': csrf,
      'channel': cookie['channel'],
      'requestId':
          '${time}_${_random.nextInt(1000).toString().padLeft(4, '0')}',
      for (final key in ['MUSIC_U', 'MUSIC_A', 'NMTID'])
        if (cookie.containsKey(key)) key: cookie[key],
      if (headers.containsKey('X-antiCheatToken'))
        'X-antiCheatToken': headers['X-antiCheatToken'],
    };
    Json sentCookie = cookie;
    switch (mode) {
      case 'api':
      case 'eapi':
        host = mode == 'api' ? _apiHost : _eapiHost;
        actualPath = mode == 'api'
            ? route.path
            : '/eapi/${route.path.substring(5)}';
        sentCookie = meta;
        headers['User-Agent'] = os == 'osx' ? _webAgent : _iphoneAgent;
        payload = mode == 'api'
            ? data
            : protocol.eapi(path, {...data, 'header': meta});
      case 'weapi':
        host = _webHost;
        actualPath = '/weapi/${route.path.substring(5)}';
        headers.addAll({
          'Referer': 'https://$_webHost',
          'User-Agent': _webAgent,
        });
        payload = protocol.weapi(
          input is String ? input : {...data, 'csrf_token': csrf},
        );
      case 'linuxapi':
        host = _webHost;
        actualPath = '/api/linux/forward';
        headers['User-Agent'] = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 NeteaseMusicDesktop/1.2.1.0428';
        payload = protocol.linuxapi({
          'method': 'POST',
          'url': 'https://$_webHost$path',
          'params': data,
        });
      case 'xeapi':
        host = _xeapiHost;
        actualPath = '/xeapi/${route.path.substring(5)}';
        final key = await exchange();
        sentCookie = {
          ...cookie,
          'os': 'android',
          'osver': os == 'android' ? cookie['osver'] : '16',
          'appver': os == 'android' ? cookie['appver'] : '9.1.65',
          'buildver': meta['buildver'],
          'sDeviceId': cookie['sDeviceId'] ?? deviceId,
        };
        headers.addAll({
          'User-Agent': _androidAgent,
          'X-Client-Enc-State': 'ENCRYPTED',
          'x-aeapi': 'true',
          for (final key in [
            'deviceId',
            'os',
            'osver',
            'appver',
            'sDeviceId',
            'buildver',
          ])
            'x-${key.toLowerCase()}': '${sentCookie[key]}',
          if (cookie['MUSIC_U'] != null) 'x-music-u': '${cookie['MUSIC_U']}',
        });
        payload = await protocol.xeapi(
          path,
          data,
          key,
          sessionId: _sessionId,
          sessionKey: _sessionKey,
        );
      case 'neapi':
        if (_neapiKeys == null || time >= _refreshAt) await refreshNeapi();
        packetKeys = _neapiKeys;
        if (packetKeys == null) throw const MusicFailure(502, '缺少网易云协议配置');
        host = _xeapiHost;
        actualPath = '/neapi/${route.path.substring(5)}';
        sentCookie = meta;
        headers.addAll({
          'User-Agent': _androidAgent,
          'X-ER': '${packetKeys.version}',
          if (_neapiStatus.isNotEmpty) 'X-USER-STATUS': _neapiStatus,
        });
        rawBody = await packetKeys.seal(
          formBody({...data}..remove('e_r')),
          protocol,
        );
      default:
        throw const MusicFailure(422, '不支持的请求协议');
    }
    if (options['host'] == 'clientlog.music.163.com') {
      host = 'clientlog.music.163.com';
    }
    headers['Cookie'] = sentCookie.entries
        .map(
          (entry) =>
              '${Uri.encodeComponent(entry.key)}=${Uri.encodeComponent(wireString(entry.value))}',
        )
        .join('; ');
    final uri = Uri.https(
      host,
      actualPath,
    ).replace(query: route.hasQuery ? route.query : null);
    final response = await _send(
      'POST',
      uri,
      headers,
      utf8.encode(rawBody ?? formBody(payload)),
    );
    if (response.statusCode >= 300 && response.statusCode < 400) {
      throw MusicFailure(response.statusCode, '网易云接口返回了重定向，未跟随');
    }
    final setCookies =
        response.headersSplitValues['set-cookie'] ?? const <String>[];
    session.receive(setCookies, generation);
    if (packetKeys != null && generation == session.generation) {
      _neapiStatus = response.headers['x-user-status'] ?? '';
      if (retry && const {'777', '999'}.contains(_neapiStatus)) {
        await refreshNeapi({
          'version': packetKeys.version,
          'behavior': 'update',
        });
        return _request(path, input, options, retry: false);
      }
    }
    if (mode == 'xeapi' &&
        generation == session.generation &&
        response.headers['x-encr-ssid']?.isNotEmpty == true &&
        const {16, 24, 32}.contains(
          utf8.encode(response.headers['x-encr-sskey'] ?? '').length,
        )) {
      _sessionId = response.headers['x-encr-ssid']!;
      _sessionKey = response.headers['x-encr-sskey']!;
    }
    dynamic body;
    try {
      body = packetKeys != null
          ? await packetKeys.open(utf8.decode(response.bodyBytes))
          : mode == 'xeapi' ||
                encryptedResponse && (mode == 'eapi' || mode == 'weapi')
          ? protocol.decodeResponse(response.bodyBytes)
          : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw MusicFailure(
        response.statusCode >= 400 ? response.statusCode : 502,
        '网易云返回了无法解析的响应',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MusicFailure(response.statusCode, '网易云请求失败', body);
    }
    final code = int.tryParse('${field(body, 'code')}') ?? 200;
    if (body is Map &&
        body.containsKey('code') &&
        int.tryParse('${body['code']}') != null) {
      body['code'] = code;
    }
    if (code != 200 && !_businessCodes.contains(code)) {
      throw MusicFailure(
        code >= 400 && code < 600 ? code : 400,
        '网易云业务请求失败',
        body,
      );
    }
    return answer(body, cookies: setCookies);
  }
}
