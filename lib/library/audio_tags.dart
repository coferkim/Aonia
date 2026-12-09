import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:fast_gbk/fast_gbk.dart';

final _cjk = RegExp(r'[\u4e00-\u9fff]');
final _trailingTrackId = RegExp(r'\s*\(\d{5,15}\)\s*$');
final _multiSpace = RegExp(r'\s+');

String? detectImageMime(List<int> bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return 'image/gif';
  }
  if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    return 'image/bmp';
  }
  return null;
}

bool isSupportedImageBytes(List<int> bytes) => detectImageMime(bytes) != null;

/// Parses common `歌名 - 歌手.ext` filenames (including Aonia downloads such as
/// `Shadow Of The Sun - Max Elto _ Adventure Club.flac`) when embedded tags
/// are missing.
({String title, String artist}) parseFilenameMetadata(String nameOrPath) {
  final slash = nameOrPath.lastIndexOf(RegExp(r'[/\\]'));
  final baseName = slash >= 0 ? nameOrPath.substring(slash + 1) : nameOrPath;
  final dot = baseName.lastIndexOf('.');
  var stem = (dot > 0 ? baseName.substring(0, dot) : baseName).trim();
  stem = stem.replaceFirst(_trailingTrackId, '').trim();
  final split = stem.lastIndexOf(' - ');
  if (split > 0 && split + 3 < stem.length) {
    final left = stem.substring(0, split).trim();
    final right = stem
        .substring(split + 3)
        .replaceAll(' _ ', ' / ')
        .replaceAll(_multiSpace, ' ')
        .trim();
    if (left.isNotEmpty && right.isNotEmpty) {
      return (title: left, artist: right);
    }
  }
  return (title: stem, artist: '');
}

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
          (picture.mimetype.toLowerCase().startsWith('image/') ||
              isSupportedImageBytes(picture.bytes)),
    );
    final rawArtist = (tags.artist?.trim().isNotEmpty ?? false)
        ? tags.artist!.trim()
        : tags.performers.where((p) => p.trim().isNotEmpty).isNotEmpty
        ? tags.performers.where((p) => p.trim().isNotEmpty).join(' / ')
        : (tags.albumArtist?.trim() ?? '');
    var rawLyrics = id3Lyrics.isEmpty ? (tags.lyrics?.trim() ?? '') : id3Lyrics;
    if (rawLyrics.isEmpty) {
      rawLyrics = _vorbisExtraLyrics(file);
    }
    return (
      title: repairTagText(tags.title?.trim() ?? ''),
      artist: repairTagText(rawArtist),
      album: repairTagText(tags.album?.trim() ?? ''),
      lyrics: repairTagText(rawLyrics),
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

String _vorbisExtraLyrics(File file) {
  try {
    final full = readAllMetadata(file);
    if (full is! VorbisMetadata) return '';
    if (full.lyric != null && full.lyric!.trim().isNotEmpty) {
      return full.lyric!.trim();
    }
    for (final key in const [
      'LYRICS',
      'UNSYNCEDLYRICS',
      'SYNCEDLYRICS',
      'LYRIC',
      'UNSYNCED LYRICS',
    ]) {
      final value = full.unknowns[key]?.trim();
      if (value != null && value.isNotEmpty) return value;
    }
  } catch (_) {}
  return '';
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
  final stem = name.substring(0, dot);
  for (final ext in const ['lrc', 'LRC']) {
    final sibling = Uri.encodeComponent('$stem.$ext');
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
      continue;
    } on FormatException {
      return '';
    }
  }
  return '';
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

/// Embeds title, artist, album, lyrics, and cover art into a FLAC, MP3, or
/// M4A/MP4 audio file. Streams audio frames so large Hi-Res FLACs use minimal
/// memory, and returns false without altering the file on unrecognized formats.
Future<bool> writeAudioTags(
  File file, {
  String? title,
  String? artist,
  String? album,
  String? lyrics,
  Uint8List? coverBytes,
  String? coverMime,
}) {
  final path = file.path;
  return Isolate.run(
    () => _writeAudioTagsSync(
      path,
      title: title,
      artist: artist,
      album: album,
      lyrics: lyrics,
      coverBytes: coverBytes,
      coverMime: coverMime,
    ),
  );
}

bool _writeAudioTagsSync(
  String path, {
  String? title,
  String? artist,
  String? album,
  String? lyrics,
  Uint8List? coverBytes,
  String? coverMime,
}) {
  final file = File(path);
  if (!file.existsSync()) return false;
  final mime = coverBytes != null && coverBytes.isNotEmpty
      ? (coverMime ?? detectImageMime(coverBytes))
      : null;
  final validCover = mime != null ? coverBytes : null;
  final cleanTitle = title?.trim() ?? '';
  final cleanArtist = artist?.trim() ?? '';
  final cleanAlbum = album?.trim() ?? '';
  final cleanLyrics = lyrics?.trim() ?? '';
  if (cleanTitle.isEmpty &&
      cleanArtist.isEmpty &&
      cleanAlbum.isEmpty &&
      cleanLyrics.isEmpty &&
      validCover == null) {
    return false;
  }

  Uint8List probe;
  try {
    final r = file.openSync();
    try {
      probe = r.readSync(12);
    } finally {
      r.closeSync();
    }
  } catch (_) {
    return false;
  }
  if (probe.length < 4) return false;

  try {
    // 1. FLAC ("fLaC")
    if (probe[0] == 0x66 &&
        probe[1] == 0x4C &&
        probe[2] == 0x61 &&
        probe[3] == 0x43) {
      return _writeFlacTagsStreaming(
        file,
        title: cleanTitle,
        artist: cleanArtist,
        album: cleanAlbum,
        lyrics: cleanLyrics,
        coverBytes: validCover,
        coverMime: mime,
      );
    }
    // 2. MP4 / M4A (offset 4 == "ftyp")
    if (probe.length >= 8 &&
        probe[4] == 0x66 &&
        probe[5] == 0x74 &&
        probe[6] == 0x79 &&
        probe[7] == 0x70) {
      updateMetadata(file, (meta) {
        if (cleanTitle.isNotEmpty) meta.setTitle(cleanTitle);
        if (cleanArtist.isNotEmpty) meta.setArtist(cleanArtist);
        if (cleanAlbum.isNotEmpty) meta.setAlbum(cleanAlbum);
        if (cleanLyrics.isNotEmpty) meta.setLyrics(cleanLyrics);
        if (validCover != null && mime != null) {
          meta.setPictures([Picture(validCover, mime, PictureType.coverFront)]);
        }
      });
      return true;
    }
    // 3. MP3 ("ID3" or valid MPEG audio frame sync)
    final isId3 = probe[0] == 0x49 && probe[1] == 0x44 && probe[2] == 0x33;
    final isMpegSync = probe[0] == 0xFF && (probe[1] & 0xE0) == 0xE0;
    if (isId3 || isMpegSync) {
      return _writeMp3Id3v24Streaming(
        file,
        title: cleanTitle,
        artist: cleanArtist,
        album: cleanAlbum,
        lyrics: cleanLyrics,
        coverBytes: validCover,
        coverMime: mime,
      );
    }
  } catch (_) {
    return false;
  }
  return false;
}

void _writeUint32BE(BytesBuilder out, int v) {
  out.addByte((v >> 24) & 0xFF);
  out.addByte((v >> 16) & 0xFF);
  out.addByte((v >> 8) & 0xFF);
  out.addByte(v & 0xFF);
}

void _writeUint32LE(BytesBuilder out, int v) {
  out.addByte(v & 0xFF);
  out.addByte((v >> 8) & 0xFF);
  out.addByte((v >> 16) & 0xFF);
  out.addByte((v >> 24) & 0xFF);
}

void _writeSyncSafe32(BytesBuilder out, int v) {
  out.addByte((v >> 21) & 0x7F);
  out.addByte((v >> 14) & 0x7F);
  out.addByte((v >> 7) & 0x7F);
  out.addByte(v & 0x7F);
}

void _copyRemainingSync(
  RandomAccessFile reader,
  RandomAccessFile writer,
  int startOffset,
) {
  reader.setPositionSync(startOffset);
  const chunkSize = 256 * 1024;
  final buffer = Uint8List(chunkSize);
  while (true) {
    final read = reader.readIntoSync(buffer);
    if (read <= 0) break;
    writer.writeFromSync(buffer, 0, read);
  }
}

bool _writeFlacTagsStreaming(
  File source, {
  required String title,
  required String artist,
  required String album,
  required String lyrics,
  Uint8List? coverBytes,
  String? coverMime,
}) {
  final temp = File(
    '${source.path}.${DateTime.now().microsecondsSinceEpoch}.tagtmp',
  );
  final reader = source.openSync();
  try {
    final magic = reader.readSync(4);
    if (magic.length != 4 || String.fromCharCodes(magic) != 'fLaC') {
      return false;
    }
    final kept = <({int type, Uint8List data})>[];
    var isLast = false;
    while (!isLast) {
      final hdr = reader.readSync(4);
      if (hdr.length != 4) return false;
      isLast = (hdr[0] & 0x80) != 0;
      final type = hdr[0] & 0x7F;
      final len = (hdr[1] << 16) | (hdr[2] << 8) | hdr[3];
      if (type == 4 || (type == 6 && coverBytes != null)) {
        reader.setPositionSync(reader.positionSync() + len);
      } else {
        final data = reader.readSync(len);
        if (data.length != len) return false;
        kept.add((type: type, data: data));
      }
    }
    final audioStart = reader.positionSync();

    // Build VORBIS_COMMENT block (type 4).
    final comments = <String>[
      if (title.isNotEmpty) 'TITLE=$title',
      if (artist.isNotEmpty) 'ARTIST=$artist',
      if (album.isNotEmpty) 'ALBUM=$album',
      if (lyrics.isNotEmpty) 'LYRICS=$lyrics',
    ];
    final vendor = utf8.encode('Aonia');
    final vc = BytesBuilder();
    _writeUint32LE(vc, vendor.length);
    vc.add(vendor);
    _writeUint32LE(vc, comments.length);
    for (final entry in comments) {
      final bytes = utf8.encode(entry);
      _writeUint32LE(vc, bytes.length);
      vc.add(bytes);
    }

    final blocks = <({int type, Uint8List data})>[];
    if (kept.isNotEmpty && kept.first.type == 0) {
      blocks.add(kept.removeAt(0));
    }
    blocks.add((type: 4, data: vc.toBytes()));
    if (coverBytes != null && coverMime != null) {
      final mimeBytes = ascii.encode(coverMime);
      final pic = BytesBuilder();
      _writeUint32BE(pic, 3); // Front cover
      _writeUint32BE(pic, mimeBytes.length);
      pic.add(mimeBytes);
      _writeUint32BE(pic, 0); // Description
      _writeUint32BE(pic, 0); // Width
      _writeUint32BE(pic, 0); // Height
      _writeUint32BE(pic, 0); // Depth
      _writeUint32BE(pic, 0); // Indexed colors
      _writeUint32BE(pic, coverBytes.length);
      pic.add(coverBytes);
      blocks.add((type: 6, data: pic.toBytes()));
    }
    blocks.addAll(kept);

    final writer = temp.openSync(mode: FileMode.write);
    try {
      writer.writeFromSync(magic);
      for (var i = 0; i < blocks.length; i++) {
        final block = blocks[i];
        final len = block.data.length;
        if (len > 0xFFFFFF) continue;
        final headerByte = ((i == blocks.length - 1) ? 0x80 : 0) | block.type;
        writer.writeFromSync([
          headerByte,
          (len >> 16) & 0xFF,
          (len >> 8) & 0xFF,
          len & 0xFF,
        ]);
        writer.writeFromSync(block.data);
      }
      _copyRemainingSync(reader, writer, audioStart);
      writer.flushSync();
    } finally {
      writer.closeSync();
    }
  } finally {
    reader.closeSync();
  }
  try {
    temp.renameSync(source.path);
    return true;
  } catch (_) {
    if (temp.existsSync()) {
      try {
        temp.deleteSync();
      } catch (_) {}
    }
    return false;
  }
}

bool _writeMp3Id3v24Streaming(
  File source, {
  required String title,
  required String artist,
  required String album,
  required String lyrics,
  Uint8List? coverBytes,
  String? coverMime,
}) {
  final temp = File(
    '${source.path}.${DateTime.now().microsecondsSinceEpoch}.tagtmp',
  );
  final reader = source.openSync();
  try {
    // Skip any existing leading ID3v2 headers.
    var audioStart = 0;
    final fileLen = reader.lengthSync();
    while (audioStart + 10 <= fileLen) {
      reader.setPositionSync(audioStart);
      final hdr = reader.readSync(10);
      if (hdr.length == 10 &&
          hdr[0] == 0x49 &&
          hdr[1] == 0x44 &&
          hdr[2] == 0x33 &&
          hdr[3] <= 4 &&
          hdr[6] < 0x80 &&
          hdr[7] < 0x80 &&
          hdr[8] < 0x80 &&
          hdr[9] < 0x80) {
        final tagSize = _syncSafe(hdr.sublist(6));
        final footer = (hdr[5] & 0x10) != 0 ? 10 : 0;
        final next = audioStart + 10 + tagSize + footer;
        if (next > fileLen) break;
        audioStart = next;
      } else {
        break;
      }
    }

    final frames = BytesBuilder();
    void addTextFrame(String id, String value) {
      if (value.isEmpty) return;
      final encoded = utf8.encode(value);
      final payloadSize = 1 + encoded.length;
      frames.add(ascii.encode(id));
      _writeSyncSafe32(frames, payloadSize);
      frames.add(const [0, 0, 3]); // flags=0, encoding=UTF-8 (3)
      frames.add(encoded);
    }

    addTextFrame('TIT2', title);
    addTextFrame('TPE1', artist);
    addTextFrame('TALB', album);

    if (lyrics.isNotEmpty) {
      final encoded = utf8.encode(lyrics);
      final payloadSize = 1 + 3 + 1 + encoded.length;
      frames.add(ascii.encode('USLT'));
      _writeSyncSafe32(frames, payloadSize);
      frames.add(const [0, 0, 3]); // flags=0, UTF-8
      frames.add(ascii.encode('zho'));
      frames.addByte(0); // empty descriptor terminator
      frames.add(encoded);
    }

    if (coverBytes != null && coverMime != null) {
      final mimeBytes = ascii.encode(coverMime);
      final payloadSize = 1 + mimeBytes.length + 1 + 1 + 1 + coverBytes.length;
      frames.add(ascii.encode('APIC'));
      _writeSyncSafe32(frames, payloadSize);
      frames.add(const [0, 0, 3]); // flags=0, UTF-8
      frames.add(mimeBytes);
      frames.addByte(0); // MIME null terminator
      frames.addByte(3); // Front cover
      frames.addByte(0); // Description null terminator
      frames.add(coverBytes);
    }

    final frameBytes = frames.toBytes();
    final header = BytesBuilder()
      ..add(ascii.encode('ID3'))
      ..add(const [4, 0, 0]); // ID3v2.4, flags=0
    _writeSyncSafe32(header, frameBytes.length);

    final writer = temp.openSync(mode: FileMode.write);
    try {
      writer.writeFromSync(header.toBytes());
      writer.writeFromSync(frameBytes);
      _copyRemainingSync(reader, writer, audioStart);
      writer.flushSync();
    } finally {
      writer.closeSync();
    }
  } finally {
    reader.closeSync();
  }
  try {
    temp.renameSync(source.path);
    return true;
  } catch (_) {
    if (temp.existsSync()) {
      try {
        temp.deleteSync();
      } catch (_) {}
    }
    return false;
  }
}
