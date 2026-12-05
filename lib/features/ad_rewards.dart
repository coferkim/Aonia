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

class AdListeningStatus {
  const AdListeningStatus({
    this.remaining = Duration.zero,
    this.rewardStep = const Duration(minutes: 30),
    this.remainingCount,
    this.summary,
    this.raw = const {},
  });

  final Duration remaining;
  final Duration rewardStep;
  final int? remainingCount;
  final String? summary;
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
    final layers = <Map<String, dynamic>>[
      body,
      data,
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
    for (final layer in layers) {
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
      for (final key in const [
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

    Duration rewardStep = const Duration(minutes: 30);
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

    return AdListeningStatus(
      remaining: remaining,
      rewardStep: rewardStep,
      remainingCount: remainingCount,
      summary: summary,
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

  static AdOffer? _parseSingle(
    Map<String, dynamic> ad,
    Map<String, dynamic> extra, {
    AdListeningStatus? status,
  }) {
    final adExtMap = _asMap(ad['adExtMap']);
    final adLogId = _asMap(ad['adLogId']);
    final extJson = _asMap(ad['extJson']);
    final extContext = _asMap(extJson['contextInfo']);

    var reqUid = _asString(extra['reqId']);
    if (reqUid.isEmpty) reqUid = _asString(adExtMap['req_id']);
    if (reqUid.isEmpty) reqUid = _asString(adExtMap['reqId']);
    if (reqUid.isEmpty) reqUid = _asString(adExtMap['reqUid']);
    if (reqUid.isEmpty) reqUid = _asString(adLogId['requestId']);
    if (reqUid.isEmpty) reqUid = _asString(ad['reqUid']);
    if (reqUid.isEmpty) reqUid = _asString(ad['reqId']);
    if (reqUid.isEmpty) reqUid = _asString(extContext['req_id']);
    if (reqUid.isEmpty) reqUid = _asString(extJson['reqUid']);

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

    final material = _asMap(ad['material'] ?? ad['creative'] ?? ad['adInfo']);
    String pickText(List<String> keys) {
      for (final source in [ad, material, extJson, adExtMap]) {
        for (final key in keys) {
          final text = _asString(source[key]);
          if (text.isNotEmpty) return text;
        }
      }
      return '';
    }

    String? pickUrl(List<String> keys) {
      for (final source in [ad, material, extJson]) {
        for (final key in keys) {
          final url = _httpUrl(source[key]);
          if (url != null) return url;
        }
      }
      return null;
    }

    final title = pickText(const [
      'title',
      'adTitle',
      'materialTitle',
      'name',
      'brandName',
    ]);
    final subtitle = pickText(const [
      'description',
      'desc',
      'subTitle',
      'subtitle',
      'adSource',
    ]);
    final imageUrl = pickUrl(const [
      'picUrl',
      'imageUrl',
      'imgUrl',
      'coverUrl',
      'materialUrl',
      'iconUrl',
    ]);

    var viewSeconds = 15;
    for (final source in [ad, material, extJson]) {
      var found = false;
      for (final key in const [
        'exposureDuration',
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
      final raw = extJson[key] ?? ad[key] ?? adExtMap[key] ?? statusRaw[key];
      final parsed = _asInt(raw);
      if (parsed != null) claimFields[key] = parsed;
    }
    for (final key in const ['generalRightsInfo', 'rightsExtJson']) {
      final raw = extJson[key] ?? ad[key] ?? adExtMap[key] ?? statusRaw[key];
      if (raw is Map && raw.isNotEmpty) {
        claimFields[key] = raw;
      } else if (raw is String && raw.trim().isNotEmpty) {
        claimFields[key] = raw.trim();
      }
    }
    final appInfo = _asMap(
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

  Future<AdListeningStatus> status() async {
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adListeningRights, {
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    )..requireSuccess();
    return AdListeningStatus.parse(_asMap(reply.body));
  }

  Future<AdOffer> fetchAd({AdListeningStatus? status}) async {
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adGet, {
        'type_ids': '["400002_0"]',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    )..requireSuccess();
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
    final reply = FeatureReply(
      await call(NeteaseEndpoint.adListeningRightsGain, {
        ...ad.extraClaimFields,
        'reqUid': ad.reqUid,
        'contextInfo': ad.contextInfo,
        'exposureTime': exposureTime,
        'uid': uid,
        'clickTime': ?clickTime,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    )..requireSuccess();
    final data = _asMap(reply.data);
    final message = _asString(data['message'] ?? data['msg']);
    return message.isNotEmpty ? message : '已成功领取免费听歌时长';
  }
}
