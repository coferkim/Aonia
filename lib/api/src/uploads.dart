import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import '../../library/audio_tags.dart';
import '../netease_endpoint.dart';
import 'module_context.dart';
import 'transport.dart';
import 'wire.dart';

class MusicUpload {
  MusicUpload(
    this.name,
    this.bytes, {
    this.contentType = 'application/octet-stream',
  });
  final String name;
  final Uint8List bytes;
  final String contentType;
  String get extension =>
      name.contains('.') ? name.split('.').last.toLowerCase() : 'mp3';
  String get stem => name
      .replaceFirst(RegExp(r'\.[^.]+$'), '')
      .replaceAll(RegExp(r'\s'), '')
      .replaceAll('.', '_');
}

const _cloudBucket = 'jd-musicrep-privatecloud-audio-public';
final Map<NeteaseEndpoint, ModuleHandler> uploadModules = {
  NeteaseEndpoint.cloudUploadToken: _cloudToken,
  NeteaseEndpoint.cloud: _cloudUpload,
  NeteaseEndpoint.voiceUpload: _voiceUpload,
  NeteaseEndpoint.avatarUpload: (context, query) =>
      _cover(context, query, avatar: true),
  NeteaseEndpoint.playlistCoverUpdate: (context, query) =>
      _cover(context, query, avatar: false),
};

String _objectKey(dynamic key) {
  if (key is! String ||
      key.isEmpty ||
      key.split('/').any((part) => part == '.' || part == '..')) {
    throw const MusicFailure(502, '上传凭据缺少有效文件名');
  }
  return Uri.encodeComponent(key);
}

Future<Json> _allocate(ModuleContext context, Json query, Json request) async {
  final response = await context.request(
    '/api/nos/token/alloc',
    request,
    requestOptions(query, 'weapi'),
  );
  final token = asFields(field(response['body'], 'result'));
  if (!truth(token['token']) || !truth(token['objectKey'])) {
    throw const MusicFailure(502, '无法获取上传凭据');
  }
  return token;
}

Future<Json> _image(ModuleContext context, Json query, MusicUpload file) async {
  final token = await _allocate(context, query, {
    'bucket': 'yyimgs',
    'ext': 'jpg',
    'filename': file.name,
    'local': false,
    'nos_product': 0,
    'return_body': '{"code":200,"size":"\$(ObjectSize)"}',
    'type': 'other',
  });
  await context.resource(
    'POST',
    Uri.parse(
      'https://nosup-hz1.127.net/yyimgs/${_objectKey(token['objectKey'])}?offset=0&complete=true&version=1.0',
    ),
    headers: {
      'x-nos-token': '${token['token']}',
      'Content-Type': file.contentType,
    },
    bytes: file.bytes,
  );
  return {
    'url_pre': 'https://p1.music.126.net/${token['objectKey']}',
    'imgId': token['docId'],
  };
}

Future<Json> _cover(
  ModuleContext context,
  Json query, {
  required bool avatar,
}) async {
  final file = query['imgFile'];
  if (file is! MusicUpload) return failure(400, 'imgFile is required');
  final uploaded = await _image(context, query, file);
  final response = avatar
      ? await context.request('/api/user/avatar/upload/v1', {
          'imgid': uploaded['imgId'],
        }, requestOptions(query))
      : await context.request('/api/playlist/cover/update', {
          'id': field(query, 'id'),
          'coverImgId': uploaded['imgId'],
        }, requestOptions(query, 'weapi'));
  return answer({
    'code': 200,
    'data': {...uploaded, ...asFields(response['body'])},
  });
}

Future<Uri> _uploadLocation(ModuleContext context, Json token) async {
  final reply = await context.resource(
    'GET',
    Uri.https('wanproxy.127.net', '/lbs', {
      'version': '1.0',
      'bucketname': _cloudBucket,
    }),
  );
  final location = field(
    field(jsonDecode(utf8.decode(reply.bytes)), 'upload'),
    0,
  );
  if (location is! String) throw const MusicFailure(502, '缺少上传地址');
  var host = Uri.tryParse(location);
  if (host?.scheme == 'http') host = host!.replace(scheme: 'https');
  if (host == null ||
      !DirectTransport.allowedResource(host) ||
      host.hasQuery ||
      host.hasFragment) {
    throw const MusicFailure(502, '无效的上传地址');
  }
  return Uri.parse(
    '${host.origin}/$_cloudBucket/${_objectKey(token['objectKey'])}?offset=0&complete=true&version=1.0',
  );
}

Future<Json> _cloudToken(ModuleContext context, Json query) async {
  if (['md5', 'fileSize', 'filename'].any((key) => !truth(query[key]))) {
    return failure(400, '缺少必要参数: md5, fileSize, filename');
  }
  final name = query['filename'] as String;
  final response = await context.request('/api/cloud/upload/check', {
    'bitrate': '${query['bitrate'] ?? 999000}',
    'ext': '',
    'length': query['fileSize'],
    'md5': query['md5'],
    'songId': '0',
    'version': 1,
  }, requestOptions(query));
  final token = await _allocate(context, query, {
    'bucket': _cloudBucket,
    'ext': name.contains('.') ? name.split('.').last : 'mp3',
    'filename': name
        .replaceFirst(RegExp(r'\.[^.]+$'), '')
        .replaceAll(RegExp(r'\s'), '')
        .replaceAll('.', '_'),
    'local': false,
    'nos_product': 3,
    'type': 'audio',
    'md5': query['md5'],
  });
  return answer({
    'code': 200,
    'data': {
      'needUpload': response['body']['needUpload'],
      'songId': response['body']['songId'],
      'uploadToken': token['token'],
      'objectKey': token['objectKey'],
      'resourceId': token['resourceId'],
      'uploadUrl': (await _uploadLocation(context, token)).toString(),
      'bucket': _cloudBucket,
      'md5': query['md5'],
      'fileSize': query['fileSize'],
      'filename': name,
    },
  }, cookies: response['cookie'] as List? ?? []);
}

Future<Json> _cloudUpload(ModuleContext context, Json query) async {
  final file = query['songFile'];
  if (file is! MusicUpload || file.bytes.isEmpty) {
    return failure(400, '请上传音乐文件');
  }
  final digest = md5.convert(file.bytes).toString();
  final options = requestOptions(query);
  final check = await context.request('/api/cloud/upload/check', {
    'bitrate': '999000',
    'ext': '',
    'length': file.bytes.length,
    'md5': digest,
    'songId': '0',
    'version': 1,
  }, options);
  final checkCode = field(check['body'], 'code');
  if (checkCode != null && checkCode != 200) return check;
  final metadata = {
    'bucket': '',
    'ext': file.extension,
    'filename': file.stem,
    'local': false,
    'nos_product': 3,
    'type': 'audio',
    'md5': digest,
  };
  final allocation = await context.request(
    '/api/nos/token/alloc',
    metadata,
    options,
  );
  final allocCode = field(allocation['body'], 'code');
  if (allocCode != null && allocCode != 200) return allocation;
  final resourceId = field(field(allocation['body'], 'result'), 'resourceId');
  if (!truth(resourceId)) return failure(502, '无法获取云盘资源 ID');
  if (truth(check['body']['needUpload'])) {
    final token = await _allocate(context, query, {
      ...metadata,
      'bucket': _cloudBucket,
    });
    await context.resource(
      'POST',
      await _uploadLocation(context, token),
      headers: {
        'x-nos-token': '${token['token']}',
        'Content-MD5': digest,
        'Content-Type': file.contentType,
      },
      bytes: file.bytes,
    );
  }
  final tags = ['song', 'album', 'artist'].any((key) => query[key] == null)
      ? await tagsFromBytes(file.bytes)
      : emptyTags;
  final info = await context.request('/api/upload/cloud/info/v2', {
    'md5': digest,
    'songid': check['body']['songId'],
    'filename': file.name,
    'song': query['song'] ?? (tags.title.isEmpty ? file.stem : tags.title),
    'album': query['album'] ?? (tags.album.isEmpty ? '未知专辑' : tags.album),
    'artist': query['artist'] ?? (tags.artist.isEmpty ? '未知艺术家' : tags.artist),
    'bitrate': '999000',
    'resourceId': resourceId,
  }, options);
  if (info['body']['code'] != 200) return info;
  final published = await context.request('/api/cloud/pub/v2', {
    'songid': info['body']['songId'],
  }, options);
  return answer({
    ...asFields(check['body']),
    ...asFields(published['body']),
  }, cookies: check['cookie'] as List? ?? []);
}

Future<Json> _voiceUpload(ModuleContext context, Json query) async {
  final file = query['songFile'];
  if (file is! MusicUpload || file.bytes.isEmpty) {
    return failure(400, '请上传音频文件');
  }
  final cover = query['imgFile'];
  final coverId = cover is MusicUpload
      ? (await _image(context, query, cover))['imgId']
      : field(query, 'coverImgId');
  final name = query['songName'] ?? file.stem;
  final token = await _allocate(context, query, {
    'bucket': 'ymusic',
    'ext': file.extension,
    'filename': name,
    'local': false,
    'nos_product': 0,
    'type': 'other',
  });
  final uri = Uri.parse(
    'https://ymusic.nos-hz.163yun.com/${_objectKey(token['objectKey'])}',
  );
  final headers = {
    'x-nos-token': '${token['token']}',
    'X-Nos-Meta-Content-Type': file.contentType,
  };
  final initiation = await context.resource(
    'POST',
    uri.replace(query: 'uploads'),
    headers: headers,
  );
  final uploadId = XmlDocument.parse(utf8.decode(initiation.bytes))
      .findAllElements('UploadId')
      .firstOrNull
      ?.innerText;
  if (uploadId == null || uploadId.isEmpty) return failure(502, '未获得分片上传 ID');
  final parts = <String>[];
  const partSize = 10 * 1024 * 1024;
  for (var offset = 0; offset < file.bytes.length; offset += partSize) {
    final response = await context.resource(
      'PUT',
      uri.replace(
        queryParameters: {
          'partNumber': '${parts.length + 1}',
          'uploadId': uploadId,
        },
      ),
      headers: {
        'x-nos-token': headers['x-nos-token']!,
        'Content-Type': file.contentType,
      },
      bytes: Uint8List.sublistView(
        file.bytes,
        offset,
        math.min(offset + partSize, file.bytes.length),
      ),
    );
    final etag = response.headers['etag'];
    if (etag == null || etag.isEmpty) return failure(502, '上传分片未确认');
    parts.add(etag);
  }
  final builder = XmlBuilder();
  builder.element(
    'CompleteMultipartUpload',
    nest: () {
      for (final (index, etag) in parts.indexed) {
        builder.element(
          'Part',
          nest: () {
            builder.element('PartNumber', nest: '${index + 1}');
            builder.element('ETag', nest: etag);
          },
        );
      }
    },
  );
  await context.resource(
    'POST',
    uri.replace(queryParameters: {'uploadId': uploadId}),
    headers: {...headers, 'Content-Type': 'text/plain;charset=UTF-8'},
    bytes: utf8.encode(builder.buildDocument().toXmlString()),
  );
  final voice = wireJson([
    {
      'name': name,
      'autoPublish': wireEqual(query['autoPublish'], 1),
      'autoPublishText': query['autoPublishText'] ?? '',
      'description': field(query, 'description'),
      'voiceListId': field(query, 'voiceListId'),
      'coverImgId': coverId,
      'dfsId': token['docId'],
      'categoryId': field(query, 'categoryId'),
      'secondCategoryId': field(query, 'secondCategoryId'),
      'composedSongs': truth(query['composedSongs'])
          ? wireSplit(query['composedSongs'], ',')
          : [],
      'privacy': wireEqual(query['privacy'], 1),
      'publishTime': query['publishTime'] ?? 0,
      'orderNo': query['orderNo'] ?? 1,
    },
  ]);
  final options = {...requestOptions(query), 'uploadToken': token['token']};
  Json data() => {'dupkey': _uuid(context), 'voiceData': voice};
  await context.request(
    '/api/voice/workbench/voice/batch/upload/preCheck',
    data(),
    options,
  );
  final result = await context.request(
    '/api/voice/workbench/voice/batch/upload/v2',
    data(),
    options,
  );
  return answer({'code': 200, 'data': result['body']['data']});
}

String _uuid(ModuleContext context) {
  final chars = context.randomText(32, '0123456789abcdef').split('');
  chars[12] = '4';
  chars[16] = '89ab'[context.random.nextInt(4)];
  final text = chars.join();
  return '${text.substring(0, 8)}-${text.substring(8, 12)}-${text.substring(12, 16)}-${text.substring(16, 20)}-${text.substring(20)}';
}
