import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:gbk_codec/gbk_codec.dart';

final _cjk = RegExp(r'[\u4e00-\u9fff]');

/// 把 GBK 原始字节合并成 gbk_codec 需要的双字节码单元：
/// ASCII 保持单值，其余两个字节拼成 (高位 << 8) + 低位。
List<int> _gbkUnits(List<int> bytes) {
  final units = <int>[];
  var index = 0;
  while (index < bytes.length) {
    final byte = bytes[index++];
    if (byte < 0x80 || index >= bytes.length) {
      units.add(byte);
    } else {
      units.add((byte << 8) + bytes[index++]);
    }
  }
  return units;
}

/// 修复中文标签乱码：不少 MP3 把 GBK/UTF-8 字节写进 ID3 的 Latin-1 帧，
/// 解析后变成「ÄãºÃ」这类字符。这里按 UTF-8 → GBK 顺序还原，
/// 仅在还原结果确实是中文时采用，避免误伤正常西文标签。
String repairTagText(String text) {
  final value = text.trim();
  if (value.isEmpty || _cjk.hasMatch(value)) return text;
  try {
    final bytes = latin1.encode(value);
    final utf8Text = utf8.decode(bytes);
    if (_cjk.hasMatch(utf8Text)) return utf8Text.trim();
  } on Object {
    // 含 Latin-1 之外的字符，无需修复
  }
  try {
    final gbkText = gbk.decode(_gbkUnits(latin1.encode(value)));
    final dense = gbkText.replaceAll(RegExp(r'\s'), '');
    if (dense.isEmpty) return text;
    final cjkCount = _cjk.allMatches(dense).length;
    if (cjkCount * 2 >= dense.length) return gbkText.trim();
  } catch (_) {}
  return text;
}

typedef AudioTags = ({
  String title,
  String artist,
  String album,
  String lyrics,
  Duration duration,
  Uint8List? cover,
});

const emptyTags = (
  title: '',
  artist: '',
  album: '',
  lyrics: '',
  duration: Duration.zero,
  cover: null,
);

AudioTags readTagsSync(String path, {bool withCover = false}) {
  try {
    final tags = readMetadata(File(path), getImage: withCover);
    final duration = tags.duration ?? Duration.zero;
    final images = tags.pictures.where(
      (picture) =>
          picture.bytes.isNotEmpty &&
          picture.bytes.length <= 8 * 1024 * 1024 &&
          picture.mimetype.toLowerCase().startsWith('image/'),
    );
    return (
      title: repairTagText(tags.title?.trim() ?? ''),
      artist: repairTagText(tags.artist?.trim() ?? ''),
      album: repairTagText(tags.album?.trim() ?? ''),
      lyrics: repairTagText(tags.lyrics ?? ''),
      duration: duration.isNegative ? Duration.zero : duration,
      cover:
          (images
                      .where(
                        (picture) =>
                            picture.pictureType == PictureType.coverFront,
                      )
                      .firstOrNull ??
                  images.firstOrNull)
              ?.bytes,
    );
  } on MetadataParserException {
    return emptyTags;
  } on NoMetadataParserException {
    return emptyTags;
  }
}

Future<AudioTags> tagsFromFile(File file, {bool withCover = false}) {
  final path = file.path;
  return Isolate.run(() => readTagsSync(path, withCover: withCover));
}

Future<AudioTags> tagsFromBytes(Uint8List bytes) async {
  final root = await Directory.systemTemp.createTemp('aonia-tags-');
  try {
    final input = await File.fromUri(root.uri.resolve('audio'))
        .writeAsBytes(bytes);
    return await tagsFromFile(input);
  } finally {
    await root.delete(recursive: true);
  }
}
