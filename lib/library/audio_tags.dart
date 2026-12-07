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
  final file = File(path);
  final id3Lyrics = _id3Lyrics(file);
  try {
    final tags = readMetadata(file, getImage: withCover);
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
      lyrics: repairTagText(
        id3Lyrics.isEmpty ? tags.lyrics?.trim() ?? '' : id3Lyrics,
      ),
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
    // A bad optional tag (such as a picture) can still leave readable lyrics.
  } on NoMetadataParserException {
    // Untagged audio can still be indexed and use a sidecar.
  }
  return (
    title: '',
    artist: '',
    album: '',
    lyrics: repairTagText(id3Lyrics),
    duration: Duration.zero,
    cover: null,
  );
}

const _id3LyricNames = {
  'USLT',
  'LYRICS',
  'LYRIC',
  'UNSYNCEDLYRICS',
  'UNSYNCED LYRICS',
};
const _lyricByteLimit = 1024 * 1024;

int _syncSafe(List<int> bytes) =>
    bytes.fold(0, (value, byte) => (value << 7) | (byte & 0x7f));

// Read the usual ID3v2.3/v2.4 lyric frames directly. The shared parser does
// not expose TXXX lyrics and can misalign UTF-16 USLT descriptions.
String _id3Lyrics(File file) {
  try {
    final reader = file.openSync();
    try {
      final header = reader.readSync(10);
      if (header.length != 10 ||
          String.fromCharCodes(header.take(3)) != 'ID3' ||
          (header[3] != 3 && header[3] != 4) ||
          (header[5] & 0x80) != 0) {
        return '';
      }
      final v4 = header[3] == 4;
      final end = 10 + _syncSafe(header.sublist(6));
      if (end > reader.lengthSync()) return '';
      var offset = 10;
      if ((header[5] & 0x40) != 0 && offset + 4 <= end) {
        final bytes = reader.readSync(4);
        offset += v4
            ? _syncSafe(bytes)
            : 4 + ByteData.sublistView(bytes).getUint32(0);
      }
      String custom = '';
      while (offset + 10 <= end) {
        reader.setPositionSync(offset);
        final frame = reader.readSync(10);
        if (frame.length != 10 || frame[0] == 0) break;
        final size = v4
            ? _syncSafe(frame.sublist(4, 8))
            : ByteData.sublistView(frame).getUint32(4);
        offset += 10 + size;
        if (offset > end) break;
        final id = String.fromCharCodes(frame.take(4));
        final standard = id == 'USLT';
        if ((!standard && id != 'TXXX') ||
            size > _lyricByteLimit ||
            frame[9] != 0) {
          continue;
        }
        final text = _id3LyricFrame(reader.readSync(size), standard: standard);
        if (text.isNotEmpty) {
          if (standard) return text;
          if (custom.isEmpty) custom = text;
        }
      }
      return custom;
    } finally {
      reader.closeSync();
    }
  } on FileSystemException {
    return '';
  }
}

String _id3LyricFrame(Uint8List bytes, {required bool standard}) {
  final start = standard ? 4 : 1; // USLT includes a three-byte language code.
  if (bytes.length <= start) return '';
  final payload = Uint8List.sublistView(bytes, start);
  try {
    final text = switch (bytes[0]) {
      0 => latin1.decode(payload),
      1 => _decodeUtf16(payload, fallback: Endian.little)!,
      2 => _decodeUtf16(payload, fallback: Endian.big)!,
      3 => utf8.decode(payload),
      _ => '',
    };
    final fields = text.split('\u0000');
    return fields.length >= 2 &&
            (standard ||
                _id3LyricNames.contains(fields.first.trim().toUpperCase()))
        ? fields[1].trim()
        : '';
  } on FormatException {
    return '';
  }
}

Future<String> readSidecarLyrics(File audio) async {
  final name = audio.uri.pathSegments.last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '';
  final sibling = Uri.encodeComponent('${name.substring(0, dot)}.lrc');
  final file = File.fromUri(audio.absolute.uri.resolve(sibling));
  try {
    final reader = await file.open();
    try {
      if (await reader.length() > _lyricByteLimit) return '';
      return _decodeLyrics(await reader.read(_lyricByteLimit)).trim();
    } finally {
      await reader.close();
    }
  } on FileSystemException {
    return '';
  } on FormatException {
    return '';
  }
}

String? _decodeUtf16(Uint8List bytes, {Endian? fallback}) {
  final data = ByteData.sublistView(bytes);
  final bom = bytes.length < 2
      ? null
      : switch (data.getUint16(0)) {
          0xfffe => Endian.little,
          0xfeff => Endian.big,
          _ => null,
        };
  final endian = bom ?? fallback;
  if (endian == null) return null;
  if (bytes.length.isOdd) throw const FormatException('Invalid UTF-16');
  return String.fromCharCodes([
    for (var i = bom == null ? 0 : 2; i < bytes.length; i += 2)
      data.getUint16(i, endian),
  ]);
}

String _decodeLyrics(Uint8List bytes) {
  final utf16 = _decodeUtf16(bytes);
  if (utf16 != null) return utf16;
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return gbk.decode(bytes, allowMalformed: false);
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
