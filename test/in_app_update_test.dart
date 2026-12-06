import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aonia/updates/releases.dart';
import 'package:aonia/updates/update_package.dart';
import 'package:aonia/updates/windows_install.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final sample = utf8.encode('verified release payload');
  final digest = 'sha256:${sha256.convert(sample)}';
  const version = '2.1.0', platform = UpdatePlatform.android;
  Future<UpdateAsset> lookup(String release, UpdatePlatform target) async =>
      UpdateAsset.parse(target, release, digest, size: sample.length)!;

  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('aonia-update-test-');
  });
  tearDown(() => temp.delete(recursive: true));
  UpdateTransfer transfer(
    Future<http.Response> Function(http.Request) respond, {
    ApplyUpdate? apply,
  }) {
    final model = UpdateTransfer(
      platform: platform,
      directory: () async => temp,
      clientFactory: () => MockClient(respond),
      apply:
          apply ??
          (_, _) async {
            fail('Unexpected installation');
          },
    );
    addTearDown(model.dispose);
    return model;
  }

  test('Windows x64 and ARM64 use distinct release assets and caches', () {
    expect(DownloadRoute.mirrorHost, 'gh-proxy.com');
    expect(
      DownloadRoute.mirror
          .resolve(Uri.parse('https://github.com/coferkim/Aonia/releases/download/v2.1.0/Aonia-Android.apk'))
          .toString(),
      'https://gh-proxy.com/https://github.com/coferkim/Aonia/releases/download/v2.1.0/Aonia-Android.apk',
    );
    expect(
      UpdateAsset.official(version, UpdatePlatform.windows).pathSegments.last,
      'Aonia-Windows-x64.zip',
    );
    expect(
      UpdateAsset.official(
        version,
        UpdatePlatform.windowsArm64,
      ).pathSegments.last,
      'Aonia-Windows-arm64.zip',
    );
    expect(
      UpdatePlatform.windowsArm64.cacheName,
      isNot(UpdatePlatform.windows.cacheName),
    );
  });

  test('Android ABIs prefer architecture-matched APKs and fall back to universal APK', () async {
    expect(
      UpdateAsset.official(version, UpdatePlatform.androidArm64).pathSegments.last,
      'Aonia-Android-arm64-v8a.apk',
    );
    expect(
      UpdateAsset.official(version, UpdatePlatform.androidArm).pathSegments.last,
      'Aonia-Android-armeabi-v7a.apk',
    );
    expect(
      UpdateAsset.official(version, UpdatePlatform.android).pathSegments.last,
      'Aonia-Android.apk',
    );

    final v8Digest = 'sha256:${'a' * 64}';
    final universalDigest = 'sha256:${'b' * 64}';
    final splitClient = MockClient((request) async {
      if (request.url.path == '/repos/coferkim/Aonia/releases/latest') {
        return http.Response(
          jsonEncode({
            'tag_name': 'v$version',
            'prerelease': false,
            'draft': false,
            'assets': [
              {
                'name': 'Aonia-Android-arm64-v8a.apk',
                'state': 'uploaded',
                'browser_download_url': UpdateAsset.official(
                  version,
                  UpdatePlatform.androidArm64,
                ).toString(),
                'digest': v8Digest,
                'size': 21000000,
              },
              {
                'name': 'Aonia-Android.apk',
                'state': 'uploaded',
                'browser_download_url': UpdateAsset.official(
                  version,
                  UpdatePlatform.android,
                ).toString(),
                'digest': universalDigest,
                'size': 62000000,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('', 404);
    });
    final source = ReleaseSource(splitClient);
    await source.latest();
    final arm64Asset = await source.asset(version, UpdatePlatform.androidArm64);
    expect(arm64Asset.platform, UpdatePlatform.androidArm64);
    expect(arm64Asset.size, 21000000);
    // armv7a wasn't in the mock release, so it gracefully falls back to universal.
    final fallbackAsset = await source.asset(version, UpdatePlatform.androidArm);
    expect(fallbackAsset.platform, UpdatePlatform.android);
    expect(fallbackAsset.size, 62000000);
  });

  test('an anonymous mirror download uses the official digest and can retry system confirmation without fetching again', () async {
    var requests = 0, installs = 0;
    final model = transfer(
      (request) async {
        requests++;
        expect(request.followRedirects, isFalse);
        expect(request.headers.containsKey('Cookie'), isFalse);
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(
          request.url.toString(),
          'https://${DownloadRoute.mirrorHost}/https://github.com/coferkim/Aonia/releases/download/v2.1.0/Aonia-Android.apk',
        );
        return http.Response.bytes(sample, 200);
      },
      apply: (entry, file) async {
        expect(await file.readAsBytes(), sample);
        expect(entry.version, version);
        if (++installs == 1) {
          throw PlatformException(code: 'install', message: '安装已取消');
        }
      },
    );
    await model.choose(DownloadRoute.mirror);
    await model.download(version, lookup);
    expect(model.phase, TransferPhase.ready);
    expect(installs, 0);
    await model.install();
    expect(model.error, '安装已取消');
    expect(model.canInstall, isTrue);
    await model.install();
    expect(model.phase, TransferPhase.handedOff);
    expect(requests, 1);
    final restarted = transfer((_) async => throw StateError('not needed'));
    await restarted.restore(version);
    expect(restarted.confirmedVersion, version);
    expect(restarted.route, DownloadRoute.mirror);
    expect(
      File.fromUri(temp.uri.resolve('aonia-updates/pending.apk')).existsSync(),
      isFalse,
    );
  });

  test('wrong digest, truncated bodies, oversized replies and foreign redirects cannot reach the installer', () async {
    for (final response in [
      http.Response.bytes(List.filled(sample.length, 0), 200),
      http.Response.bytes(sample.sublist(1), 200),
      http.Response.bytes([...sample, 0], 200),
      http.Response(
        '',
        302,
        headers: {'location': 'https://example.org/Aonia-Android.apk'},
      ),
      http.Response('Not an APK', 403),
    ]) {
      final model = transfer((request) async {
        expect(request.url.host, 'github.com');
        return response;
      });
      await model.download(version, lookup);
      expect(model.phase, TransferPhase.failed);
      expect(model.canInstall, isFalse);
      await model.install();
      expect(
        File.fromUri(temp.uri.resolve('aonia-updates/pending.apk.part'))
            .existsSync(),
        isFalse,
      );
    }
  });

  test('cancel during resolution, then switch routes and reject changes after verification', () async {
    final deferred = Completer<UpdateAsset>();
    final model = transfer((_) async => http.Response.bytes(sample, 200));
    final first = model.download(version, (_, _) => deferred.future);
    model.cancel();
    await first.timeout(const Duration(seconds: 2));
    expect(model.phase, TransferPhase.idle);
    await model.choose(DownloadRoute.mirror);
    await model.download(version, lookup);
    deferred.complete(await lookup(version, platform));
    expect(model.canInstall, isTrue);
    await File.fromUri(temp.uri.resolve('aonia-updates/pending.apk'))
        .writeAsBytes(List.filled(sample.length, 2));
    await model.install();
    expect(model.canInstall, isFalse);
    expect(model.error, contains('重新下载'));
  });

  test('a connection lost mid-download removes partial data and offers a route change', () async {
    Stream<List<int>> interrupted() async* {
      yield sample.sublist(0, 4);
      throw http.ClientException('Connection closed before full body');
    }

    final model = UpdateTransfer(
      platform: platform,
      directory: () async => temp,
      clientFactory: () => MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          interrupted(),
          200,
          contentLength: sample.length,
        ),
      ),
    );
    addTearDown(model.dispose);
    await model.download(version, lookup);
    expect(model.phase, TransferPhase.failed);
    expect(model.error, contains('下载连接中断'));
    expect(model.canInstall, isFalse);
    expect(
      File.fromUri(temp.uri.resolve('aonia-updates/pending.apk.part'))
          .existsSync(),
      isFalse,
    );
  });

  test('API asset metadata binds tag, exact official URL, name, state, size and digest', () async {
    var calls = 0;
    final source = ReleaseSource(
      MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({
            'tag_name': 'v$version',
            'draft': false,
            'prerelease': false,
            'assets': [
              {
                'name': platform.filename,
                'digest': digest,
                'state': 'uploaded',
                'size': sample.length,
                'browser_download_url': UpdateAsset.official(
                  version,
                  platform,
                ).toString(),
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(source.client.close);
    expect((await source.latest()).toString(), version);
    expect((await source.asset(version, platform)).size, sample.length);
    expect(calls, 1);
    expect(UpdateAsset.parse(platform, '../2.1.0', digest), isNull);
    expect(UpdateAsset.parse(platform, version, 'sha256:abc'), isNull);
    expect(UpdateAsset.parse(platform, version, digest, size: -2), isNull);
  });

  test('API-limit fallback reads a digest only from the matching official release asset row', () async {
    final page =
        '<li><a href="/coferkim/Aonia/releases/download/v$version/Aonia-Windows-x64.zip">zip</a><clipboard-copy aria-label="Copy to clipboard digest for Aonia-Android.apk" value="$digest"></clipboard-copy></li>';
    var valid = false;
    final source = ReleaseSource(
      MockClient((request) async {
        expect(request.url.host, 'github.com');
        expect(
          request.url.path,
          '/coferkim/Aonia/releases/expanded_assets/v$version',
        );
        return http.Response(
          valid
              ? page.replaceAll('Aonia-Windows-x64.zip', 'Aonia-Android.apk')
              : page,
          200,
        );
      }),
    );
    addTearDown(source.client.close);
    await expectLater(
      source.asset(version, platform),
      throwsA(isA<UpdateFailure>()),
    );
    valid = true;
    expect((await source.asset(version, platform)).digest, digest.substring(7));
  });

  test('Windows bundles require the shipped helper and cannot write outside their staging directory', () async {
    final archive = Archive();
    for (final name in [
      'aonia.exe',
      'aonia_updater.exe',
      'flutter_windows.dll',
      'data/app.so',
      'data/flutter_assets/AssetManifest.bin',
    ]) {
      archive.addFile(ArchiveFile.bytes(name, sample));
    }
    final zip = File.fromUri(temp.uri.resolve('test.zip'));
    final stage = Directory.fromUri(temp.uri.resolve('stage/'));
    await zip.writeAsBytes(ZipEncoder().encode(archive));
    extractWindowsBundle(zip.path, stage.path);
    expect(
      await File.fromUri(stage.uri.resolve('data/app.so')).readAsBytes(),
      sample,
    );
    archive.addFile(ArchiveFile.bytes('data/../../outside.txt', sample));
    await zip.writeAsBytes(ZipEncoder().encode(archive));
    expect(
      () => extractWindowsBundle(zip.path, stage.path),
      throwsFormatException,
    );
    expect(File.fromUri(temp.uri.resolve('outside.txt')).existsSync(), isFalse);
  });
}
