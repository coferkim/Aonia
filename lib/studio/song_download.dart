import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../api/netease.dart';
import '../features/service.dart';
import '../library/audio_tags.dart';
import 'controller.dart';
import 'stream_options.dart';
import 'track.dart';

const downloadQualities = {
  'standard': '标准',
  'higher': '较高',
  'exhigh': '极高',
  'lossless': '无损',
  'hires': 'Hi-Res',
  'jyeffect': '高清臻音',
  'sky': '沉浸环绕声',
  'dolby': '杜比全景声',
  'vivid': '臻音全景声',
  'jymaster': '超清母带',
};

enum DownloadPhase { preparing, downloading, completed, failed, cancelled }

class SongDownloadProgress {
  const SongDownloadProgress({
    required this.title,
    required this.quality,
    required this.phase,
    this.format,
    this.receivedBytes = 0,
    this.totalBytes,
    this.batchIndex,
    this.batchTotal,
    this.detail,
  });

  final String title;
  final String quality;
  final DownloadPhase phase;
  final String? format;
  final int receivedBytes;
  final int? totalBytes;
  final int? batchIndex;
  final int? batchTotal;
  final String? detail;

  bool get active =>
      phase == DownloadPhase.preparing || phase == DownloadPhase.downloading;

  double? get fraction {
    if (phase == DownloadPhase.completed) return 1.0;
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }
}

class DownloadCancelToken {
  bool _cancelled = false;
  VoidCallback? _onCancel;

  bool get isCancelled => _cancelled;

  void attach(VoidCallback onCancel) {
    if (_cancelled) {
      onCancel();
    } else {
      _onCancel = onCancel;
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final callback = _onCancel;
    _onCancel = null;
    callback?.call();
  }
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

String formatDownloadBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String formatDownloadDirectoryLabel(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return '';
  if (!value.startsWith('content://')) return value;
  final uri = Uri.tryParse(value);
  if (uri == null) return value;
  final segments = uri.pathSegments;
  final treeIndex = segments.indexOf('tree');
  final encodedDoc = treeIndex >= 0 && treeIndex + 1 < segments.length
      ? segments[treeIndex + 1]
      : (segments.isNotEmpty ? segments.last : '');
  String decoded;
  try {
    decoded = Uri.decodeComponent(encodedDoc);
  } catch (_) {
    decoded = encodedDoc;
  }
  final colon = decoded.indexOf(':');
  if (colon > 0) {
    final volume = decoded.substring(0, colon);
    final rel = decoded.substring(colon + 1);
    final prefix = volume == 'primary' ? '内部存储' : '存储设备 ($volume)';
    return rel.isEmpty ? prefix : '$prefix/$rel';
  }
  return decoded.isEmpty ? value : decoded;
}

Future<String?> pickDownloadDirectory({String? initialDirectory}) async {
  if (Platform.isAndroid) {
    const channel = MethodChannel('aonia/download');
    final picked = await channel.invokeMethod<String>('pickDirectory');
    final trimmed = picked?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
  return getDirectoryPath(
    confirmButtonText: '设为下载目录',
    initialDirectory: initialDirectory,
  );
}

String _audioMime(String format) => switch (format.toLowerCase()) {
  'flac' => 'audio/flac',
  'mp3' => 'audio/mpeg',
  'm4a' || 'mp4' => 'audio/mp4',
  'ogg' => 'audio/ogg',
  'wav' => 'audio/wav',
  'aac' => 'audio/aac',
  _ => 'application/octet-stream',
};

Future<String> _uniqueDownloadPath(
  Directory dir,
  String stem,
  String format,
) async {
  final sep = Platform.pathSeparator;
  final prefix = dir.path.endsWith(sep) || dir.path.endsWith('/')
      ? dir.path
      : '${dir.path}$sep';
  var candidate = File('$prefix$stem.$format');
  var suffix = 1;
  while (await candidate.exists()) {
    candidate = File('$prefix$stem ($suffix).$format');
    suffix++;
  }
  return candidate.path;
}

Future<String?> downloadSong(
  StudioController studio,
  StudioTrack track, {
  Directory? directory,
  String? level,
  void Function(SongDownloadProgress)? onProgress,
  DownloadCancelToken? cancelToken,
  http.Client? httpClient,
  int? batchIndex,
  int? batchTotal,
  bool clearOnDismiss = true,
}) async {
  final requestedLevel = level ?? studio.preferredDownloadQuality;
  final token = cancelToken ?? studio.beginDownload();
  void emit(SongDownloadProgress state, {bool autoDismiss = false}) {
    onProgress?.call(state);
    studio.updateDownloadProgress(
      state,
      autoDismiss: autoDismiss && clearOnDismiss,
    );
  }

  if (token.isCancelled) throw const DownloadCancelled();
  emit(
    SongDownloadProgress(
      title: track.title,
      quality: requestedLevel,
      phase: DownloadPhase.preparing,
      batchIndex: batchIndex,
      batchTotal: batchTotal,
      detail: '正在获取${qualityLabel(requestedLevel)}链接…',
    ),
  );

  try {
    final reply = FeatureReply(
      await studio.backend.runFeature(NeteaseEndpoint.songDownloadUrlV1, {
        'id': track.remoteId,
        'level': requestedLevel,
      }),
    )..requireSuccess();
    if (token.isCancelled) throw const DownloadCancelled();
    final item = reply.data is List
        ? (reply.data as List).firstOrNull
        : reply.data;
    final url = item is Map && (item['code'] == null || item['code'] == 200)
        ? officialImage(item['url'])
        : null;
    if (url == null) throw const FeatureFailure('这首歌在当前账号下没有下载授权');
    final actualLevel = item is Map && item['level'] is String && (item['level'] as String).isNotEmpty
        ? item['level'] as String
        : requestedLevel;
    final expectedSize = item is Map && item['size'] is num
        ? (item['size'] as num).toInt()
        : null;
    final format =
        '${item is Map ? (item['type'] ?? Uri.parse(url).pathSegments.last.split('.').last) : Uri.parse(url).pathSegments.last.split('.').last}'
            .toLowerCase();
    if (!{'mp3', 'flac', 'm4a', 'aac', 'wav', 'ogg', 'mp4'}.contains(format)) {
      throw const FeatureFailure('暂不支持此下载格式');
    }
    final base = '${track.title} - ${track.credit}'.replaceAll(
      RegExp(r'[<>:"/\\|?*\x00-\x1f]'),
      '_',
    );
    final stem = String.fromCharCodes(base.runes.take(100));
    final name = '$stem${directory == null ? '' : ' (${track.remoteId})'}.$format';

    final configuredDir = studio.downloadDirectory?.trim();
    final hasCustomDir = configuredDir != null && configuredDir.isNotEmpty;
    final useAndroidTree =
        Platform.isAndroid &&
        directory == null &&
        httpClient == null &&
        hasCustomDir &&
        configuredDir.startsWith('content://');

    if (Platform.isAndroid &&
        directory == null &&
        httpClient == null &&
        !hasCustomDir) {
      const channel = MethodChannel('aonia/download');
      final downloadId = await channel.invokeMethod<dynamic>('save', {
        'url': url,
        'name': name,
      });
      if (downloadId is! int) {
        emit(
          SongDownloadProgress(
            title: track.title,
            quality: actualLevel,
            format: format,
            phase: DownloadPhase.completed,
            receivedBytes: expectedSize ?? 0,
            totalBytes: expectedSize,
            batchIndex: batchIndex,
            batchTotal: batchTotal,
            detail: '已加入系统下载',
          ),
          autoDismiss: true,
        );
        return '已加入系统下载';
      }
      token.attach(() {
        unawaited(
          channel.invokeMethod<void>('cancel', {'id': downloadId}).catchError(
            (_) {},
          ),
        );
      });
      emit(
        SongDownloadProgress(
          title: track.title,
          quality: actualLevel,
          format: format,
          phase: DownloadPhase.downloading,
          receivedBytes: 0,
          totalBytes: expectedSize,
          batchIndex: batchIndex,
          batchTotal: batchTotal,
          detail: '正在下载…',
        ),
      );
      while (true) {
        if (token.isCancelled) throw const DownloadCancelled();
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (token.isCancelled) throw const DownloadCancelled();
        final info = await channel.invokeMethod<Map<dynamic, dynamic>>(
          'query',
          {'id': downloadId},
        );
        if (info == null) {
          emit(
            SongDownloadProgress(
              title: track.title,
              quality: actualLevel,
              format: format,
              phase: DownloadPhase.completed,
              batchIndex: batchIndex,
              batchTotal: batchTotal,
              detail: '已加入系统下载',
            ),
            autoDismiss: true,
          );
          return '已加入系统下载';
        }
        final status = '${info['status'] ?? ''}';
        final downloaded = (info['downloaded'] as num?)?.toInt() ?? 0;
        final totalRaw = (info['total'] as num?)?.toInt();
        final total = (totalRaw != null && totalRaw > 0)
            ? totalRaw
            : expectedSize;
        if (status == 'success') {
          emit(
            SongDownloadProgress(
              title: track.title,
              quality: actualLevel,
              format: format,
              phase: DownloadPhase.completed,
              receivedBytes: total ?? downloaded,
              totalBytes: total ?? downloaded,
              batchIndex: batchIndex,
              batchTotal: batchTotal,
              detail: '已保存到系统下载',
            ),
            autoDismiss: true,
          );
          return '歌曲已下载（${qualityLabel(actualLevel)}）';
        }
        if (status == 'failed') {
          throw const FeatureFailure('系统下载失败，请重试');
        }
        emit(
          SongDownloadProgress(
            title: track.title,
            quality: actualLevel,
            format: format,
            phase: DownloadPhase.downloading,
            receivedBytes: downloaded,
            totalBytes: total,
            batchIndex: batchIndex,
            batchTotal: batchTotal,
          ),
        );
      }
    }

    String? path;
    if (useAndroidTree) {
      path = File.fromUri(
        Directory.systemTemp.uri.resolve(
          'aonia_dl_${DateTime.now().microsecondsSinceEpoch}.$format',
        ),
      ).path;
    } else if (directory != null) {
      path = File.fromUri(
        directory.uri.resolveUri(Uri(pathSegments: [name])),
      ).path;
    } else if (hasCustomDir) {
      final targetDir = Directory(configuredDir);
      await targetDir.create(recursive: true);
      path = await _uniqueDownloadPath(targetDir, stem, format);
    } else {
      path = (await getSaveLocation(suggestedName: name))?.path;
    }
    if (path == null) {
      studio.updateDownloadProgress(null);
      return null;
    }
    final target = File(path);
    if (directory != null && await target.exists()) {
      throw const FeatureFailure('目标文件已存在');
    }
    final stage = File('$path.${DateTime.now().microsecondsSinceEpoch}.part');
    final client = httpClient ?? http.Client();
    final ownsClient = httpClient == null;
    token.attach(() {
      if (ownsClient) client.close();
    });
    try {
      final request = http.Request('GET', Uri.parse(url))
        ..followRedirects = false;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (token.isCancelled) throw const DownloadCancelled();
      if (response.statusCode != 200) {
        throw const FeatureFailure('下载地址已过期，请重试');
      }
      final headerTotal = response.contentLength;
      final totalBytes = (headerTotal != null && headerTotal > 0)
          ? headerTotal
          : (expectedSize != null && expectedSize > 0 ? expectedSize : null);
      emit(
        SongDownloadProgress(
          title: track.title,
          quality: actualLevel,
          format: format,
          phase: DownloadPhase.downloading,
          receivedBytes: 0,
          totalBytes: totalBytes,
          batchIndex: batchIndex,
          batchTotal: batchTotal,
        ),
      );
      final sink = stage.openWrite();
      var received = 0;
      var lastReportMs = 0;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          if (token.isCancelled) throw const DownloadCancelled();
          sink.add(chunk);
          received += chunk.length;
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs - lastReportMs >= 60 ||
              (totalBytes != null && received >= totalBytes)) {
            lastReportMs = nowMs;
            emit(
              SongDownloadProgress(
                title: track.title,
                quality: actualLevel,
                format: format,
                phase: DownloadPhase.downloading,
                receivedBytes: received,
                totalBytes: totalBytes,
                batchIndex: batchIndex,
                batchTotal: batchTotal,
              ),
            );
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (token.isCancelled) throw const DownloadCancelled();
      if (await stage.length() == 0) throw const FeatureFailure('未收到音频文件');
      await stage.rename(target.path);
      if (const {'flac', 'mp3', 'm4a', 'mp4'}.contains(format)) {
        await _embedDownloadedTags(studio, track, target);
      }
      if (useAndroidTree) {
        const channel = MethodChannel('aonia/download');
        try {
          await channel.invokeMethod<String>('saveToTree', {
            'treeUri': configuredDir,
            'name': name,
            'mime': _audioMime(format),
            'sourcePath': target.path,
          });
        } on PlatformException catch (error) {
          throw FeatureFailure(error.message ?? '无法写入自定义下载目录，请重新选择');
        } finally {
          if (await target.exists()) await target.delete();
        }
      }
      emit(
        SongDownloadProgress(
          title: track.title,
          quality: actualLevel,
          format: format,
          phase: DownloadPhase.completed,
          receivedBytes: received,
          totalBytes: totalBytes ?? received,
          batchIndex: batchIndex,
          batchTotal: batchTotal,
          detail: useAndroidTree
              ? '已保存到自定义目录 · ${formatDownloadBytes(received)}'
              : '歌曲已保存 · ${formatDownloadBytes(received)}',
        ),
        autoDismiss: true,
      );
      return '歌曲已保存（${qualityLabel(actualLevel)}）';
    } finally {
      if (ownsClient) client.close();
      if (await stage.exists()) await stage.delete();
    }
  } on DownloadCancelled {
    emit(
      SongDownloadProgress(
        title: track.title,
        quality: requestedLevel,
        phase: DownloadPhase.cancelled,
        batchIndex: batchIndex,
        batchTotal: batchTotal,
        detail: '已取消下载',
      ),
      autoDismiss: true,
    );
    rethrow;
  } catch (error) {
    final reason = switch (error) {
      FeatureFailure(:final message) => message,
      _ => '下载失败，请重试',
    };
    emit(
      SongDownloadProgress(
        title: track.title,
        quality: requestedLevel,
        phase: DownloadPhase.failed,
        batchIndex: batchIndex,
        batchTotal: batchTotal,
        detail: reason,
      ),
      autoDismiss: true,
    );
    rethrow;
  }
}

Future<void> _embedDownloadedTags(
  StudioController studio,
  StudioTrack track,
  File target,
) async {
  try {
    Uint8List? coverBytes;
    try {
      final artUri = await studio.backend
          .artwork(track, online: true)
          .timeout(const Duration(seconds: 8));
      if (artUri != null) {
        final artFile = File.fromUri(artUri);
        if (await artFile.exists()) {
          coverBytes = await artFile.readAsBytes();
        }
      }
    } catch (_) {}

    String lyrics = '';
    try {
      lyrics = await studio.backend
          .lyrics(track)
          .timeout(const Duration(seconds: 8));
    } catch (_) {}

    await writeAudioTags(
      target,
      title: track.title,
      artist: track.artist.isNotEmpty ? track.artist : null,
      album: track.album.isNotEmpty ? track.album : null,
      lyrics: lyrics.isNotEmpty ? lyrics : null,
      coverBytes: coverBytes,
    );
  } catch (_) {
    // Metadata embedding is best-effort and must never fail a finished download.
  }
}
