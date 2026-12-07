import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../library/local_music_library.dart';
import 'netease_endpoint.dart';
import 'offline_catalog.dart';
import 'src/flows.dart';
import 'src/local_routes.dart';
import 'src/module_context.dart';
import 'src/modules.dart';
import 'src/transport.dart';
import 'src/wire.dart';

export 'netease_endpoint.dart';
export '../library/local_music_library.dart';
export 'offline_catalog.dart';
export 'src/module_context.dart'
    show RequestSender, ResourceReply, ResourceSender, VerificationProvider;
export 'src/transport.dart' show MusicFailure;
export 'src/uploads.dart' show MusicUpload;
export 'src/wire.dart' show Json, upstreamCommit, upstreamVersion;

part 'operations.g.dart';

class NeteaseMusic {
  NeteaseMusic.local(
    Directory directory, {
    bool offline = true,
    http.Client? httpClient,
    VerificationProvider? verification,
  }) : this(
         offline: offline,
         library: LocalMusicLibrary(directory),
         catalog: OfflineCatalog(
           Directory.fromUri(directory.absolute.uri.resolve('catalog/')),
         ),
         httpClient: httpClient,
         verification: verification,
       );

  NeteaseMusic({
    this.offline = true,
    this.library,
    this.catalog,
    http.Client? httpClient,
    DateTime Function()? clock,
    Random? random,
    Duration timeout = const Duration(seconds: 15),
    VerificationProvider? verification,
    RequestSender? sender,
    ResourceSender? resource,
  }) {
    final now = clock ?? DateTime.now;
    final entropy = random ?? Random.secure();
    _transport = DirectTransport(
      httpClient ?? http.Client(),
      now,
      entropy,
      timeout,
      verification,
    );
    _context = ModuleContext(
      sender: sender ?? _transport.request,
      resource: resource ?? _transport.resource,
      now: now,
      random: entropy,
      verification: verification,
    )..invoke = call;
    _handlers = {...generatedModules, ...flowModules(_transport)};
  }
  late final DirectTransport _transport;
  late final ModuleContext _context;
  late final Map<NeteaseEndpoint, ModuleHandler> _handlers;
  bool _closed = false;
  final bool offline;
  final LocalMusicLibrary? library;
  final OfflineCatalog? catalog;
  late final operations = NeteaseOperations._(this);
  static const _localOnly = {
    NeteaseEndpoint.innerVersion,
    NeteaseEndpoint.loginQrCreate,
    NeteaseEndpoint.eapiDecrypt,
    NeteaseEndpoint.decrypt,
  };

  Set<NeteaseEndpoint> get supportedEndpoints =>
      Set.unmodifiable(_handlers.keys);
  Map<String, String> get sessionCookies =>
      Map.unmodifiable(_transport.session.cookies);
  Future<void> Function(Json)? persistSession;
  int get sessionGeneration => _transport.session.generation;
  Json get sessionSnapshot => _transport.session.snapshot;
  void restoreSnapshot(Json snapshot) {
    _transport.clear();
    _transport.session.restoreSnapshot(snapshot);
  }

  void restoreSession(Map<String, String> cookies) {
    _transport.clear();
    _transport.session.restore(cookies);
  }

  void clearSession() => _transport.clear();

  Future<Json> callRoute(String moduleOrPath, [Json parameters = const {}]) {
    final endpoint = NeteaseEndpoint.resolve(moduleOrPath);
    if (endpoint == null) return Future.value(failure(404, '未知的网易云功能'));
    return call(endpoint, parameters);
  }

  Future<Json> call(
    NeteaseEndpoint endpoint, [
    Json parameters = const {},
  ]) async {
    if (_closed) throw StateError('客户端已关闭');
    final canCache =
        catalog != null &&
        !sessionCookies.keys.any(OfflineCatalog.isCredential) &&
        catalog!.accepts(endpoint, parameters);
    if (targetsLocalMedia(endpoint, parameters)) {
      if (library == null) return failure(404, '本地曲库未打开');
      return await readLibrary(library!, endpoint, parameters) ??
          failure(400, '请分别请求本地和在线曲目');
    }
    if (offline && !_localOnly.contains(endpoint)) {
      Json? local;
      if (library != null) {
        local = await readLibrary(library!, endpoint, parameters);
        if (local != null &&
            field(field(local['body'], 'result'), 'songCount') != 0) {
          return local;
        }
      }
      if (canCache) {
        final hit = await catalog!.read(endpoint, parameters);
        if (hit != null) return hit;
      }
      return local ?? failure(503, '离线模式下没有可用的本地数据');
    }
    final handler = _handlers[endpoint];
    if (handler == null) throw UnsupportedError('尚未移植 ${endpoint.module}');
    final generation = _transport.session.generation;
    final query = {...parameters};
    query['cookie'] = {
      ...sessionCookies,
      ...parseCookies(parameters['cookie']),
    };
    try {
      final response = await handler(_context, query);
      if (endpoint == NeteaseEndpoint.logout &&
          generation == _transport.session.generation &&
          field(response['body'], 'code') == 200) {
        clearSession();
      }
      final cleaned = asFields(cleanValue(response));
      if (canCache &&
          generation == _transport.session.generation &&
          !sessionCookies.keys.any(OfflineCatalog.isCredential)) {
        await catalog!.write(endpoint, parameters, cleaned, _context.now());
      }
      return cleaned;
    } on MusicFailure catch (error) {
      return error.result;
    } on FormatException {
      return failure(400, '参数或响应格式无效');
    } finally {
      if (!_closed && persistSession != null) {
        await persistSession!(sessionSnapshot);
      }
    }
  }

  Future<Json> searchSongs(String keywords, {int limit = 30, int offset = 0}) =>
      call(NeteaseEndpoint.cloudsearch, {
        'keywords': keywords.trim(),
        'type': 1,
        'limit': limit,
        'offset': offset,
      });
  Future<Json> playlistTracks(String id, {int limit = 100, int offset = 0}) =>
      call(NeteaseEndpoint.playlistTrackAll, {
        'id': id,
        'limit': limit,
        'offset': offset,
      });
  Future<Json> playbackUrl(
    String id, {
    String level = 'standard',
    String immerseType = 'c51',
  }) => call(NeteaseEndpoint.songUrlV1, {
    'id': id,
    'level': level,
    if (level == 'sky') 'immerseType': immerseType,
  });
  Future<Json> lyrics(String id) => call(NeteaseEndpoint.lyric, {'id': id});
  void close() {
    if (_closed) return;
    _closed = true;
    _transport.close();
  }
}
