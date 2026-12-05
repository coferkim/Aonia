import 'dart:convert';
import 'dart:typed_data';

import '../api/netease.dart';
import '../studio/track.dart';
import 'catalog.dart';

typedef FeatureCall = Future<Json> Function(
  NeteaseEndpoint endpoint,
  Json parameters,
);

class FeatureFailure implements Exception {
  const FeatureFailure(this.message);
  final String message;
}

class FeatureReply {
  FeatureReply(this.envelope);
  final Json envelope;
  dynamic get body => envelope['body'];
  dynamic get data => body is Map ? body['data'] : null;
  Map? get _business {
    final outer = body;
    if (outer is! Map) return null;
    final nested = outer['body'];
    if (outer['status'] != null && nested is Map) return nested;
    if (outer['code'] == null && data is Map) return data as Map;
    return outer;
  }

  int? get code => int.tryParse('${_business?['code']}');
  bool get ok =>
      (envelope['status'] == 200 ||
          envelope['status'] == 302 && envelope['redirectUrl'] != null) &&
      (code == null || code == 200 || code == 201 || code == 803);
  String get message {
    final detail = _business?['message'] ?? _business?['msg'];
    if (detail is String && detail.isNotEmpty) return detail;
    return switch (code ?? envelope['status']) {
      301 || 401 => '请先登录网易云',
      403 => '此操作需要授权或验证',
      404 => '没有找到该资源',
      503 || 504 => '暂时无法连接网易云',
      final value => '请求未完成（$value）',
    };
  }

  void requireSuccess() {
    if (!ok) throw FeatureFailure(message);
  }

  static dynamic visible(dynamic value) {
    if (value is Map) {
      return {
        for (final entry in value.entries)
          if (!MusicFeature.secret('${entry.key}') &&
              !const {
                'qrimg',
                '__csrf',
                'sessionId',
                'set-cookie',
                'keyParams',
              }.contains(entry.key))
            '${entry.key}': visible(entry.value),
      };
    }
    if (value is List) return value.map(visible).toList();
    return value;
  }

  String get display =>
      const JsonEncoder.withIndent('  ').convert(visible(envelope));

  List<StudioTrack> tracks(NeteaseEndpoint endpoint) {
    if (body is! Map || !ok) return [];
    if (endpoint == NeteaseEndpoint.userCloud ||
        endpoint == NeteaseEndpoint.userCloudDetail) {
      final rows = data;
      if (rows is List) {
        return rows
            .map(StudioTrack.fromCloudUpload)
            .whereType<StudioTrack>()
            .toList();
      }
    }
    final candidates = <dynamic>[
      body['songs'],
      if (body['result'] is Map) body['result']['songs'],
      if (body['playlist'] is Map) body['playlist']['tracks'],
      if (data is Map) data['dailySongs'],
      if (endpoint == NeteaseEndpoint.topSong ||
          endpoint == NeteaseEndpoint.personalFm)
        data,
    ];
    for (final list in candidates.whereType<List>()) {
      final tracks = list
          .map(StudioTrack.fromCloud)
          .whereType<StudioTrack>()
          .toList();
      if (tracks.isNotEmpty) return tracks;
    }
    return [];
  }

  List<FeatureRow> rows(NeteaseEndpoint endpoint) {
    if (body is! Map || !ok) return [];
    final source = body as Map;
    List<FeatureRow> playlists(dynamic list) => list is! List
        ? []
        : [
            for (final item in list.whereType<Map>())
              if (item['id'] != null && item['name'] is String)
                FeatureRow(
                  item['name'],
                  '${item['trackCount'] ?? 0} 首',
                  NeteaseEndpoint.playlistTrackAll,
                  {'id': '${item['id']}'},
                  cloudImage(
                    [item['coverImgUrl'], item['picUrl']],
                    [item['coverImgId_str'], item['coverImgId']],
                  ),
                ),
          ];
    if (const {
      NeteaseEndpoint.toplist,
      NeteaseEndpoint.toplistDetail,
    }.contains(endpoint)) {
      return playlists(source['list']);
    }
    if (endpoint == NeteaseEndpoint.personalized) {
      return playlists(source['result']);
    }
    if (source['playlist'] is List) return playlists(source['playlist']);
    if (source['playlist'] is Map && source['playlist']['id'] != null) {
      return playlists([source['playlist']]);
    }
    final comments =
        source['comments'] ?? (data is Map ? data['comments'] : null);
    if (comments is List) {
      return [
        for (final item in comments.whereType<Map>())
          if (item['content'] is String)
            FeatureRow(
              item['content'],
              item['user'] is Map ? '${item['user']['nickname'] ?? ''}' : '',
            ),
      ];
    }
    for (final key in [
      'data',
      'result',
      'artists',
      'albums',
      'mvs',
      'videos',
      'events',
      'msgs',
      'programs',
      'djRadios',
      'list',
      'items',
      'records',
      'topics',
      'notices',
    ]) {
      final list = source[key];
      if (list is! List) continue;
      final rows = <FeatureRow>[];
      for (final item in list.whereType<Map>()) {
        final name =
            item['name'] ??
            item['title'] ??
            item['nickname'] ??
            item['songName'] ??
            item['content'];
        if (name is String) {
          rows.add(FeatureRow(name, '${item['id'] ?? item['songId'] ?? ''}'));
        }
      }
      if (rows.isNotEmpty) return rows;
    }
    return [];
  }
}

class FeatureRow {
  const FeatureRow(
    this.title,
    this.detail, [
    this.next,
    this.parameters = const {},
    this.cover,
  ]);
  final String title, detail;
  final NeteaseEndpoint? next;
  final String? cover;
  final Map<String, String> parameters;
}

enum QrPhase {
  waiting('等待扫码'),
  scanned('请在网易云确认'),
  authorized('已登录'),
  expired('二维码已过期');

  const QrPhase(this.label);
  final String label;
}

class AccountFlow {
  const AccountFlow(this.call);
  final FeatureCall call;
  Future<Json> _request(NeteaseEndpoint endpoint, Json args) => call(endpoint, {
    ...args,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  });
  Future<({String key, Uint8List image})> start() async {
    final issued = FeatureReply(await _request(NeteaseEndpoint.loginQrKey, {}))
      ..requireSuccess();
    final key = issued.data is Map ? issued.data['unikey'] : null;
    if (key is! String || key.isEmpty) throw const FeatureFailure('未能获取登录码');
    final generated = FeatureReply(
      await _request(NeteaseEndpoint.loginQrCreate, {
        'key': key,
        'qrimg': true,
      }),
    )..requireSuccess();
    final qr = generated.data is Map ? generated.data['qrimg'] : null;
    if (qr is! String || !qr.startsWith('data:image/png;base64,')) {
      throw const FeatureFailure('二维码无效');
    }
    return (key: key, image: base64Decode(qr.substring(qr.indexOf(',') + 1)));
  }

  Future<QrPhase> check(String key) async {
    final result = FeatureReply(
      await _request(NeteaseEndpoint.loginQrCheck, {'key': key}),
    );
    if (result.envelope['status'] != 200) throw FeatureFailure(result.message);
    return switch (result.code) {
      800 => QrPhase.expired,
      801 => QrPhase.waiting,
      802 => QrPhase.scanned,
      803 => QrPhase.authorized,
      _ => throw FeatureFailure(result.message),
    };
  }

  Future<void> sendCaptcha(String phone, {String countryCode = '86'}) async {
    final digits = phone.trim().replaceAll(RegExp(r'\s+'), '');
    final code = countryCode.trim().replaceFirst(RegExp(r'^\+'), '');
    final ct = code.isEmpty ? '86' : code;
    if (!RegExp(r'^\d{5,15}$').hasMatch(digits) ||
        (ct == '86' && digits.length != 11)) {
      throw const FeatureFailure('请输入正确的手机号');
    }
    FeatureReply(
      await _request(NeteaseEndpoint.captchaSent, {
        'phone': digits,
        'ctcode': ct,
      }),
    ).requireSuccess();
  }

  Future<void> loginWithCaptcha(
    String phone,
    String captcha, {
    String countryCode = '86',
  }) async {
    final digits = phone.trim().replaceAll(RegExp(r'\s+'), '');
    final sms = captcha.trim();
    final code = countryCode.trim().replaceFirst(RegExp(r'^\+'), '');
    final ct = code.isEmpty ? '86' : code;
    if (!RegExp(r'^\d{5,15}$').hasMatch(digits) ||
        (ct == '86' && digits.length != 11)) {
      throw const FeatureFailure('请输入正确的手机号');
    }
    if (!RegExp(r'^\d{4,8}$').hasMatch(sms)) {
      throw const FeatureFailure('请输入正确的短信验证码');
    }
    FeatureReply(
      await _request(NeteaseEndpoint.loginCellphone, {
        'phone': digits,
        'countrycode': ct,
        'captcha': sms,
      }),
    ).requireSuccess();
  }
}
