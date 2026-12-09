import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart' as crypto;

import 'module_context.dart';
import 'protocol.dart';
import 'wire.dart';

final _wrapModulus = BigInt.parse(
  'fd90bd466ff9bc8a3fec2fbcf263b90d5c564879fa5d7aab89b31c1d5cb4139d',
  radix: 16,
);

Future<Uint8List> encodePlaybackRecord(
  MusicProtocol protocol,
  String metadata,
  String record,
) async {
  final key = protocol.bytes(32);
  key[0] = min(key[0], 0xa2);
  final wrapped = hexBytes(
    BigInt.parse(hexText(key), radix: 16)
        .modPow(BigInt.from(65537), _wrapModulus)
        .toRadixString(16)
        .padLeft(64, '0'),
  );
  final uuid = protocol.bytes(16);
  uuid[6] = uuid[6] & 15 | 64;
  uuid[8] = uuid[8] & 63 | 128;
  final nonce = uuid.sublist(0, 12);
  final position =
      (ByteData.sublistView(uuid).getUint32(12, Endian.little) >>> 2) * 64;
  final sequence = ByteData.sublistView(protocol.bytes(2))
      .getUint16(0, Endian.little);
  final cipher = crypto.Chacha20(macAlgorithm: crypto.MacAlgorithm.empty);
  Future<List<int>> seal(List<int> bytes, List<int> secret) async =>
      (await cipher.encrypt(
        bytes,
        secretKey: crypto.SecretKey(secret),
        nonce: nonce,
        keyStreamIndex: position,
      )).cipherText;
  final meta = await seal(utf8.encode(metadata), wrapped);
  if (meta.length > 65461) throw const FormatException('播放记录过大');
  final compressed = ZstdEncoder().encodeBytes(utf8.encode(record));
  final frames = BytesBuilder(copy: false);
  var count = 0;
  for (var offset = 0; offset < compressed.length; offset += 32768) {
    final bytes = await seal(
      compressed.sublist(offset, min(offset + 32768, compressed.length)),
      key,
    );
    final head = ByteData(6)
      ..setUint16(0, bytes.length, Endian.little)
      ..setUint32(2, sequence + count++, Endian.little);
    frames
      ..add(head.buffer.asUint8List())
      ..add(bytes);
  }
  final header = ByteData(74)
    ..setUint32(4, 3, Endian.little)
    ..setUint16(8, 74 + meta.length, Endian.little)
    ..setUint32(58, sequence, Endian.little)
    ..setUint32(62, sequence + count - 1, Endian.little)
    ..setUint32(66, frames.length, Endian.little)
    ..setUint16(70, 0x4343, Endian.little)
    ..setUint16(72, meta.length, Endian.little);
  final prefix = header.buffer.asUint8List()
    ..setRange(0, 4, ascii.encode('NCBL'))
    ..setRange(10, 26, uuid)
    ..setRange(26, 58, wrapped);
  return (BytesBuilder(copy: false)
        ..add(prefix)
        ..add(meta)
        ..add(frames.takeBytes()))
      .takeBytes();
}

Future<Json> reportPlayback(ModuleContext context, Json query) async {
  final id = wireNumber(field(query, 'id')),
      played = wireNumber(field(query, 'time'));
  if (!id.isFinite || id <= 0 || !played.isFinite || played <= 0) {
    return failure(400, '需要有效的歌曲 ID 和播放时长');
  }
  final cookie = parseCookies(query['cookie']);
  if (!truth(cookie['MUSIC_U'])) return failure(401, '播放记录需要登录');
  final total = wireNumber(query['total']);
  final time = max(1, (total.isFinite && total > 0 ? total : played).round());
  final actualPlayed = max(1, min(played.round(), time));
  final protocol = MusicProtocol(context.random);
  final timestamp = context.millis();
  final appVersion = cookie['appver'] ?? '3.1.35';
  final versionCode = cookie['versioncode'] ?? '205293';
  final deviceId = truth(cookie['deviceId'])
      ? cookie['deviceId']!
      : truth(cookie['sDeviceId'])
      ? cookie['sDeviceId']!
      : sha256
            .convert(utf8.encode('aonia-pc:${cookie['MUSIC_U']}'))
            .toString()
            .substring(0, 32)
            .toUpperCase();
  final songIdStr = wireString(id);
  final sourceIdStr =
      '${query['sourceid'] ?? query['sourceId'] ?? songIdStr}';
  final meta = <String, dynamic>{
    'JSESSIONID-WYYY': cookie['JSESSIONID-WYYY'] ?? '',
    'MUSIC_U': cookie['MUSIC_U'] ?? '',
    'NMTID': cookie['NMTID'] ?? '',
    'WEVNSM': cookie['WEVNSM'] ?? '1.0.0',
    'WNMCID':
        cookie['WNMCID'] ?? '${hexText(protocol.bytes(3))}.$timestamp.01.0',
    '__csrf': cookie['__csrf'] ?? '',
    '_iuqxldmzr_': '33',
    '_ntes_nnid': cookie['_ntes_nnid'] ?? ',',
    '_ntes_nuid': cookie['_ntes_nuid'] ?? '',
    'appver': '$appVersion.$versionCode',
    'channel': cookie['channel'] ?? 'netease',
    'clientSign': cookie['clientSign'] ?? '',
    'deviceId': deviceId,
    'mode': cookie['mode'] ?? cookie['mobilename'] ?? '',
    'ntes_kaola_ad': '1',
    'os': 'pc',
    'osver':
        cookie['osver'] ??
        'Microsoft-Windows-10-Professional-build-19045-64bit',
  };
  final cookieHeader = {
    ...meta,
    '__remember_me': 'true',
  }.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
  final common = <String, dynamic>{
    'mode': 'circulation',
    'download': 0,
    'alg': '',
    'status': 'front',
    'id': songIdStr,
    'type': 'song',
    'is_listentogether': 0,
    'source': query['source'] ?? 'list',
    'is_heart': 0,
    'resource_ratio': '',
    'resource_time': time,
    'bitrate': query['bitrate'] ?? 320,
    'bitrate_level': query['level'] ?? 'exhigh',
    'vipType': cookie['vipType'] ?? '',
    'file': 4,
    'rightSource': 0,
    'sourceId': sourceIdStr,
    'sourcetype': 'track',
    'libra_abt': '',
    'channel': meta['channel'],
    'curStartChannel': '',
  };
  final plvRefer =
      '[F:63][$timestamp#933#$appVersion#$versionCode#c9156c3][e][2][23][cell_pc_songlist_song:2|page_pc_songlist_songflow|page_mine_like_music][$songIdStr:song:x:x|:::|$sourceIdStr:list::]';
  final plvMultiRefers = [
    '[F:26][s][18][_ai]',
    '[F:26][s][12][_ai]',
    '[F:63][$timestamp#933#$appVersion#$versionCode#c9156c3][e][2][8][cell_pc_main_tab_entrance:6|page_pc_main_tab][我喜欢的音乐:spm::|:::]',
    '[F:26][s][5][_ai]',
    '[F:26][s][0][_ai]',
  ];
  final pldRefer =
      '[F:63][$timestamp#616#$appVersion#$versionCode#c9156c3][e][2][92][btn_pc_cover_play|cell_pc_songlist_song:6|page_pc_songlist_songflow|page_mine_like_music][:::|$songIdStr:song:x:x|:::|$sourceIdStr:list::]';
  const pldMultiRefers = [
    '[F:26][s][87][_ai]',
    '[F:26][s][81][_ai]',
    '[F:26][s][75][_ai]',
    '[F:26][s][69][_ai]',
    '[F:26][s][63][_ai]',
  ];
  final eventSeconds = timestamp ~/ 1000;
  final reports = <String, dynamic>{};
  for (final action in ['plv', 'pld']) {
    final ended = action == 'pld';
    final event = {
      ...common,
      'musiceffect_id': ended ? '1001' : '',
      'app_mode': ended ? 1 : 2,
      'fee': ended ? 8 : 1,
      '_addrefer': ended ? pldRefer : plvRefer,
      '_multirefers': ended ? pldMultiRefers : plvMultiRefers,
      if (ended) ...{
        'time': actualPlayed,
        'realtime': actualPlayed,
        'end': query['end'] is String && (query['end'] as String).isNotEmpty
            ? query['end']
            : 'interrupt',
        'lyriceffect': 'default',
        'displayMode': 'classic',
      },
    };
    final content = await encodePlaybackRecord(
      protocol,
      wireJson(meta),
      '$eventSeconds\x01_$action\x01${wireJson(event)}',
    );
    final boundary = hexText(protocol.bytes(16));
    final name =
        'op_${10000 + context.random.nextInt(90000)}_0_${context.random.nextInt(0xffffffff) + 1}';
    final multipart =
        (BytesBuilder(copy: false)
              ..add(
                utf8.encode(
                  '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="$name"\r\nContent-Type: multipart/form-data\r\n\r\n',
                ),
              )
              ..add(content)
              ..add(utf8.encode('\r\n--$boundary--\r\n')))
            .takeBytes();
    final reply = await context.resource(
      'POST',
      Uri.https('clientlog3.music.163.com', '/api/clientlog/encrypt/upload', {
        'multiupload': 'true',
      }),
      headers: {
        'Content-Type': 'multipart/form-data; boundary=$boundary',
        'Referer': 'https://music.163.com/di',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Safari/537.36 Chrome/91.0.4472.164 NeteaseMusicDesktop/$appVersion',
        'Accept-Language': 'zh-CN,zh;q=0.8',
        'Cookie': cookieHeader,
      },
      bytes: multipart,
    );
    final body = jsonDecode(utf8.decode(reply.bytes));
    final confirmed = field(field(body, 'data'), 'successfiles');
    if (field(body, 'code') != 200 ||
        confirmed is! List ||
        !confirmed.contains(name)) {
      return answer({
        'code': field(body, 'code') == 200 ? -1 : body['code'] ?? -1,
        'msg': '播放记录未确认',
        'details': body,
      });
    }
    reports[action] = {'fileName': name, 'payloadSize': content.length};
  }
  return answer({'code': 200, 'data': 'scrobble_v1 上报成功', 'details': reports});
}
