import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html;
import 'package:path_provider/path_provider.dart';

import '../studio/storage.dart';
import 'update_package.dart';
export 'update_package.dart' show UpdatePlatform, DownloadRoute, TransferPhase;

const appVersion = String.fromEnvironment(
  'FLUTTER_BUILD_NAME',
  defaultValue: '1.7.5',
);
const releasesPage = 'https://github.com/coferkim/Aonia/releases/latest';
final _latest = Uri.https(
  'api.github.com',
  '/repos/coferkim/Aonia/releases/latest',
);

class StableVersion implements Comparable<StableVersion> {
  const StableVersion(this.major, this.minor, this.patch);
  final int major, minor, patch;
  static StableVersion? parse(String value) {
    final match = RegExp(
      r'^v?(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
    ).firstMatch(value);
    return match == null
        ? null
        : StableVersion(
            int.parse(match[1]!),
            int.parse(match[2]!),
            int.parse(match[3]!),
          );
  }

  @override
  int compareTo(StableVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    return minor != other.minor
        ? minor.compareTo(other.minor)
        : patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

enum UpdateStatus { idle, checking, current, available, limited, unavailable }

class ReleaseSource {
  ReleaseSource(this.client);
  final http.Client client;
  final _assets = <UpdatePlatform, UpdateAsset>{};
  Future<List<int>> _read(http.StreamedResponse response) async {
    final bytes = <int>[];
    final chunks = StreamIterator(response.stream);
    final elapsed = Stopwatch()..start();
    try {
      while (await chunks.moveNext().timeout(
        const Duration(seconds: 10) - elapsed.elapsed,
      )) {
        if (bytes.length + chunks.current.length > 1024 * 1024) {
          throw UpdateStatus.unavailable;
        }
        bytes.addAll(chunks.current);
      }
      return bytes;
    } catch (_) {
      await chunks.cancel();
      rethrow;
    }
  }

  Future<UpdateAsset> asset(String version, UpdatePlatform platform) async {
    final candidates = [
      platform,
      if (platform.isAndroid && platform != UpdatePlatform.android)
        UpdatePlatform.android,
    ];
    for (final candidate in candidates) {
      final cached = _assets[candidate];
      if (cached != null && cached.version == version) return cached;
    }
    if (StableVersion.parse(version)?.toString() != version) {
      throw const UpdateFailure('无效的更新版本');
    }
    final url = Uri.https(
      'github.com',
      '/coferkim/Aonia/releases/expanded_assets/v$version',
    );
    final response = await client
        .send(http.Request('GET', url)..followRedirects = false)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 200) {
      final page = html.parse(utf8.decode(await _read(response)));
      for (final candidate in candidates) {
        final name = candidate.filename;
        for (final row in page.querySelectorAll('li')) {
          final link = row.querySelector('a[href]');
          if (link?.attributes['href'] !=
              '/coferkim/Aonia/releases/download/v$version/$name') {
            continue;
          }
          final digest = row
              .querySelector(
                'clipboard-copy[aria-label="Copy to clipboard digest for $name"]',
              )
              ?.attributes['value'];
          final entry = UpdateAsset.parse(candidate, version, digest);
          if (entry != null) return _assets[candidate] = entry;
        }
      }
    } else {
      await response.stream.listen((_) {}).cancel();
    }
    throw const UpdateFailure('官方发布记录没有可校验的安装包，请稍后重试');
  }

  Future<StableVersion> latest() async {
    final request = http.Request('GET', _latest)
      ..followRedirects = false
      ..headers['Accept'] = 'application/vnd.github+json'
      ..headers['User-Agent'] = 'Aonia/$appVersion';
    late final http.StreamedResponse response;
    late final List<int> bytes;
    try {
      response = await client.send(request).timeout(const Duration(seconds: 8));
      bytes = await _read(response);
    } on TimeoutException {
      return _publicTag();
    } on http.ClientException {
      return _publicTag();
    } on IOException {
      return _publicTag();
    }
    if (response.statusCode == 429 ||
        response.statusCode == 403 &&
            (response.headers['x-ratelimit-remaining'] == '0' ||
                response.headers.containsKey('retry-after'))) {
      return _publicTag();
    }
    if (response.statusCode != 200 || bytes.length > 1024 * 1024) {
      throw UpdateStatus.unavailable;
    }
    final body = jsonDecode(utf8.decode(bytes));
    if (body is! Map ||
        body['prerelease'] != false ||
        body['draft'] != false ||
        body['tag_name'] is! String) {
      throw UpdateStatus.unavailable;
    }
    final version =
        StableVersion.parse(body['tag_name']) ??
        (throw UpdateStatus.unavailable);
    _assets.clear();
    final rows = body['assets'];
    if (body['tag_name'] == 'v$version' && rows is List) {
      for (final platform in UpdatePlatform.values) {
        for (final row in rows.whereType<Map>()) {
          final name = platform.filename;
          if (row['name'] != name ||
              row['state'] != 'uploaded' ||
              row['browser_download_url'] !=
                  UpdateAsset.official('$version', platform).toString()) {
            continue;
          }
          final entry = UpdateAsset.parse(
            platform,
            '$version',
            row['digest'],
            size: row['size'],
          );
          if (entry != null) _assets[platform] = entry;
        }
      }
    }
    return version;
  }

  Future<StableVersion> _publicTag() async {
    final page = Uri.parse(releasesPage);
    final request = http.Request('HEAD', page)
      ..followRedirects = false
      ..headers['User-Agent'] = 'Aonia/$appVersion';
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 8));
    await response.stream.drain<void>().timeout(const Duration(seconds: 8));
    if (response.statusCode == 429 || response.statusCode == 403) {
      throw UpdateStatus.limited;
    }
    final location = response.headers['location'];
    if (location == null ||
        ![301, 302, 303, 307, 308].contains(response.statusCode)) {
      throw UpdateStatus.unavailable;
    }
    final target = page.resolve(location).toString();
    final prefix = page.resolve('tag/').toString();
    if (!target.startsWith(prefix)) throw UpdateStatus.unavailable;
    return StableVersion.parse(target.substring(prefix.length)) ??
        (throw UpdateStatus.unavailable);
  }
}

abstract interface class UpdatePreferences {
  Future<DateTime?> mutedUntil();
  Future<void> muteUntil(DateTime? value);
}

class DeviceUpdatePreferences implements UpdatePreferences {
  DeviceUpdatePreferences({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _directory;
  Future<void>? _migration;

  Future<void> _discardOldReleaseFiles(Directory directory) async {
    for (final name in ['release-access.sealed', 'release-access.sealed.new']) {
      final file = File.fromUri(directory.uri.resolve(name));
      try {
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        continue;
      }
    }
  }

  @override
  Future<DateTime?> mutedUntil() async {
    final directory = await _directory();
    await (_migration ??= _discardOldReleaseFiles(directory));
    final file = File.fromUri(directory.uri.resolve('update-reminders.txt'));
    return await file.exists()
        ? DateTime.tryParse((await file.readAsString()).trim())?.toUtc()
        : null;
  }

  @override
  Future<void> muteUntil(DateTime? value) async => AtomicStore(
    File.fromUri((await _directory()).uri.resolve('update-reminders.txt')),
  ).write(value == null ? null : utf8.encode(value.toUtc().toIso8601String()));
}

class ReleaseUpdates extends ChangeNotifier {
  ReleaseUpdates({
    http.Client? client,
    UpdatePreferences? preferences,
    DateTime Function()? now,
    String version = appVersion,
    UpdateTransfer? transfer,
  }) : source = ReleaseSource(client ?? http.Client()),
       preferences = preferences ?? DeviceUpdatePreferences(),
       now = now ?? DateTime.now,
       installed = StableVersion.parse(version)!,
       transfer = transfer ?? UpdateTransfer();
  final UpdateTransfer transfer;
  Future<void> Function()? beforeInstall;
  final ReleaseSource source;
  final UpdatePreferences preferences;
  final DateTime Function() now;
  final StableVersion installed;
  StableVersion? latest;
  DateTime? muteDeadline;
  UpdateStatus status = UpdateStatus.idle;
  bool _closed = false, manualRequested = false;
  bool get muted => muteDeadline?.isAfter(now().toUtc()) == true;

  /// Call before the startup update check, which creates the download folder.
  /// Older releases created that folder on every launch but did not record
  /// their version. Keep the new marker outside the disposable update cache.
  Future<bool> recordLaunch() async {
    try {
      final root = (await transfer.directory()).uri;
      final marker = File.fromUri(root.resolve('last-launched-version.txt'));
      final hasMarker = await marker.exists();
      final previous = hasMarker
          ? StableVersion.parse((await marker.readAsString()).trim())
          : null;
      if (previous != null && previous.compareTo(installed) >= 0) {
        // Do not replay notes on a downgrade followed by a reinstall.
        return false;
      }
      final upgraded =
          previous != null ||
          (!hasMarker &&
              (await Directory.fromUri(root.resolve('aonia-updates/'))
                      .exists() ||
                  await File.fromUri(root.resolve('appearance.json'))
                      .exists() ||
                  await File.fromUri(root.resolve('playback.json')).exists()));
      if (_closed) return false;
      await AtomicStore(marker).write(utf8.encode('$installed'));
      return upgraded;
    } catch (_) {
      // A missing or read-only support directory must not interrupt startup.
      return false;
    }
  }

  Future<UpdateStatus>? _checking;
  Future<UpdateStatus> check({bool manual = false}) {
    if (transfer.busy) return Future.value(status);
    if (manual) manualRequested = true;
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  Future<UpdateStatus> _check() async {
    status = UpdateStatus.checking;
    if (!_closed) notifyListeners();
    try {
      await transfer.restore('$installed');
      muteDeadline = await preferences.mutedUntil();
      latest = await source.latest();
      status = latest!.compareTo(installed) > 0
          ? UpdateStatus.available
          : UpdateStatus.current;
      transfer.syncTarget(status == UpdateStatus.available ? '$latest' : null);
    } on UpdateStatus catch (failure) {
      status = failure;
    } catch (_) {
      status = UpdateStatus.unavailable;
    }
    if (!_closed) notifyListeners();
    return status;
  }

  Future<void> mute(bool value) async {
    final deadline = value ? now().toUtc().add(const Duration(days: 30)) : null;
    await preferences.muteUntil(deadline);
    muteDeadline = deadline;
    if (!_closed) notifyListeners();
  }

  Future<void> download() async {
    final version = latest;
    if (status != UpdateStatus.available ||
        version == null ||
        version.compareTo(installed) <= 0) {
      return;
    }
    await transfer.download('$version', source.asset);
  }

  Future<void> install() async {
    if (status != UpdateStatus.available ||
        latest?.toString() != transfer.asset?.version) {
      return;
    }
    await beforeInstall?.call();
    await transfer.install();
  }

  @override
  void dispose() {
    _closed = true;
    source.client.close();
    transfer.dispose();
    super.dispose();
  }
}
