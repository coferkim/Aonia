import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:fast_gbk/fast_gbk.dart';

final _cjk = RegExp(r'[\u4e00-\u9fff]');

/// 修复中文标签乱码：不少 MP3 把 GBK/UTF-8 字节写进 ID3 的 Latin-1 帧，
/// 解析后变成「ÄãºÃ」这类字符。这里按 UTF-8 → GBK 顺序还原，
/// 仅在还原结果确实是中文时采用，避免误伤正常西文标签。
String repairTagText(String text) {
  final value = text.trim();
  if (value.isEmpty || _cjk.hasMatch(value)) return text;
  List<int> bytes;
  try {
    bytes = latin1.encode(value);
  } on Object {
    // 含 Latin-1 之外的字符，无需修复
    return text;
  }
  try {
    final utf8Text = utf8.decode(bytes);
    if (_cjk.hasMatch(utf8Text)) return utf8Text.trim();
  } on Object {
    // 非合法 UTF-8 字节序列，继续尝试 GBK
  }
  try {
    final gbkText = gbk.decode(bytes, allowMalformed: false);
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
  final folder = await Directory.systemTemp.createTemp('aonia-tags-');
  try {
    final file = File.fromUri(folder.uri.resolve('sample.audio'));
    await file.writeAsBytes(bytes, flush: true);
    return await tagsFromFile(file, withCover: true);
  } finally {
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
