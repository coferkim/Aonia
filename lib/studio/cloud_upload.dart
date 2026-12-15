import 'dart:io';
import 'dart:typed_data';

import '../api/netease.dart';
import '../features/service.dart';
import 'controller.dart';
import 'track.dart';

typedef CloudUploadProgress = void Function(int done, int total, String name);

class CloudUploadSummary {
  const CloudUploadSummary({
    required this.uploaded,
    required this.failed,
    this.lastError,
  });

  final int uploaded;
  final int failed;
  final String? lastError;

  String describe() {
    if (uploaded == 0 && failed == 0) return '没有可上传的音频文件';
    if (failed == 0) return '已上传 $uploaded 首歌曲到音乐云盘';
    final detail = lastError == null || lastError!.isEmpty
        ? ''
        : '（$lastError）';
    if (uploaded == 0) return '上传失败$detail';
    return '已上传 $uploaded 首到云盘，$failed 首失败$detail';
  }
}

String audioContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot > 0 ? fileName.substring(dot + 1).toLowerCase() : '';
  return const {
        'mp3': 'audio/mpeg',
        'wav': 'audio/wav',
        'm4a': 'audio/mp4',
        'aac': 'audio/aac',
        'flac': 'audio/flac',
        'ogg': 'audio/ogg',
        'opus': 'audio/ogg',
        'aif': 'audio/aiff',
        'aiff': 'audio/aiff',
        'wma': 'audio/x-ms-wma',
      }[ext] ??
      'application/octet-stream';
}

Future<void> _requireCloudAccount(StudioController studio) async {
  final viewer = await studio.viewer;
  if (viewer == null) {
    throw const FeatureFailure('请先登录网易云后再上传到云盘');
  }
}

String _uploadErrorMessage(Object error) {
  if (error is FeatureFailure) return error.message;
  if (error is FormatException) return error.message;
  if (error is FileSystemException) return '无法读取音频文件';
  return '上传失败，请稍后重试';
}

/// Uploads a single raw audio buffer to the logged-in user's NetEase Cloud Disk.
Future<void> uploadAudioToCloud(
  StudioController studio, {
  required String fileName,
  required Uint8List bytes,
  String? song,
  String? artist,
  String? album,
  bool checkAccount = true,
}) async {
  if (bytes.isEmpty) throw const FeatureFailure('音频文件为空');
  if (checkAccount) await _requireCloudAccount(studio);
  final cleanName = fileName.trim().isEmpty ? 'track.mp3' : fileName.trim();
  final upload = MusicUpload(
    cleanName,
    bytes,
    contentType: audioContentType(cleanName),
  );
  final trimmedSong = song?.trim() ?? '';
  final trimmedArtist = artist?.trim() ?? '';
  final trimmedAlbum = album?.trim() ?? '';
  final reply = FeatureReply(
    await studio.backend.runFeature(NeteaseEndpoint.cloud, {
      'songFile': upload,
      if (trimmedSong.isNotEmpty) 'song': trimmedSong,
      if (trimmedArtist.isNotEmpty) 'artist': trimmedArtist,
      if (trimmedAlbum.isNotEmpty) 'album': trimmedAlbum,
    }),
  );
  reply.requireSuccess();
}

Future<({String fileName, Uint8List bytes, LocalTrack local})>
_readLocalAudioForCloud(StudioController studio, StudioTrack track) async {
  if (!track.isLocal) throw const FeatureFailure('仅支持上传本地音乐到云盘');
  final library = studio.localLibrary;
  if (library == null) throw const FeatureFailure('本机曲库暂不可用');
  final local = await library.track(track.id);
  if (local == null) throw const FeatureFailure('本机曲库中未找到这首歌曲');
  final uri = await library.audioUri(local);
  if (uri == null) {
    throw const FeatureFailure('找不到原音频文件，请确认文件未被移动或删除');
  }
  final file = File.fromUri(uri);
  if (!await file.exists()) {
    throw const FeatureFailure('找不到原音频文件，请确认文件未被移动或删除');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) throw const FeatureFailure('本地音频文件为空');
  final sourceName = local.source.isNotEmpty
      ? File(local.source).uri.pathSegments.last
      : '';
  final fallbackBase = local.title.trim().isEmpty
      ? local.digest
      : local.title.trim();
  final fileName = sourceName.isNotEmpty
      ? sourceName
      : '$fallbackBase.${local.extension}';
  return (fileName: fileName, bytes: bytes, local: local);
}

/// Uploads a single [StudioTrack] from the local music library to Cloud Disk.
Future<void> uploadLocalTrackToCloud(
  StudioController studio,
  StudioTrack track, {
  bool refreshLibrary = true,
}) async {
  await _requireCloudAccount(studio);
  final payload = await _readLocalAudioForCloud(studio, track);
  await uploadAudioToCloud(
    studio,
    fileName: payload.fileName,
    bytes: payload.bytes,
    song: payload.local.title,
    artist: payload.local.artist,
    album: payload.local.album,
    checkAccount: false,
  );
  if (refreshLibrary) studio.refreshLibrary();
}

/// Uploads a batch of local library tracks sequentially to NetEase Cloud Disk.
Future<CloudUploadSummary> uploadLocalTracksToCloud(
  StudioController studio,
  List<StudioTrack> tracks, {
  CloudUploadProgress? onProgress,
  bool refreshLibrary = true,
}) async {
  if (tracks.isEmpty) {
    return const CloudUploadSummary(uploaded: 0, failed: 0);
  }
  await _requireCloudAccount(studio);
  var uploaded = 0, failed = 0;
  String? lastError;
  for (final (index, track) in tracks.indexed) {
    onProgress?.call(index, tracks.length, track.title);
    try {
      final payload = await _readLocalAudioForCloud(studio, track);
      await uploadAudioToCloud(
        studio,
        fileName: payload.fileName,
        bytes: payload.bytes,
        song: payload.local.title,
        artist: payload.local.artist,
        album: payload.local.album,
        checkAccount: false,
      );
      uploaded++;
    } catch (error) {
      failed++;
      lastError = _uploadErrorMessage(error);
    }
  }
  onProgress?.call(tracks.length, tracks.length, '');
  if (uploaded > 0 && refreshLibrary) studio.refreshLibrary();
  return CloudUploadSummary(
    uploaded: uploaded,
    failed: failed,
    lastError: lastError,
  );
}

/// Imports picked external audio files directly into NetEase Cloud Disk.
Future<CloudUploadSummary> importAudioFilesToCloud(
  StudioController studio,
  List<AudioImport> files, {
  CloudUploadProgress? onProgress,
  bool refreshLibrary = true,
}) async {
  if (files.isEmpty) {
    return const CloudUploadSummary(uploaded: 0, failed: 0);
  }
  await _requireCloudAccount(studio);
  var uploaded = 0, failed = 0;
  String? lastError;
  for (final (index, file) in files.indexed) {
    onProgress?.call(index, files.length, file.name);
    try {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.openRead()) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      await uploadAudioToCloud(
        studio,
        fileName: file.name,
        bytes: bytes,
        checkAccount: false,
      );
      uploaded++;
    } catch (error) {
      failed++;
      lastError = _uploadErrorMessage(error);
    }
  }
  onProgress?.call(files.length, files.length, '');
  if (uploaded > 0 && refreshLibrary) studio.refreshLibrary();
  return CloudUploadSummary(
    uploaded: uploaded,
    failed: failed,
    lastError: lastError,
  );
}
