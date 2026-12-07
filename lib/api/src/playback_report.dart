import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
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
  final time = total.isFinite && total > 0 ? total : played;
  final protocol = MusicProtocol(context.random);
  final timestamp = context.millis();
  final meta = <String, dynamic>{
    for (final name in [
      'JSESSIONID-WYYY',
      'MUSIC_U',
      'NMTID',
      '__csrf',
      '_ntes_nuid',
      'clientSign',
      'deviceId',
      'mode',
    ])
      name: cookie[name] ?? '',
    'WEVNSM': cookie['WEVNSM'] ?? '1.0.0',
    'WNMCID':
        cookie['WNMCID'] ?? '${hexText(protocol.bytes(3))}.$timestamp.01.0',
    '_iuqxldmzr_': '33',
    '_ntes_nnid': cookie['_ntes_nnid'] ?? ',',
    'appver':
        '${cookie['appver'] ?? '3.1.35'}.${cookie['versioncode'] ?? '205293'}',
    'channel': cookie['channel'] ?? 'netease',
    'ntes_kaola_ad': '1',
    'os': 'pc',
    'osver':
        cookie['osver'] ??
        'Microsoft-Windows-10-Professional-build-19045-64bit',
  };
  final common = <String, dynamic>{
    'mode': 'circulation',
    'download': 0,
    'alg': '',
    'status': 'front',
    'id': wireString(id),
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
    'sourceId': '${query['sourceid'] ?? query['sourceId'] ?? wireString(id)}',
    'sourcetype': 'track',
    'libra_abt': '',
    'channel': meta['channel'],
    'curStartChannel': '',
  };
  final reports = <String, dynamic>{};
  for (final action in ['plv', 'pld']) {
    final ended = action == 'pld';
    final actualPlayed = min(played, time);
    final eventSeconds = ended
        ? timestamp ~/ 1000
        : max(0, (timestamp ~/ 1000) - actualPlayed.round());
    final event = {
      ...common,
      'musiceffect_id': ended ? '1001' : '',
      'app_mode': ended ? 1 : 2,
      'fee': ended ? 8 : 1,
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
        'Cookie': {...meta, '__remember_me': 'true'}.entries
            .map(
              (entry) =>
                  '${entry.key}=${Uri.encodeComponent('${entry.value}')}',
            )
            .join('; '),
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
