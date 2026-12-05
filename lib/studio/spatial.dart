import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// 离线「空间补算」：ffmpeg 解码 + aonia_dsp 渲染为 16-bit WAV。
///
/// 结果按曲目缓存到 `<support>/spatial-cache`，同一首只算一次。
/// 单线程队列：播放需要的曲目可插队，歌单其余曲目在后台依次补算。
class SpatialProcessor extends ChangeNotifier {
  SpatialProcessor(this.directory);

  final Directory directory;
  static const _formatVersion = 'v1';
  static const _cacheLimit = 6 * 1024 * 1024 * 1024;
  static const _maxSource = 96 * 1024 * 1024;

  late final Directory _cache = Directory.fromUri(
    directory.absolute.uri.resolve('spatial-cache/'),
  );
  final _queue = <_Job>[];
  final _jobs = <String, _Job>{};
  _Job? _active;
  Process? _process;
  String? _dsp, _ffmpeg;
  bool _enabled = false, _closed = false, _draining = false, _cleaned = false;
  String? _issue;
  int _remaining = 0, _completed = 0;

  bool get enabled => _enabled;
  bool get supported => Platform.isWindows;
  String? get issue => _issue;
  bool get busy => _active != null || _queue.isNotEmpty;

  String get statusText {
    if (!supported) return '仅支持桌面端';
    if (_issue != null) return _issue!;
    if (_remaining > 0) return '正在后台补算 · 剩余 $_remaining 首';
    if (_enabled) {
      return _completed > 0 ? '已补算 $_completed 首' : '已开启 · 播放时自动补算';
    }
    return '离线重构声场与层次';
  }

  void setEnabled(bool value) {
    if (_closed || _enabled == value) return;
    _enabled = value;
    _completed = 0;
    _issue = null;
    if (!value) _abort();
    _update();
  }

  /// 播放路径调用：没有缓存时插队渲染并等待结果。
  Future<File?> ensure({
    required String remoteId,
    required String level,
    required Future<String?> Function() source,
    required Future<String> Function() url,
  }) async {
    if (!_enabled || _closed) return null;
    if (!_tools()) return null;
    final target = _file(remoteId, level);
    if (await _valid(target)) return target;
    return _enqueue(
      remoteId,
      level,
      source,
      url,
      priority: true,
    ).done.future;
  }

  /// 后台预补算：只入队，不等待。
  void prefetch({
    required String remoteId,
    required String level,
    required Future<String?> Function() source,
    required Future<String> Function() url,
  }) {
    if (!_enabled || _closed || !_tools()) return;
    if (_file(remoteId, level).existsSync()) return;
    _enqueue(remoteId, level, source, url, priority: false);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _abort();
  }

  _Job _enqueue(
    String remoteId,
    String level,
    Future<String?> Function() source,
    Future<String> Function() url, {
    required bool priority,
  }) {
    final key = _key(remoteId, level);
    final existing = _jobs[key];
    if (existing != null) {
      if (priority) {
        final index = _queue.indexOf(existing);
        if (index > 0) _queue.insert(0, _queue.removeAt(index));
      }
      return existing;
    }
    final job = _Job(key, remoteId, level, source, url);
    _jobs[key] = job;
    priority ? _queue.insert(0, job) : _queue.add(job);
    _remaining = _queue.length + (_active == null ? 0 : 1);
    _update();
    if (!_draining) unawaited(_drain());
    return job;
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_enabled && !_closed && _queue.isNotEmpty) {
        final job = _active = _queue.removeAt(0);
        _jobs.remove(job.key);
        _remaining = _queue.length + 1;
        _update();
        File? file;
        try {
          file = await _render(job);
        } catch (_) {
          file = null;
        }
        if (!job.done.isCompleted) job.done.complete(file);
        if (file != null) _completed++;
        _active = null;
        _remaining = _queue.length;
        _update();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      _draining = false;
      _active = null;
      _remaining = _queue.length;
      _update();
    }
  }

  Future<File?> _render(_Job job) async {
    final target = _file(job.remoteId, job.level);
    if (await _valid(target)) return target;
    await _cache.create(recursive: true);
    if (!_cleaned) {
      _cleaned = true;
      await _cleanStages();
    }
    File? temporary;
    final stage = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      String? input = await job.source();
      if (input == null) {
        final address = Uri.parse(await job.url());
        temporary = File('${_cache.path}${Platform.pathSeparator}${job.key}.download');
        await _download(address, temporary);
        input = temporary.path;
      }
      final process = _process = await Process.start(_dsp!, [
        input,
        stage.path,
        '--ffmpeg',
        _ffmpeg!,
      ]);
      final stdout = process.stdout.drain<void>();
      final stderr = process.stderr.drain<void>();
      final code = await process.exitCode;
      await Future.wait([stdout, stderr]);
      _process = null;
      if (_closed || !_enabled || code != 0) {
        await _delete(stage);
        return null;
      }
      if (await stage.length() < 1024) {
        await _delete(stage);
        return null;
      }
      await stage.rename(target.path);
      await _prune(target);
      return target;
    } finally {
      _process = null;
      await _delete(stage);
      if (temporary != null) await _delete(temporary);
    }
  }

  Future<void> _download(Uri address, File target) async {
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', address))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('音频下载失败', uri: address);
      }
      final declared = response.contentLength;
      if (declared != null && declared > _maxSource) {
        throw HttpException('音频过大', uri: address);
      }
      final sink = target.openWrite();
      var length = 0;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          length += chunk.length;
          if (length > _maxSource) throw HttpException('音频过大', uri: address);
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
      if (length == 0) throw HttpException('音频为空', uri: address);
    } finally {
      client.close();
    }
  }

  Future<void> _prune(File keep) async {
    try {
      final files = <(File, int, DateTime)>[];
      var total = 0;
      await for (final item in _cache.list(followLinks: false)) {
        if (item is! File || !item.path.endsWith('.wav')) continue;
        try {
          final stat = await item.stat();
          total += stat.size;
          files.add((item, stat.size, stat.modified));
        } on FileSystemException {
          continue;
        }
      }
      if (total <= _cacheLimit) return;
      files.sort((a, b) => a.$3.compareTo(b.$3));
      for (final (file, size, _) in files) {
        if (total <= _cacheLimit) break;
        if (file.path == keep.path) continue;
        try {
          await file.delete();
          total -= size;
        } on FileSystemException {
          // A WAV the decoder still holds open is pruned next round.
        }
      }
    } on FileSystemException {
      // An unreadable cache folder simply keeps its files.
    }
  }

  Future<void> _cleanStages() async {
    try {
      await for (final item in _cache.list(followLinks: false)) {
        if (item is! File) continue;
        if (item.path.endsWith('.part') || item.path.endsWith('.download')) {
          await _delete(item);
        }
      }
    } on FileSystemException {
      // First launch: the folder does not exist yet.
    }
  }

  Future<bool> _valid(File file) async {
    try {
      if (await file.length() < 1024) return false;
      await file.setLastModified(DateTime.now());
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Held by the decoder; cleaned up on a later pass.
    }
  }

  String _key(String remoteId, String level) => sha256
      .convert(utf8.encode(jsonEncode([remoteId, level, _formatVersion])))
      .toString();

  File _file(String remoteId, String level) =>
      File.fromUri(_cache.uri.resolve('${_key(remoteId, level)}.wav'));

  bool _tools() {
    if (!supported) {
      _setIssue('仅支持桌面端');
      return false;
    }
    if (_dsp != null) return true;
    final executable = File(Platform.resolvedExecutable).parent;
    final roots = [
      Directory('${executable.path}${Platform.pathSeparator}tools'),
      executable,
    ];
    String? find(String name) {
      for (final root in roots) {
        final file = File('${root.path}${Platform.pathSeparator}$name');
        if (file.existsSync()) return file.path;
      }
      return null;
    }

    final dsp = find('aonia_dsp.exe');
    if (dsp == null) {
      _setIssue('未找到空间补算引擎');
      return false;
    }
    final ffmpeg = find('ffmpeg.exe');
    if (ffmpeg == null) {
      _setIssue('未找到 ffmpeg');
      return false;
    }
    _dsp = dsp;
    _ffmpeg = ffmpeg;
    _setIssue(null);
    return true;
  }

  void _setIssue(String? value) {
    if (_issue == value) return;
    _issue = value;
    _update();
  }

  void _abort() {
    for (final job in _queue) {
      if (!job.done.isCompleted) job.done.complete(null);
    }
    _queue.clear();
    _jobs.clear();
    if (_active case final job? when !job.done.isCompleted) {
      job.done.complete(null);
    }
    _remaining = 0;
    _process?.kill();
    _update();
  }

  void _update() {
    if (!_closed) notifyListeners();
  }
}

class _Job {
  _Job(this.key, this.remoteId, this.level, this.source, this.url);
  final String key, remoteId, level;
  final Future<String?> Function() source;
  final Future<String> Function() url;
  final done = Completer<File?>();
}
