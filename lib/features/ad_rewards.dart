import 'dart:convert';

import '../api/netease.dart';
import 'service.dart';

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map) {
    return {for (final entry in value.entries) '${entry.key}': entry.value};
  }
  if (value is String && value.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) {
        return {
          for (final entry in decoded.entries) '${entry.key}': entry.value,
        };
      }
    } on FormatException {
      return const {};
    }
  }
  return const {};
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String _asString(dynamic value) => value is String ? value.trim() : '';

String? _httpUrl(dynamic value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return trimmed;
}

String? _safeNeteaseVerifyUrl(dynamic value) {
  final raw = _httpUrl(value);
  if (raw == null) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https') return null;
  final host = uri.host.toLowerCase();
  const allowed = [
    'music.163.com',
    '163.com',
    '126.net',
    '127.net',
    '163yun.com',
  ];
  if (allowed.any((domain) => host == domain || host.endsWith('.$domain'))) {
    return raw;
  }
  return null;
}

int? _sourceFromActionUrl(String url) {
  final queryStart = url.indexOf('?');
  if (queryStart < 0 || queryStart + 1 >= url.length) return null;
  for (final pair in url.substring(queryStart + 1).split('&')) {
    final parts = pair.split('=');
    if (parts.length == 2 && parts[0] == 'source') {
      final parsed = int.tryParse(parts[1]);
      if (parsed != null && parsed > 0) return parsed;
    }
  }
  return null;
}

class AdSecurityChallenge {
  const AdSecurityChallenge({
    required this.message,
    this.verifyUrl,
    this.verifyId,
    this.verifyType,
    this.verifyToken,
    this.eventId,
    this.sign,
    this.code,
  });

  final String message;
  final String? verifyUrl;
  final String? verifyId;
  final String? verifyType;
  final String? verifyToken;
  final String? eventId;
  final String? sign;
  final int? code;

  bool get canRequestQr =>
      verifyId != null &&
      verifyId!.isNotEmpty &&
      verifyType != null &&
      verifyType!.isNotEmpty &&
      verifyToken != null &&
      verifyToken!.isNotEmpty;

  bool get hasInteractiveTarget =>
      (verifyUrl != null && verifyUrl!.isNotEmpty) || canRequestQr;

  static AdSecurityChallenge? parse(FeatureReply reply) {
    final body = _asMap(reply.body);
    final data = _asMap(body['data']);
    final nested = _asMap(body['body']);
    final nestedData = _asMap(nested['data']);
    final trp = _asMap(body['trp'] ?? data['trp']);
    final layers = [
      body,
      data,
      nested,
      nestedData,
      trp,
    ].where((layer) => layer.isNotEmpty).toList(growable: false);

    String pick(List<String> keys) {
      for (final layer in layers) {
        for (final key in keys) {
          final v = layer[key];
          if (v is String && v.trim().isNotEmpty) return v.trim();
          if (v is num) return '$v';
        }
      }
      return '';
    }

    String? pickUrl() {
      for (final layer in layers) {
        for (final key in const [
          'verifyUrl',
          'captchaUrl',
          'blockUrl',
          'redirectUrl',
          'url',
          'qrurl',
        ]) {
          final url = _safeNeteaseVerifyUrl(layer[key]);
          if (url != null) return url;
        }
      }
      return null;
    }

    Map<String, dynamic> params = const {};
    for (final layer in layers) {
      final raw = _asMap(layer['params']);
      if (raw.isNotEmpty) {
        params = raw;
        break;
      }
    }

    final verifyUrl = pickUrl();
    final verifyId = pick(const ['verifyId', 'verifyConfigId', 'vid']);
    final verifyType = pick(const ['verifyType', 'type']);
    final verifyToken = pick(const ['verifyToken', 'token']);
    final eventId =
        _asString(params['event_id']).isNotEmpty
            ? _asString(params['event_id'])
            : pick(const ['event_id', 'evid']);
    final sign =
        _asString(params['sign']).isNotEmpty
            ? _asString(params['sign'])
            : pick(const ['sign']);

    final code = reply.code;
    final detail = pick(const ['blockText', 'message', 'msg']);
    final looksLikeVerification =
        verifyUrl != null ||
        (verifyId.isNotEmpty && verifyToken.isNotEmpty) ||
        code == -462 ||
        code == -460 ||
        detail.contains('安全验证') ||
        detail.contains('验证码') ||
        detail.contains('人机验证') ||
        detail.contains('风险校验');

    if (!looksLikeVerification) return null;

    return AdSecurityChallenge(
      message: detail.isNotEmpty ? detail : '网易云要求完成安全验证，请在弹窗中完成验证后重试',
      verifyUrl: verifyUrl,
      verifyId: verifyId.isEmpty ? null : verifyId,
      verifyType: verifyType.isEmpty ? null : verifyType,
      verifyToken: verifyToken.isEmpty ? null : verifyToken,
      eventId: eventId.isEmpty ? null : eventId,
      sign: sign.isEmpty ? null : sign,
      code: code,
    );
  }
}

class AdSecurityChallengeFailure extends FeatureFailure {
  AdSecurityChallengeFailure(this.challenge) : super(challenge.message);
  final AdSecurityChallenge challenge;
}

class AdListeningStatus {
  const AdListeningStatus({
    this.remaining = Duration.zero,
    this.rewardStep = const Duration(minutes: 30),
    this.remainingCount,
    this.summary,
    this.upperLimit = false,
    this.source,
    this.raw = const {},
  });

  final Duration remaining;
  final Duration rewardStep;
  final int? remainingCount;
  final String? summary;
  final bool upperLimit;
  final int? source;
  final Map<String, dynamic> raw;

  String get remainingLabel {
    if (remaining <= Duration.zero) return '暂未领取';
    final minutes = remaining.inMinutes;
    if (minutes < 1) return '剩余不足 1 分钟';
    if (minutes < 60) return '剩余 $minutes 分钟';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '剩余 $hours 小时' : '剩余 $hours 小时 $rem 分钟';
  }

  static AdListeningStatus parse(Map<String, dynamic> body, [DateTime? now]) {
    final clock = now ?? DateTime.now();
    final data = _asMap(body['data']);
    final cardContent = _asMap(data['cardContent'] ?? body['cardContent']);
    final trackExt = _asMap(
      data['rightsTrackExtJson'] ?? body['rightsTrackExtJson'],
    );
    final layers = <Map<String, dynamic>>[
      body,
      data,
      cardContent,
      trackExt,
      for (final key in const [
        'freeListenInfo',
        'rightsInfo',
        'generalRightsInfo',
        'freeListenRights',
        'adRights',
        'tabExtendInfo',
        'extInfo',
      ]) ...[
        _asMap(body[key]),
        _asMap(data[key]),
      ],
    ].where((layer) => layer.isNotEmpty).toList(growable: false);

    Duration remaining = Duration.zero;
    // Prefer exact expiration timestamp when provided.
    for (final layer in layers) {
      for (final key in const [
        'rightsEndTime',
        'freeListenExpireTime',
        'rightsExpireTime',
        'expireTime',
        'endTime',
      ]) {
        final expire = _asInt(layer[key]);
        if (expire != null && expire > clock.millisecondsSinceEpoch) {
          remaining = Duration(
            milliseconds: expire - clock.millisecondsSinceEpoch,
          );
          break;
        }
      }
      if (remaining > Duration.zero) break;
    }
    if (remaining <= Duration.zero) {
      for (final layer in layers) {
        final msValue = _asInt(layer['rightsRemainingTime']);
        if (msValue != null && msValue > 0) {
          remaining = Duration(milliseconds: msValue);
          break;
        }
        for (final key in const [
          'freeListenRemainTime',
          'freeListenLeftTime',
          'remainTime',
          'leftTime',
          'remainDuration',
          'remainingTime',
        ]) {
          final rawValue = _asInt(layer[key]);
          if (rawValue != null && rawValue > 0) {
            remaining = rawValue > 86400
                ? Duration(milliseconds: rawValue)
                : Duration(seconds: rawValue);
            break;
          }
        }
        if (remaining > Duration.zero) break;
      }
    }

    Duration rewardStep = const Duration(minutes: 30);
    final cardAmount = _asInt(cardContent['amount']);
    if (cardAmount != null && cardAmount > 0) {
      final unit = _asString(cardContent['unit']);
      rewardStep = unit.contains('小时')
          ? Duration(hours: cardAmount)
          : Duration(minutes: cardAmount);
    } else {
      for (final layer in layers) {
        for (final key in const [
          'rightsGainDuration',
          'gainDuration',
          'rewardDuration',
          'singleDuration',
        ]) {
          final value = _asInt(layer[key]);
          if (value != null && value > 0) {
            rewardStep = value <= 180
                ? Duration(minutes: value)
                : value <= 86400
                ? Duration(seconds: value)
                : Duration(milliseconds: value);
            break;
          }
        }
      }
    }

    int? remainingCount;
    for (final layer in layers) {
      for (final key in const [
        'todayRemainCount',
        'remainCount',
        'leftCount',
        'remainingCount',
      ]) {
        final value = _asInt(layer[key]);
        if (value != null && value >= 0) {
          remainingCount = value;
          break;
        }
      }
      if (remainingCount != null) break;
    }

    String? summary;
    for (final layer in layers) {
      for (final key in const [
        'cardTopRightDesc',
        'rightsDesc',
        'subTitle',
        'subtitle',
        'tip',
        'desc',
      ]) {
        final text = _asString(layer[key]);
        if (text.isNotEmpty) {
          summary = text;
          break;
        }
      }
      if (summary != null) break;
    }

    final upperLimit = data['rightsUpperLimit'] == true ||
        body['rightsUpperLimit'] == true;

    int? source = _asInt(trackExt['source']);
    source ??= _sourceFromActionUrl(_asString(data['actionUrl']));
    source ??= _sourceFromActionUrl(_asString(cardContent['actionUrl']));

    return AdListeningStatus(
      remaining: remaining,
      rewardStep: rewardStep,
      remainingCount: remainingCount,
      summary: summary,
      upperLimit: upperLimit,
      source: source,
      raw: data.isNotEmpty ? data : body,
    );
  }
}

class AdOffer {
  const AdOffer({
    required this.reqUid,
    required this.contextInfo,
    required this.title,
    required this.subtitle,
    this.imageUrl,
    this.viewSeconds = 15,
    this.extraClaimFields = const {},
  });

  final String reqUid;
  final dynamic contextInfo;
  final String title, subtitle;
  final String? imageUrl;
  final int viewSeconds;
  final Map<String, dynamic> extraClaimFields;

  static AdOffer? parse(
    Map<String, dynamic> body, {
    AdListeningStatus? status,
  }) {
    final adsRaw = body['ads'] ?? _asMap(body['data'])['ads'];
    final candidates = <Map<String, dynamic>>[];
    void collect(dynamic value) {
      if (value is List) {
        for (final item in value) {
          final map = _asMap(item);
          if (map.isNotEmpty) candidates.add(map);
        }
      } else {
        final map = _asMap(value);
        if (map.isNotEmpty) candidates.add(map);
      }
    }

    if (adsRaw is Map && adsRaw.isNotEmpty) {
      for (final entry in adsRaw.values) {
        collect(entry);
      }
    } else if (adsRaw is List && adsRaw.isNotEmpty) {
      collect(adsRaw);
    }
    if (candidates.isEmpty) return null;

    final extra = _asMap(body['extra']);
    for (final ad in candidates) {
      final offer = _parseSingle(ad, extra, status: status);
      if (offer != null) return offer;
    }
    return null;
  }

  static bool _isTrackingBlob(String value) => value.startsWith('adx_req=');

  static AdOffer? _parseSingle(
    Map<String, dynamic> ad,
    Map<String, dynamic> extra, {
    AdListeningStatus? status,
  }) {
    final adExtMap = _asMap(ad['adExtMap']);
    final adLogId = _asMap(ad['adLogId']);
    final extJson = _asMap(ad['extJson']);
    final extContext = _asMap(extJson['contextInfo']);
    final listeningRights = _asMap(ad['listeningRightsInfo']);
    final generalRights = _asMap(ad['generalRightsInfo']);
    final sponsor = _asMap(ad['adSponsor']);
    final subAction = _asMap(ad['subActionInfo']);
    final adMaterial = _asMap(
      ad['adMaterial'] ?? ad['material'] ?? ad['creative'] ?? ad['adInfo'],
    );

    // Prioritize contextInfo.req_id (32-char UUID) over long adx_req= blobs.
    String reqUid = '';
    for (final candidate in [
      _asString(extContext['req_id']),
      _asString(extContext['reqId']),
      _asString(extra['reqId']),
      _asString(adExtMap['req_id']),
      _asString(adExtMap['reqId']),
      _asString(adExtMap['reqUid']),
      _asString(adLogId['requestId']),
      _asString(ad['reqUid']),
      _asString(extJson['reqUid']),
      _asString(ad['reqId']),
    ]) {
      if (candidate.isNotEmpty && !_isTrackingBlob(candidate)) {
        reqUid = candidate;
        break;
      }
    }
    if (reqUid.isEmpty) {
      reqUid = _asString(extra['reqId']);
      if (reqUid.isEmpty) reqUid = _asString(ad['reqId']);
    }

    final dynamic contextInfo =
        extJson['contextInfo'] ??
        ad['contextInfo'] ??
        adExtMap['contextInfo'];
    if (reqUid.isEmpty ||
        contextInfo == null ||
        (contextInfo is String && contextInfo.trim().isEmpty) ||
        (contextInfo is Map && contextInfo.isEmpty)) {
      return null;
    }

    String pickText(List<String> keys) {
      for (final source in [ad, adMaterial, sponsor, subAction, extJson, adExtMap]) {
        for (final key in keys) {
          final text = _asString(source[key]);
          if (text.isNotEmpty) return text;
        }
      }
      return '';
    }

    String? pickUrl(List<String> keys) {
      for (final source in [ad, adMaterial, sponsor, extJson]) {
        for (final key in keys) {
          final url = _httpUrl(source[key]);
          if (url != null) return url;
        }
      }
      final picList = adMaterial['picList'];
      if (picList is List && picList.isNotEmpty) {
        final first = picList.first;
        if (first is String) return _httpUrl(first);
        if (first is Map) {
          return _httpUrl(first['url'] ?? first['picUrl']);
        }
      }
      return null;
    }

    final title = pickText(const [
      'content',
      'title',
      'adTitle',
      'materialTitle',
      'productName',
      'nickname',
      'name',
      'brandName',
    ]);
    final subtitle = pickText(const [
      'text',
      'description',
      'desc',
      'subText',
      'subTitle',
      'subtitle',
      'adSource',
    ]);
    final imageUrl = pickUrl(const [
      'picUrl',
      'coverPicUrl',
      'imageUrl',
      'imgUrl',
      'coverUrl',
      'materialUrl',
      'iconUrl',
      'avatar',
    ]);

    var viewSeconds = 12;
    final stayTime =
        _asInt(listeningRights['clickStayTime']) ??
        _asInt(generalRights['clickStayTime']);
    if (stayTime != null && stayTime > 0) {
      viewSeconds = (stayTime + 2).clamp(8, 30);
    } else {
      for (final source in [
        ad,
        adMaterial,
        extJson,
        listeningRights,
        generalRights,
      ]) {
        var found = false;
        for (final key in const [
          'exposureDuration',
          'delayPopTime',
          'showTime',
          'countdown',
          'duration',
        ]) {
          final rawDuration = _asInt(source[key]);
          if (rawDuration != null && rawDuration > 0) {
            final seconds = rawDuration > 1000
                ? (rawDuration / 1000).round()
                : rawDuration;
            viewSeconds = seconds.clamp(5, 30);
            found = true;
            break;
          }
        }
        if (found) break;
      }
    }

    final claimFields = <String, dynamic>{};
    final statusRaw = status?.raw ?? const <String, dynamic>{};
    for (final key in const [
      'creativeType',
      'rightsGainMethod',
      'extraRightsType',
      'source',
      'extraRightsGainMethod',
      'extraRightsGainDuration',
      'nextRightsGainDuration',
      'rightsGainType',
      'rightsGainDuration',
      'gainMethodStep',
    ]) {
      final raw =
          listeningRights[key] ??
          generalRights[key] ??
          extJson[key] ??
          ad[key] ??
          adExtMap[key] ??
          statusRaw[key];
      final parsed = _asInt(raw);
      if (parsed != null) claimFields[key] = parsed;
    }
    claimFields.putIfAbsent('source', () => status?.source ?? 130);
    for (final key in const ['generalRightsInfo', 'rightsExtJson']) {
      final raw =
          ad[key] ??
          generalRights[key] ??
          listeningRights[key] ??
          extJson[key] ??
          adExtMap[key] ??
          statusRaw[key];
      if (raw is Map && raw.isNotEmpty) {
        claimFields[key] = raw;
      } else if (raw is String && raw.trim().isNotEmpty) {
        claimFields[key] = raw.trim();
      }
    }
    final appInfo = _asMap(
      subAction['androidAppInfo'] ??
          extJson['appInfo'] ??
          ad['appInfo'] ??
          adExtMap['appInfo'] ??
          statusRaw['appInfo'],
    );
    if (appInfo.isNotEmpty) claimFields['appInfo'] = appInfo;

    return AdOffer(
      reqUid: reqUid,
      contextInfo: contextInfo,
      title: title.isEmpty ? '网易云激励广告' : title,
      subtitle: subtitle.isEmpty ? '观看完成后即可领取免费听歌时长' : subtitle,
      imageUrl: imageUrl,
      viewSeconds: viewSeconds,
      extraClaimFields: claimFields,
    );
  }
}

class AdRewardApi {
  const AdRewardApi(this.call);
  final FeatureCall call;

  void _requireOrChallenge(FeatureReply reply) {
    if (reply.ok) return;
    final challenge = AdSecurityChallenge.parse(reply);
    if (challenge != null) throw AdSecurityChallengeFailure(challenge);
    reply.requireSuccess();
  }

  Future<AdListeningStatus> status() async {
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adListeningRights, {
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    _requireOrChallenge(reply);
    return AdListeningStatus.parse(_asMap(reply.body));
  }

  Future<AdOffer> fetchAd({AdListeningStatus? status}) async {
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adGet, {
        'type_ids': '["400002_0"]',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    _requireOrChallenge(reply);
    final body = _asMap(reply.body);
    final offer = AdOffer.parse(body, status: status);
    if (offer == null) {
      final serverMessage = _asString(body['message']);
      throw FeatureFailure(
        serverMessage.isNotEmpty ? serverMessage : '当前暂无可观看的激励广告，请稍后再试',
      );
    }
    return offer;
  }

  Future<String> claim(
    AdOffer ad, {
    required String uid,
    required int exposureTime,
    int? clickTime,
  }) async {
    final resolvedClickTime = clickTime ?? (exposureTime + 1000);
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adListeningRightsGain, {
        ...ad.extraClaimFields,
        'reqUid': ad.reqUid,
        'contextInfo': ad.contextInfo,
        'exposureTime': exposureTime,
        'uid': uid,
        'clickTime': resolvedClickTime,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    _requireOrChallenge(reply);
    final outer = _asMap(reply.data);
    final inner = _asMap(outer['data']);
    final payload = inner.isNotEmpty ? inner : outer;
    final showContent = _asString(
      payload['showContent'] ?? payload['rightsEndDialogTitle'],
    );
    if (payload['gainFlag'] == false) {
      throw FeatureFailure(
        showContent.isNotEmpty ? showContent : '本次激励广告暂未满足领取条件，请重新观看',
      );
    }
    final message = _asString(
      showContent.isNotEmpty
          ? showContent
          : (outer['message'] ?? outer['msg'] ?? payload['message']),
    );
    return message.isNotEmpty ? message : '已成功领取免费听歌时长';
  }
}
