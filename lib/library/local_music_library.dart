import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'audio_tags.dart';

const _formats = {
  'mp3',
  'm4a',
  'aac',
  'flac',
  'wav',
  'ogg',
  'opus',
  'aif',
  'aiff',
  'wma',
};
final _digest = RegExp(r'^[a-f0-9]{64}$');

class AudioImport {
  const AudioImport(this.name, this.openRead, {this.originalFile});
  final String name;
  final Stream<List<int>> Function() openRead;
  final File? originalFile;
}

/// 常驻扫描 worker：哈希 + 标签解析都在本隔离区内完成（不嵌套开新 isolate）。
/// 启动消息为 `[主端口, 已知内容哈希快照]`，快照内的文件跳过标签解析。
void _scanWorker(List<dynamic> bootstrap) {
  final main = bootstrap[0] as SendPort;
  final known = (bootstrap[1] as List).cast<String>().toSet();
  final receive = ReceivePort();
  main.send(['ready', receive.sendPort]);
  receive.listen((dynamic message) async {
    if (message is! List || message.length != 2) return;
    final index = message[0] as int;
    final path = message[1] as String;
    String? digest;
    Map<String, dynamic>? tags;
    try {
      final file = File(path);
      digest = (await sha256.bind(file.openRead()).first).toString();
      if (!known.contains(digest)) {
        final parsed = readTagsSync(path, withCover: true);
        final sidecar = await readSidecarLyrics(file);
        tags = {
          'title': parsed.title,
          'artist': parsed.artist,
          'album': parsed.album,
          'lyrics': sidecar.isEmpty ? parsed.lyrics : sidecar,
          'durationMs': parsed.duration.inMilliseconds,
          'cover': parsed.cover,
        };
        known.add(digest);
      }
    } catch (_) {}
    main.send(['result', index, digest, receive.sendPort, tags]);
  });
}

class LocalTrack {
  const LocalTrack._(
    this.digest,
    this.extension,
    this.title,
    this.artist,
    this.album,
    this.lyrics,
    this.durationMs,
    this.favorite,
    this._root,
    this._hasCover, {
    this.source = '',
    this.modifiedMs = 0,
    this.sizeBytes = 0,
  });
  final Uri _root;
  final bool? _hasCover;
  Uri get _coverUri => _root.resolve('covers/$digest.art');
  Uri get coverUri => _coverUri;
  bool get hasCover => _hasCover == true;
  bool get needsMetadataEnrichment =>
      artist.isEmpty || album.isEmpty || lyrics.isEmpty || _hasCover != true;
  Future<Uri?> artwork() async {
    if (_hasCover == false) return null;
    if (_hasCover == true && await File.fromUri(_coverUri).exists()) {
      return _coverUri;
    }
    return LocalMusicLibrary(Directory.fromUri(_root))._readLegacyCover(this);
  }

  final String digest, extension, title, artist, album, lyrics;
  final int durationMs;
  final bool favorite;
  final String source;
  final int modifiedMs, sizeBytes;
  String get id => 'local:$digest';

  Map<String, dynamic> toJson() => {
    'digest': digest,
    'extension': extension,
    'title': title,
    'artist': artist,
    'album': album,
    'lyrics': lyrics,
    'durationMs': durationMs,
    'favorite': favorite,
    'hasCover': ?_hasCover,
    if (source.isNotEmpty) ...{
      'source': source,
      'modified': modifiedMs,
      'size': sizeBytes,
    },
  };

  factory LocalTrack._read(dynamic value, Uri root) {
    if (value is! Map ||
        value['digest'] is! String ||
        !_digest.hasMatch(value['digest']) ||
        !_formats.contains(value['extension']) ||
        value['durationMs'] is! int ||
        value['durationMs'] < 0 ||
        value['favorite'] is! bool ||
        (value['lyrics'] != null && value['lyrics'] is! String) ||
        ['title', 'artist', 'album'].any((key) => value[key] is! String)) {
      throw const FormatException('本机曲库索引损坏');
    }
    return LocalTrack._(
      value['digest'],
      value['extension'],
      repairTagText(value['title']),
      repairTagText(value['artist']),
      repairTagText(value['album']),
      repairTagText(value['lyrics'] as String? ?? ''),
      value['durationMs'],
      value['favorite'],
      root,
      value['hasCover'] is bool ? value['hasCover'] : null,
      source: value['source'] is String ? value['source'] : '',
      modifiedMs: value['modified'] is int ? value['modified'] : 0,
      sizeBytes: value['size'] is int ? value['size'] : 0,
    );
  }

  Map<String, dynamic> get song => {
    'id': id,
    'name': title,
    'ar': [
      {'name': artist},
    ],
    'al': {'name': album},
    'dt': durationMs,
    'local': true,
    'hasCover': _hasCover == true,
  };
}

class LocalPlaylist {
  const LocalPlaylist._(this.pid, this.name, this.digests, this.createdAt);
  final String pid, name;
  final List<String> digests;
  final int createdAt;
  String get id => LocalMusicLibrary.playlistId(pid);

  Map<String, dynamic> toJson() => {
    'pid': pid,
    'name': name,
    'digests': digests,
    'createdAt': createdAt,
  };

  factory LocalPlaylist._read(dynamic value) {
    if (value is! Map ||
        value['pid'] is! String ||
        !LocalMusicLibrary._pid.hasMatch(value['pid']) ||
        value['name'] is! String ||
        (value['name'] as String).trim().isEmpty ||
        value['digests'] is! List ||
        (value['digests'] as List).any(
          (digest) => digest is! String || !_digest.hasMatch(digest),
        ) ||
        value['createdAt'] is! int) {
      throw const FormatException('本机歌单索引损坏');
    }
    return LocalPlaylist._(value['pid'], (value['name'] as String).trim(), [
      for (final digest in value['digests'] as List) digest as String,
    ], value['createdAt']);
  }
}

class LocalFolder {
  const LocalFolder._(this.fid, this.name, this.digests, this.createdAt);
  final String fid, name;
  final List<String> digests;
  final int createdAt;

  Map<String, dynamic> toJson() => {
    'fid': fid,
    'name': name,
    'digests': digests,
    'createdAt': createdAt,
  };

  factory LocalFolder._read(dynamic value) {
    if (value is! Map ||
        value['fid'] is! String ||
        !LocalMusicLibrary._pid.hasMatch(value['fid']) ||
        value['name'] is! String ||
        (value['name'] as String).trim().isEmpty ||
        value['digests'] is! List ||
        (value['digests'] as List).any(
          (digest) => digest is! String || !_digest.hasMatch(digest),
        ) ||
        value['createdAt'] is! int) {
      throw const FormatException('本机文件夹索引损坏');
    }
    return LocalFolder._(value['fid'], (value['name'] as String).trim(), [
      for (final digest in value['digests'] as List) digest as String,
    ], value['createdAt']);
  }
}

class LocalMusicLibrary {
  LocalMusicLibrary(this.directory);
  final Directory directory;
  static const all = 'local:library', favorites = 'local:favorites';
  static const localOwner = 'local';
  static String playlistId(String pid) => 'local:playlist:$pid';
  static final _pid = RegExp(r'^[a-f0-9]{12}$');
  static final _pending = <String, Future<void>>{};
  static final _random = Random.secure();
  Uri get _root => directory.absolute.uri;
  File get _index => File.fromUri(_root.resolve('library.json'));
  File get _playlists => File.fromUri(_root.resolve('playlists.json'));
  File get _folders => File.fromUri(_root.resolve('folders.json'));
  Directory get _media => Directory.fromUri(_root.resolve('media/'));
  File _file(LocalTrack track) =>
      File.fromUri(_media.uri.resolve('${track.digest}.${track.extension}'));
  String _temporary() =>
      '.${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}.tmp';

  Future<T> _serialized<T>(Future<T> Function() action) {
    final key = _root.toString();
    final task = (_pending[key] ?? Future<void>.value()).then((_) => action());
    final barrier = task.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pending[key] = barrier;
    barrier.then((_) {
      if (identical(_pending[key], barrier)) _pending.remove(key);
    });
    return task;
  }

  Future<List<LocalTrack>> _read() async {
    if (!await _index.exists()) return [];
    final document = jsonDecode(await _index.readAsString());
    if (document is! Map ||
        document['schema'] != 1 ||
        document['tracks'] is! List) {
      throw const FormatException('不支持的本机曲库格式');
    }
    return (document['tracks'] as List)
        .map((item) => LocalTrack._read(item, _root))
        .toList();
  }

  Future<void> _save(List<LocalTrack> tracks) async {
    await directory.create(recursive: true);
    final stage = File.fromUri(_root.resolve(_temporary()));
    try {
      await stage.writeAsString(
        jsonEncode({
          'schema': 1,
          'tracks': tracks.map((track) => track.toJson()).toList(),
        }),
        flush: true,
      );
      await stage.rename(_index.path);
    } finally {
      if (await stage.exists()) await stage.delete();
    }
  }

  Future<LocalTrack> importFile(
    File source, {
    String? title,
    String artist = '',
    String album = '',
    String lyrics = '',
    Duration duration = Duration.zero,
  }) => importAudio(
    source.uri.pathSegments.last,
    source.openRead,
    title: title,
    artist: artist,
    album: album,
    lyrics: lyrics,
    duration: duration,
    originalFile: source,
  );

  Future<LocalTrack> importAudio(
    String name,
    Stream<List<int>> Function() openRead, {
    String? title,
    String artist = '',
    String album = '',
    String lyrics = '',
    Duration duration = Duration.zero,
    File? originalFile,
  }) async => (await _importAudio(
    AudioImport(name, openRead, originalFile: originalFile),
    title: title,
    artist: artist,
    album: album,
    lyrics: lyrics,
    duration: duration,
  )).track;

  Future<({int added, int duplicates, int failed})> importAudioFiles(
    List<AudioImport> files, {
    void Function(int done, int total, String name)? onProgress,
  }) async {
    var added = 0, duplicates = 0, failed = 0;
    for (final (index, file) in files.indexed) {
      onProgress?.call(index, files.length, file.name);
      try {
        final result = await _importAudio(file);
        if (result.added) {
          added++;
        } else {
          duplicates++;
        }
      } on Exception {
        failed++;
      }
    }
    return (added: added, duplicates: duplicates, failed: failed);
  }

  Future<({LocalTrack track, bool added})> _importAudio(
    AudioImport file, {
    String? title,
    String artist = '',
    String album = '',
    String lyrics = '',
    Duration duration = Duration.zero,
  }) => _serialized(() async {
    final name = file.name;
    final dot = name.lastIndexOf('.');
    final extension = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (!_formats.contains(extension) || duration.isNegative) {
      throw const FormatException('不支持的音频格式或时长');
    }
    final tracks = await _read();
    await _media.create(recursive: true);
    final stage = File.fromUri(_media.uri.resolve(_temporary()));
    try {
      final sink = stage.openWrite();
      try {
        await sink.addStream(file.openRead());
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (await stage.length() == 0) throw const FormatException('音频文件为空');
      final hash = (await sha256.bind(stage.openRead()).single).toString();
      final index = tracks.indexWhere((track) => track.digest == hash);
      final existing = index < 0 ? null : tracks[index];
      final needLyrics = existing?.lyrics.isNotEmpty != true && lyrics.isEmpty;
      final needCover =
          existing == null ||
          existing._hasCover != true ||
          !await File.fromUri(existing._coverUri).exists();
      final sidecar = needLyrics && file.originalFile != null
          ? await readSidecarLyrics(file.originalFile!)
          : '';
      final tags = needCover || (needLyrics && sidecar.isEmpty)
          ? await tagsFromFile(stage, withCover: needCover)
          : emptyTags;
      final readLyrics = lyrics.isNotEmpty
          ? lyrics
          : sidecar.isNotEmpty
          ? sidecar
          : tags.lyrics;
      final LocalTrack track;
      if (existing == null) {
        final parsedName = parseFilenameMetadata(name);
        final resolvedTitle = title?.trim().isNotEmpty == true
            ? title!.trim()
            : tags.title.isNotEmpty
            ? tags.title
            : parsedName.title.isNotEmpty
            ? parsedName.title
            : name.substring(0, dot);
        final resolvedArtist = artist.trim().isNotEmpty
            ? artist.trim()
            : tags.artist.isNotEmpty
            ? tags.artist
            : (tags.title.isEmpty && (title?.trim().isEmpty ?? true))
            ? parsedName.artist
            : '';
        track = LocalTrack._(
          hash,
          extension,
          resolvedTitle,
          resolvedArtist,
          album.trim().isEmpty ? tags.album : album.trim(),
          readLyrics,
          (duration == Duration.zero ? tags.duration : duration).inMilliseconds,
          false,
          _root,
          tags.cover != null,
        );
      } else if (existing.source.isNotEmpty ||
          tags.cover != null ||
          (existing.lyrics.isEmpty && readLyrics.isNotEmpty)) {
        track = LocalTrack._read({
          ...existing.toJson(),
          'lyrics': existing.lyrics.isEmpty ? readLyrics : existing.lyrics,
          if (tags.cover != null) 'hasCover': true,
          'source': '',
          'modified': 0,
          'size': 0,
        }, _root);
      } else {
        track = existing;
      }
      final destination = _file(track);
      if (!await destination.exists()) await stage.rename(destination.path);
      if (tags.cover != null) await _writeCover(track, tags.cover!);
      if (existing == null) {
        await _save([...tracks, track]);
      } else if (!identical(existing, track)) {
        tracks[index] = track;
        await _save(tracks);
      }
      return (track: track, added: existing == null);
    } finally {
      if (await stage.exists()) await stage.delete();
    }
  });

  static bool supportsExtension(String path) {
    final dot = path.lastIndexOf('.');
    return dot > 0 && _formats.contains(path.substring(dot + 1).toLowerCase());
  }

  Future<void> _collectAudio(
    Directory dir,
    List<File> out, {
    void Function(int found, String name)? onFound,
  }) async {
    List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } catch (_) {
      return;
    }
    for (final entity in entries) {
      if (entity is File) {
        if (supportsExtension(entity.path)) {
          out.add(entity);
          onFound?.call(out.length, entity.path);
        }
      } else if (entity is Directory) {
        await _collectAudio(entity, out, onFound: onFound);
      }
    }
  }

  /// 递归扫描 [root] 下的音频文件：先按来源路径+修改时间+大小增量比对，
  /// 未变文件零读取直接跳过；其余进多核隔离进程池并行哈希并解析标签，
  /// 按内容去重后原地索引（不复制音频），索引每 64 首批量落盘。
  Future<({int added, int skipped})> scanDirectory(
    Directory root, {
    void Function(int done, int total, String name)? onProgress,
    bool Function()? keepGoing,
    int? workers,
  }) async {
    final files = <File>[];
    await _collectAudio(
      root,
      files,
      onFound: (found, path) => onProgress?.call(found, 0, path),
    );
    final indexed = await _serialized(() async {
      final tracks = await _read();
      return (
        digests: tracks.map((track) => track.digest).toSet(),
        bySource: {
          for (final track in tracks)
            if (track.source.isNotEmpty)
              track.source.toLowerCase(): (track.modifiedMs, track.sizeBytes),
        },
      );
    });
    final digests = indexed.digests;
    var done = 0, added = 0, skipped = 0;
    final todo = <File>[];
    for (final file in files) {
      if (keepGoing != null && !keepGoing()) break;
      FileStat? stat;
      try {
        stat = await file.stat();
      } catch (_) {
        stat = null;
      }
      final remembered = stat == null
          ? null
          : indexed.bySource[file.path.toLowerCase()];
      if (remembered != null &&
          remembered.$1 == stat!.modified.millisecondsSinceEpoch &&
          remembered.$2 == stat.size) {
        skipped++;
        done++;
        if (done % 64 == 0) {
          onProgress?.call(done, files.length, file.uri.pathSegments.last);
        }
        continue;
      }
      todo.add(file);
    }
    final buffer = <LocalTrack>[];
    Future<void> flush({bool force = false}) async {
      if (buffer.isEmpty || (!force && buffer.length < 64)) return;
      final batch = buffer.toList(growable: false);
      buffer.clear();
      await _serialized(() async {
        final tracks = await _read();
        final seen = tracks.map((track) => track.digest).toSet();
        for (final track in batch) {
          if (seen.add(track.digest)) tracks.add(track);
        }
        await _save(tracks);
      });
    }

    final pending = <Future<void>>[];
    await _scanPool(
      [for (final file in todo) file.path],
      digests,
      (index, digest, tags) {
        Future<void> finish() async {
          final file = todo[index];
          if (digest == null || tags == null || digests.contains(digest)) {
            skipped++;
          } else {
            digests.add(digest);
            try {
              buffer.add(await _commit(file, digest, tags));
              added++;
            } catch (_) {
              skipped++;
            }
          }
          onProgress?.call(++done, files.length, file.uri.pathSegments.last);
          await flush();
        }

        pending.add(finish());
      },
      keepGoing: keepGoing,
      overrideWorkers: workers,
    );
    await Future.wait(pending);
    await flush(force: true);
    return (added: added, skipped: skipped);
  }

  /// 原地索引：不复制音频，只记录来源路径与元数据（播放时直接读原文件）。
  Future<LocalTrack> _commit(
    File source,
    String digest,
    Map<String, dynamic> tags,
  ) async {
    final name = source.uri.pathSegments.last;
    final dot = name.lastIndexOf('.');
    final extension = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (!_formats.contains(extension)) {
      throw const FormatException('不支持的音频格式');
    }
    final stat = await source.stat();
    if (stat.size == 0) throw const FormatException('音频文件为空');
    final cover = tags['cover'] as List<int>?;
    final rawTitle = (tags['title'] as String).trim();
    final rawArtist = (tags['artist'] as String).trim();
    final parsedName = parseFilenameMetadata(name);
    final resolvedTitle = rawTitle.isNotEmpty
        ? rawTitle
        : parsedName.title.isNotEmpty
        ? parsedName.title
        : name.substring(0, dot);
    final resolvedArtist = rawArtist.isNotEmpty
        ? rawArtist
        : (rawTitle.isEmpty ? parsedName.artist : '');
    final track = LocalTrack._(
      digest,
      extension,
      resolvedTitle,
      resolvedArtist,
      tags['album'] as String,
      tags['lyrics'] as String,
      tags['durationMs'] as int,
      false,
      _root,
      cover != null,
      source: source.path,
      modifiedMs: stat.modified.millisecondsSinceEpoch,
      sizeBytes: stat.size,
    );
    if (cover != null) await _writeCover(track, cover);
    return track;
  }

  Future<void> _scanPool(
    List<String> paths,
    Set<String> knownDigests,
    void Function(int index, String? digest, Map<String, dynamic>? tags)
    onResult, {
    bool Function()? keepGoing,
    int? overrideWorkers,
  }) async {
    if (paths.isEmpty) return;
    final workers =
        overrideWorkers ?? (Platform.numberOfProcessors >= 8 ? 4 : 2);
    final port = RawReceivePort();
    final completer = Completer<void>();
    final idle = <SendPort>[];
    final isolates = <Isolate>[];
    var next = 0, finished = 0;
    void dispatch() {
      while (idle.isNotEmpty && next < paths.length) {
        if (keepGoing != null && !keepGoing()) {
          if (!completer.isCompleted) completer.complete();
          return;
        }
        idle.removeLast().send([next, paths[next]]);
        next++;
      }
    }

    port.handler = (dynamic message) {
      if (message is! List || message.isEmpty) return;
      if (message.first == 'ready') {
        idle.add(message[1] as SendPort);
        dispatch();
      } else if (message.first == 'result') {
        onResult(
          message[1] as int,
          message[2] as String?,
          message[4] as Map<String, dynamic>?,
        );
        if (++finished >= paths.length) {
          if (!completer.isCompleted) completer.complete();
          return;
        }
        final reply = message[3] as SendPort;
        if (keepGoing != null && !keepGoing()) {
          if (!completer.isCompleted) completer.complete();
          return;
        }
        if (next < paths.length) {
          reply.send([next, paths[next]]);
          next++;
        } else {
          idle.add(reply);
        }
      }
    };
    try {
      final snapshot = knownDigests.toList(growable: false);
      for (var index = 0; index < workers; index++) {
        isolates.add(
          await Isolate.spawn(_scanWorker, [port.sendPort, snapshot]),
        );
      }
      await completer.future;
    } finally {
      for (final isolate in isolates) {
        isolate.kill();
      }
      port.close();
    }
  }

  Future<List<LocalTrack>> tracks({
    String search = '',
    bool favoritesOnly = false,
  }) => _serialized(() async {
    final term = search.trim().toLowerCase();
    return (await _read())
        .where(
          (track) =>
              (!favoritesOnly || track.favorite) &&
              [
                track.title,
                track.artist,
                track.album,
              ].any((text) => text.toLowerCase().contains(term)),
        )
        .toList(growable: false);
  });

  Future<bool> setFavorite(String id, bool value) => _serialized(() async {
    final tracks = await _read();
    final index = tracks.indexWhere((track) => track.id == id);
    if (index < 0) return false;
    final old = tracks[index];
    if (old.favorite != value) {
      tracks[index] = LocalTrack._read({
        ...old.toJson(),
        'favorite': value,
      }, _root);
      await _save(tracks);
    }
    return true;
  });

  /// Removes a track from the local music index, all local playlists, and
  /// cleans up any app-managed copy/cached cover without deleting the user's
  /// original external audio file.
  Future<bool> deleteTrack(String id) => _serialized(() async {
    final tracks = await _read();
    final index = tracks.indexWhere((track) => track.id == id);
    if (index < 0) return false;
    final removed = tracks.removeAt(index);
    await _save(tracks);
    final playlists = await _readPlaylists();
    var playlistsChanged = false;
    final updated = <LocalPlaylist>[];
    for (final list in playlists) {
      if (list.digests.contains(removed.digest)) {
        playlistsChanged = true;
        updated.add(
          _replace(
            list,
            digests: list.digests
                .where((digest) => digest != removed.digest)
                .toList(),
          ),
        );
      } else {
        updated.add(list);
      }
    }
    if (playlistsChanged) await _savePlaylists(updated);
    final folders = await _readFolders();
    var foldersChanged = false;
    final updatedFolders = <LocalFolder>[];
    for (final folder in folders) {
      if (folder.digests.contains(removed.digest)) {
        foldersChanged = true;
        updatedFolders.add(
          _replaceFolder(
            folder,
            digests: folder.digests
                .where((digest) => digest != removed.digest)
                .toList(),
          ),
        );
      } else {
        updatedFolders.add(folder);
      }
    }
    if (foldersChanged) await _saveFolders(updatedFolders);
    final managedCopy = _file(removed);
    final sourcePath = removed.source.isEmpty
        ? null
        : File(removed.source).absolute.path;
    final cleanupTargets = <File>[
      if (sourcePath == null || managedCopy.absolute.path != sourcePath)
        managedCopy,
      File.fromUri(removed._coverUri),
    ];
    for (final file in cleanupTargets) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    return true;
  });

  Future<LocalTrack?> track(String id) => _serialized(
    () async => (await _read()).where((item) => item.id == id).firstOrNull,
  );

  /// Updates cached local metadata (title, artist, album, lyrics, cover art)
  /// without modifying the user's original external audio file.
  Future<LocalTrack?> updateTrackMetadata(
    String id, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    List<int>? coverBytes,
    bool overwriteExisting = false,
  }) => _serialized(() async {
    final tracks = await _read();
    final index = tracks.indexWhere((track) => track.id == id);
    if (index < 0) return null;
    final old = tracks[index];
    final nextTitle =
        (title != null &&
            title.trim().isNotEmpty &&
            (overwriteExisting || old.title.trim().isEmpty))
        ? title.trim()
        : old.title;
    final nextArtist =
        (artist != null &&
            artist.trim().isNotEmpty &&
            (overwriteExisting || old.artist.trim().isEmpty))
        ? artist.trim()
        : old.artist;
    final nextAlbum =
        (album != null &&
            album.trim().isNotEmpty &&
            (overwriteExisting || old.album.trim().isEmpty))
        ? album.trim()
        : old.album;
    final nextLyrics =
        (lyrics != null &&
            lyrics.trim().isNotEmpty &&
            (overwriteExisting || old.lyrics.trim().isEmpty))
        ? lyrics.trim()
        : old.lyrics;
    final writeCover =
        coverBytes != null &&
        coverBytes.isNotEmpty &&
        isSupportedImageBytes(coverBytes) &&
        (overwriteExisting ||
            old._hasCover != true ||
            !await File.fromUri(old._coverUri).exists());
    final nextHasCover = writeCover ? true : old._hasCover;

    final updated = LocalTrack._read({
      ...old.toJson(),
      'title': nextTitle,
      'artist': nextArtist,
      'album': nextAlbum,
      'lyrics': nextLyrics,
      'hasCover': ?nextHasCover,
    }, _root);
    if (writeCover) {
      await _writeCover(updated, coverBytes);
    }
    if (nextTitle != old.title ||
        nextArtist != old.artist ||
        nextAlbum != old.album ||
        nextLyrics != old.lyrics ||
        nextHasCover != old._hasCover ||
        writeCover) {
      tracks[index] = updated;
      await _save(tracks);
    }
    return updated;
  });

  /// 补读旧索引中遗漏的歌词，只处理用户正在打开的曲目。
  Future<String?> lyricsFor(String id) => _serialized(() async {
    final tracks = await _read();
    final index = tracks.indexWhere((track) => track.id == id);
    if (index < 0) return null;
    final track = tracks[index];
    if (track.lyrics.isNotEmpty) return track.lyrics;
    final uri = await audioUri(track);
    if (uri == null) return '';
    final file = File.fromUri(uri);
    final sidecar = track.source.isEmpty ? '' : await readSidecarLyrics(file);
    final lyrics = sidecar.isEmpty
        ? (await tagsFromFile(file)).lyrics
        : sidecar;
    if (lyrics.isNotEmpty) {
      tracks[index] = LocalTrack._read({
        ...track.toJson(),
        'lyrics': lyrics,
      }, _root);
      await _save(tracks);
    }
    return lyrics;
  });

  Future<List<LocalPlaylist>> _readPlaylists() async {
    if (!await _playlists.exists()) return [];
    final document = jsonDecode(await _playlists.readAsString());
    if (document is! Map ||
        document['schema'] != 1 ||
        document['playlists'] is! List) {
      throw const FormatException('不支持的本机歌单格式');
    }
    return (document['playlists'] as List).map(LocalPlaylist._read).toList();
  }

  Future<void> _savePlaylists(List<LocalPlaylist> playlists) async {
    final stage = File.fromUri(_root.resolve(_temporary()));
    try {
      await stage.writeAsString(
        jsonEncode({
          'schema': 1,
          'playlists': playlists.map((list) => list.toJson()).toList(),
        }),
        flush: true,
      );
      await stage.rename(_playlists.path);
    } finally {
      if (await stage.exists()) await stage.delete();
    }
  }

  String _generatePid() => List.generate(
    6,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  LocalPlaylist _replace(
    LocalPlaylist list, {
    String? name,
    List<String>? digests,
  }) => LocalPlaylist._(
    list.pid,
    name?.trim() ?? list.name,
    digests ?? list.digests,
    list.createdAt,
  );

  Future<List<LocalPlaylist>> playlists() =>
      _serialized(() => _readPlaylists());

  Future<LocalPlaylist> createPlaylist(String name) => _serialized(() async {
    final title = name.trim();
    if (title.isEmpty) throw const FormatException('请输入歌单名称');
    final lists = await _readPlaylists();
    var pid = _generatePid();
    while (lists.any((list) => list.pid == pid)) {
      pid = _generatePid();
    }
    final created = LocalPlaylist._(
      pid,
      title,
      const [],
      DateTime.now().millisecondsSinceEpoch,
    );
    await _savePlaylists([...lists, created]);
    return created;
  });

  Future<bool> renamePlaylist(String pid, String name) => _serialized(() async {
    final title = name.trim();
    if (title.isEmpty) return false;
    final lists = await _readPlaylists();
    final index = lists.indexWhere((list) => list.pid == pid);
    if (index < 0) return false;
    lists[index] = _replace(lists[index], name: title);
    await _savePlaylists(lists);
    return true;
  });

  Future<bool> deletePlaylist(String pid) => _serialized(() async {
    final lists = await _readPlaylists();
    final kept = lists.where((list) => list.pid != pid).toList();
    if (kept.length == lists.length) return false;
    await _savePlaylists(kept);
    return true;
  });

  String? _digestOf(String trackId) {
    final digest = trackId.startsWith('local:')
        ? trackId.substring('local:'.length)
        : trackId;
    return _digest.hasMatch(digest) ? digest : null;
  }

  Future<bool> addToPlaylist(String pid, String trackId) => _serialized(
    () async {
      final digest = _digestOf(trackId);
      if (digest == null) return false;
      final lists = await _readPlaylists();
      final index = lists.indexWhere((list) => list.pid == pid);
      if (index < 0) return false;
      if (!(await _read()).any((track) => track.digest == digest)) return false;
      final list = lists[index];
      if (list.digests.contains(digest)) return true;
      lists[index] = _replace(list, digests: [...list.digests, digest]);
      await _savePlaylists(lists);
      return true;
    },
  );

  Future<bool> removeFromPlaylist(String pid, String trackId) =>
      _serialized(() async {
        final digest = _digestOf(trackId);
        if (digest == null) return false;
        final lists = await _readPlaylists();
        final index = lists.indexWhere((list) => list.pid == pid);
        if (index < 0) return false;
        final list = lists[index];
        if (!list.digests.contains(digest)) return false;
        lists[index] = _replace(
          list,
          digests: list.digests.where((item) => item != digest).toList(),
        );
        await _savePlaylists(lists);
        return true;
      });

  Future<List<LocalTrack>> playlistTracks(String pid) => _serialized(() async {
    final list = (await _readPlaylists())
        .where((item) => item.pid == pid)
        .firstOrNull;
    if (list == null) return [];
    final byDigest = {for (final track in await _read()) track.digest: track};
    return [for (final digest in list.digests) ?byDigest[digest]];
  });

  Future<List<LocalFolder>> _readFolders() async {
    if (!await _folders.exists()) return [];
    final document = jsonDecode(await _folders.readAsString());
    if (document is! Map ||
        document['schema'] != 1 ||
        document['folders'] is! List) {
      throw const FormatException('不支持的本机文件夹格式');
    }
    return (document['folders'] as List).map(LocalFolder._read).toList();
  }

  Future<void> _saveFolders(List<LocalFolder> folders) async {
    await directory.create(recursive: true);
    final stage = File.fromUri(_root.resolve(_temporary()));
    try {
      await stage.writeAsString(
        jsonEncode({
          'schema': 1,
          'folders': folders.map((folder) => folder.toJson()).toList(),
        }),
        flush: true,
      );
      await stage.rename(_folders.path);
    } finally {
      if (await stage.exists()) await stage.delete();
    }
  }

  LocalFolder _replaceFolder(
    LocalFolder folder, {
    String? name,
    List<String>? digests,
  }) => LocalFolder._(
    folder.fid,
    name?.trim() ?? folder.name,
    digests ?? folder.digests,
    folder.createdAt,
  );

  Future<List<LocalFolder>> folders() => _serialized(() => _readFolders());

  Future<LocalFolder> createFolder(String name) => _serialized(() async {
    final title = name.trim();
    if (title.isEmpty) throw const FormatException('请输入文件夹名称');
    final list = await _readFolders();
    var fid = _generatePid();
    while (list.any((folder) => folder.fid == fid)) {
      fid = _generatePid();
    }
    final created = LocalFolder._(
      fid,
      title,
      const [],
      DateTime.now().millisecondsSinceEpoch,
    );
    await _saveFolders([...list, created]);
    return created;
  });

  Future<bool> renameFolder(String fid, String name) => _serialized(() async {
    final title = name.trim();
    if (title.isEmpty) return false;
    final list = await _readFolders();
    final index = list.indexWhere((folder) => folder.fid == fid);
    if (index < 0) return false;
    list[index] = _replaceFolder(list[index], name: title);
    await _saveFolders(list);
    return true;
  });

  Future<bool> deleteFolder(String fid) => _serialized(() async {
    final list = await _readFolders();
    final kept = list.where((folder) => folder.fid != fid).toList();
    if (kept.length == list.length) return false;
    await _saveFolders(kept);
    return true;
  });

  Future<int> addTracksToFolder(String fid, Iterable<String> trackIds) =>
      _serialized(() async {
        final list = await _readFolders();
        final index = list.indexWhere((folder) => folder.fid == fid);
        if (index < 0) return 0;
        final known = {for (final track in await _read()) track.digest};
        final folder = list[index];
        final merged = [...folder.digests];
        var added = 0;
        for (final id in trackIds) {
          final digest = _digestOf(id);
          if (digest == null || !known.contains(digest)) continue;
          if (!merged.contains(digest)) {
            merged.add(digest);
            added++;
          }
        }
        if (added > 0) {
          list[index] = _replaceFolder(folder, digests: merged);
          await _saveFolders(list);
        }
        return added;
      });

  Future<bool> removeFromFolder(String fid, String trackId) =>
      _serialized(() async {
        final digest = _digestOf(trackId);
        if (digest == null) return false;
        final list = await _readFolders();
        final index = list.indexWhere((folder) => folder.fid == fid);
        if (index < 0) return false;
        final folder = list[index];
        if (!folder.digests.contains(digest)) return false;
        list[index] = _replaceFolder(
          folder,
          digests: folder.digests.where((item) => item != digest).toList(),
        );
        await _saveFolders(list);
        return true;
      });

  Future<Uri?> audioUri(LocalTrack track) async {
    if (track.source.isNotEmpty) {
      final source = File(track.source);
      if (await source.exists()) return source.absolute.uri;
    }
    final file = _file(track);
    return await file.exists() ? file.absolute.uri : null;
  }

  Future<void> _writeCover(LocalTrack track, List<int> bytes) async {
    final output = File.fromUri(track._coverUri);
    await output.parent.create(recursive: true);
    final stage = File.fromUri(output.parent.uri.resolve(_temporary()));
    try {
      await stage.writeAsBytes(bytes, flush: true);
      await stage.rename(output.path);
    } finally {
      if (await stage.exists()) await stage.delete();
    }
  }

  /// 清理旧版本「复制入库」留在应用数据目录的音频副本：
  /// 源文件仍在时直接删除副本，音乐保持原盘原地存放。返回释放的字节数。
  Future<int> pruneCopies() => _serialized(() async {
    final tracks = await _read();
    var freed = 0;
    for (final track in tracks) {
      if (track.source.isEmpty) continue;
      final source = File(track.source);
      if (!await source.exists()) continue;
      final copy = _file(track);
      try {
        if (await copy.exists()) {
          freed += await copy.length();
          await copy.delete();
        }
      } catch (_) {}
    }
    return freed;
  });

  Future<Uri?> _readLegacyCover(LocalTrack track) => _serialized(() async {
    final tracks = await _read();
    final index = tracks.indexWhere((item) => item.id == track.id);
    if (index < 0) return null;
    final current = tracks[index];
    if (current._hasCover == false) return null;
    if (current._hasCover == true &&
        await File.fromUri(current._coverUri).exists()) {
      return current._coverUri;
    }
    final media = _file(current);
    if (!await media.exists() && current.source.isNotEmpty) {
      final source = File(current.source);
      if (!await source.exists()) return null;
      final bytes = (await tagsFromFile(source, withCover: true)).cover;
      if (bytes != null) await _writeCover(current, bytes);
      tracks[index] = LocalTrack._read({
        ...current.toJson(),
        'hasCover': bytes != null,
      }, _root);
      await _save(tracks);
      return bytes == null ? null : current._coverUri;
    }
    if (!await media.exists()) return null;
    final bytes = (await tagsFromFile(media, withCover: true)).cover;
    if (bytes != null) await _writeCover(current, bytes);
    tracks[index] = LocalTrack._read({
      ...current.toJson(),
      'hasCover': bytes != null,
    }, _root);
    await _save(tracks);
    return bytes == null ? null : current._coverUri;
  });
}
