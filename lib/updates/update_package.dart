import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../studio/storage.dart';
import 'windows_install.dart';

enum UpdatePlatform {
  androidArm64('Aonia-Android-arm64-v8a.apk', 'pending.apk'),
  androidArm('Aonia-Android-armeabi-v7a.apk', 'pending.apk'),
  android('Aonia-Android.apk', 'pending.apk'),
  windows('Aonia-Windows-x64.zip', 'pending.zip'),
  windowsArm64('Aonia-Windows-arm64.zip', 'pending-arm64.zip');

  const UpdatePlatform(this.filename, this.cacheName);
  final String filename, cacheName;
  bool get isAndroid =>
      this == android || this == androidArm64 || this == androidArm;
  bool get isWindows => this == windows || this == windowsArm64;
  static UpdatePlatform? get current => switch (Abi.current()) {
    Abi.androidArm64 => androidArm64,
    Abi.androidArm => androidArm,
    Abi.androidX64 => android,
    Abi.windowsX64 => windows,
    Abi.windowsArm64 => windowsArm64,
    _ => null,
  };
}

enum DownloadRoute {
  official('GitHub 直连'),
  mirror('加速镜像');

  const DownloadRoute(this.label);
  final String label;
  static const mirrorHost = 'gh-proxy.com';
  Uri resolve(Uri official) => this == DownloadRoute.official
      ? official
      : Uri.parse('https://$mirrorHost/$official');
}

class UpdateFailure implements Exception {
  const UpdateFailure(this.message);
  final String message;
}

class UpdateAsset {
  const UpdateAsset._(this.platform, this.version, this.digest, this.size);
  final UpdatePlatform platform;
  final String version, digest;
  final int? size;
  static const maxSize = 256 * 1024 * 1024;
  static Uri official(String version, UpdatePlatform platform) => Uri.https(
    'github.com',
    '/coferkim/Aonia/releases/download/v$version/${platform.filename}',
  );
  static UpdateAsset? parse(
    UpdatePlatform platform,
    String version,
    dynamic digest, {
    dynamic size,
  }) {
    if (!RegExp(r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$')
            .hasMatch(version) ||
        digest is! String ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
      return null;
    }
    if (size != null && (size is! int || size <= 0 || size > maxSize)) {
      return null;
    }
    return UpdateAsset._(platform, version, digest.substring(7), size as int?);
  }
}

enum TransferPhase {
  idle,
  resolving,
  downloading,
  verifying,
  ready,
  installing,
  handedOff,
  failed,
}

typedef AssetLookup = Future<UpdateAsset> Function(String, UpdatePlatform);
typedef ApplyUpdate = Future<void> Function(UpdateAsset, File);

Future<void> _apply(UpdateAsset asset, File file) async {
  switch (asset.platform) {
    case UpdatePlatform.windows || UpdatePlatform.windowsArm64:
      await applyWindowsUpdate(file, asset.version);
    case UpdatePlatform.android ||
        UpdatePlatform.androidArm64 ||
        UpdatePlatform.androidArm:
      await const MethodChannel('aonia/update')
          .invokeMethod<void>('install', {'version': asset.version});
  }
}

class UpdateTransfer extends ChangeNotifier {
  UpdateTransfer({
    UpdatePlatform? platform,
    Future<Directory> Function()? directory,
    this.clientFactory = http.Client.new,
    this.apply = _apply,
  }) : platform = platform ?? UpdatePlatform.current,
       directory = directory ?? getApplicationSupportDirectory;
  final UpdatePlatform? platform;
  final Future<Directory> Function() directory;
  final http.Client Function() clientFactory;
  final ApplyUpdate apply;
  UpdateAsset? asset;
  File? _verified;
  DownloadRoute route = DownloadRoute.official;
  TransferPhase phase = TransferPhase.idle;
  int received = 0;
  int? total;
  String? error, confirmedVersion;
  bool _closed = false;
  Completer<void>? _abort;
  http.Client? _client;
  Future<void>? _restoring;
  bool get busy => _abort != null || phase == TransferPhase.installing;
  bool get canInstall =>
      _verified != null && !busy && phase != TransferPhase.handedOff;
  void _emit() {
    if (!_closed) notifyListeners();
  }

  void syncTarget(String? version) {
    if (!busy && asset != null && asset!.version != version) {
      asset = null;
      _verified = null;
      phase = TransferPhase.idle;
      error = null;
      _emit();
    }
  }

  Future<Directory> _cache() async {
    final folder = Directory.fromUri(
      (await directory()).uri.resolve('aonia-updates/'),
    );
    return folder.create(recursive: true);
  }

  Future<void> restore(String installed) => _restoring ??= _restore(installed);
  Future<void> _restore(String installed) async {
    try {
      final folder = await _cache();
      final preference = File.fromUri(folder.uri.resolve('route.txt'));
      if (await preference.exists() &&
          await preference.readAsString() == DownloadRoute.mirror.name) {
        route = DownloadRoute.mirror;
      }
      final marker = File.fromUri(folder.uri.resolve('install-target.txt'));
      if (await marker.exists() &&
          (await marker.readAsString()).trim() == installed) {
        confirmedVersion = installed;
        await marker.delete();
        if (platform case final target?) {
          final file = File.fromUri(folder.uri.resolve(target.cacheName));
          if (await file.exists()) await file.delete();
        }
      }
      _emit();
    } catch (_) {
      /* Storage may be unavailable before plugin registration. */
    }
  }

  Future<void> choose(DownloadRoute next) async {
    if (busy || route == next) return;
    route = next;
    _emit();
    try {
      await AtomicStore(File.fromUri((await _cache()).uri.resolve('route.txt')))
          .write(utf8.encode(next.name));
    } catch (_) {
      /* The selection remains active for this session. */
    }
  }

  void cancel() {
    final signal = _abort;
    if (signal != null && !signal.isCompleted) {
      signal.complete();
      _client?.close();
    }
  }

  Future<void> download(String version, AssetLookup lookup) async {
    final target = platform;
    if (busy || target == null) return;
    final signal = _abort = Completer<void>();
    void active() {
      if (signal.isCompleted || _closed) throw const UpdateFailure('下载已取消');
    }

    _verified = null;
    asset = null;
    error = null;
    received = 0;
    total = null;
    phase = TransferPhase.resolving;
    _emit();
    File? partial;
    try {
      final entry = await Future.any([
        lookup(version, target),
        signal.future.then<UpdateAsset>(
          (_) => throw const UpdateFailure('下载已取消'),
        ),
      ]);
      active();
      if (entry.platform != target || entry.version != version) {
        throw const UpdateFailure('安装包与目标版本不匹配');
      }
      asset = entry;
      final out = File.fromUri((await _cache()).uri.resolve(target.cacheName));
      if (await out.exists() && await _matches(out, entry)) {
        active();
        _verified = out;
        phase = TransferPhase.ready;
        return;
      }
      active();
      partial = File('${out.path}.part');
      final client = _client = clientFactory();
      var url = route.resolve(UpdateAsset.official(version, target));
      for (var hop = 0; hop <= 5; hop++) {
        active();
        if (url.scheme != 'https' ||
            url.userInfo.isNotEmpty ||
            url.port != 443 ||
            !{
              'github.com',
              'release-assets.githubusercontent.com',
              'objects.githubusercontent.com',
              if (route == DownloadRoute.mirror) DownloadRoute.mirrorHost,
            }.contains(url.host)) {
          throw const UpdateFailure('下载重定向来源不受信任，请切换线路');
        }
        final request =
            http.AbortableRequest('GET', url, abortTrigger: signal.future)
              ..followRedirects = false
              ..headers['Accept-Encoding'] = 'identity';
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 20));
        if ([301, 302, 303, 307, 308].contains(response.statusCode) &&
            response.headers['location'] != null) {
          await response.stream.listen((_) {}).cancel();
          url = url.resolve(response.headers['location']!);
          continue;
        }
        if (response.statusCode != 200) {
          throw UpdateFailure('下载失败（HTTP ${response.statusCode}），可切换线路重试');
        }
        final length = response.contentLength;
        if (length != null &&
            (length <= 0 ||
                length > UpdateAsset.maxSize ||
                entry.size != null && length != entry.size)) {
          throw const UpdateFailure('安装包大小与官方记录不符');
        }
        total = entry.size ?? length;
        phase = TransferPhase.downloading;
        _emit();
        final timer = Stopwatch()..start();
        final sink = await partial.open(mode: FileMode.write);
        try {
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 25),
          )) {
            active();
            received += chunk.length;
            if (received > (total ?? UpdateAsset.maxSize)) {
              throw const UpdateFailure('安装包超过预期大小');
            }
            await sink.writeFrom(chunk);
            if (timer.elapsedMilliseconds >= 100) {
              _emit();
              timer.reset();
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        active();
        phase = TransferPhase.verifying;
        _emit();
        if (received == 0 ||
            total != null && received != total ||
            !await _matches(partial, entry)) {
          throw const UpdateFailure('安装包校验失败，请换一条线路重新下载');
        }
        active();
        _verified = await partial.rename(out.path);
        phase = TransferPhase.ready;
        return;
      }
      throw const UpdateFailure('下载重定向过多，请切换线路');
    } catch (failure) {
      phase = signal.isCompleted ? TransferPhase.idle : TransferPhase.failed;
      error = signal.isCompleted
          ? null
          : failure is UpdateFailure
          ? failure.message
          : failure is FileSystemException
          ? switch (failure.osError?.errorCode) {
              28 || 112 => '设备空间不足，无法保存安装包',
              5 || 13 => '无法写入应用的更新目录，请检查目录权限',
              final code => '无法读写安装包${code == null ? '' : '（系统错误 $code）'}，请重试',
            }
          : '下载连接中断，请重试或切换线路';
    } finally {
      _client?.close();
      _client = null;
      try {
        if (partial != null && await partial.exists()) await partial.delete();
      } on FileSystemException {
        error ??= '临时文件未能清理，下次下载会重新写入';
      }
      _abort = null;
      _emit();
    }
  }

  Future<bool> _matches(File file, UpdateAsset entry) async {
    final length = await file.length();
    return length > 0 &&
        length <= UpdateAsset.maxSize &&
        (entry.size == null || entry.size == length) &&
        (await sha256.bind(file.openRead()).first).toString() == entry.digest;
  }

  Future<void> install() async {
    final file = _verified, entry = asset;
    if (!canInstall || file == null || entry == null) return;
    phase = TransferPhase.installing;
    error = null;
    _emit();
    try {
      if (!await file.exists() || !await _matches(file, entry)) {
        _verified = null;
        throw const UpdateFailure('安装包已变化，请重新下载');
      }
      await AtomicStore(
        File.fromUri(file.parent.uri.resolve('install-target.txt')),
      ).write(utf8.encode(entry.version));
      if (_closed) return;
      await apply(entry, file);
      phase = TransferPhase.handedOff;
    } catch (failure) {
      phase = TransferPhase.failed;
      error = failure is UpdateFailure
          ? failure.message
          : failure is PlatformException
          ? failure.message
          : failure is FormatException
          ? '安装包结构与当前更新器不兼容，请重新检查最新版本'
          : failure is FileSystemException
          ? '无法准备更新，请检查安装目录写入权限及磁盘空间'
          : '未能启动安装，可再次尝试';
    } finally {
      _emit();
    }
  }

  @override
  void dispose() {
    _closed = true;
    cancel();
    super.dispose();
  }
}
