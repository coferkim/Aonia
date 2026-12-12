import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/library/native_audio.dart';
import 'package:aonia/main.dart';
import 'package:aonia/studio/album_art_cache.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/account_manager_page.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/floating_player.dart';
import 'package:aonia/ui/floating_wire.dart';
import 'package:aonia/ui/refresh_rate.dart';
import 'package:aonia/ui/window_chrome.dart' show windowChannel;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:image/image.dart' as img;

const _ferKimUid = '4894841228';
const _dieLianId = '2689491999';
const _dieLianPosition = Duration(seconds: 59);

class _Network extends HttpOverrides {
  HttpClient open() =>
      super.createHttpClient(null)
        ..connectionTimeout = const Duration(seconds: 12);
}

class _ShowcaseAudioOutput implements AudioOutput, NetworkAudioOutput {
  final _phase = StreamController<PlaybackPhase>.broadcast(sync: true);
  final _position = StreamController<Duration>.broadcast(sync: true);
  final _duration = StreamController<Duration>.broadcast(sync: true);

  @override
  Stream<PlaybackPhase> get phase => _phase.stream;
  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<Duration> get duration => _duration.stream;

  void emitPlaying(Duration total, Duration pos) {
    _phase.add(PlaybackPhase.playing);
    _duration.add(total);
    _position.add(pos);
  }

  @override
  Future<void> playUrl(Uri address) async => _phase.add(PlaybackPhase.playing);
  @override
  Future<void> playFile(File file) async => _phase.add(PlaybackPhase.playing);
  @override
  Future<void> pause() async => _phase.add(PlaybackPhase.paused);
  @override
  Future<void> resume() async => _phase.add(PlaybackPhase.playing);
  @override
  Future<void> seek(Duration position) async => _position.add(position);
  @override
  Future<void> setVolume(double value) async {}

  @override
  Future<void> close() async {
    await Future.wait([_phase.close(), _position.close(), _duration.close()]);
  }
}

class _ReadmeBackend
    implements StudioBackend, QualityPlayback, AccountSwitching {
  _ReadmeBackend({
    required this.directory,
    required this.music,
    required this.art,
    required this.ferKimProfile,
    required this.ferKimPlaylists,
    required this.dieLianRaw,
    required this.dieLianLyric,
    required this.dailySongsRaw,
    required this.publicPlaylistsRaw,
  });

  final Directory directory;
  final NeteaseMusic music;
  final AlbumArtCache art;
  final Map<String, dynamic> ferKimProfile;
  final List<Map<String, dynamic>> ferKimPlaylists;
  final Map<String, dynamic> dieLianRaw;
  final String dieLianLyric;
  final List<Map<String, dynamic>> dailySongsRaw;
  final List<Map<String, dynamic>> publicPlaylistsRaw;

  @override
  final _ShowcaseAudioOutput output = _ShowcaseAudioOutput();

  @override
  String quality = 'lossless';
  @override
  String? streamLevel = 'lossless';
  @override
  bool trial = false;
  @override
  Duration trialOffset = Duration.zero;

  Json _session = {
    'MUSIC_U': {'value': 'ferkim-preview-session', 'until': null},
    '__csrf': {'value': 'ferkim-preview-csrf', 'until': null},
  };

  @override
  Json captureSession() => {
    for (final e in _session.entries)
      e.key: Map<String, dynamic>.from(e.value as Map),
  };

  @override
  Future<void> applySession(Json snapshot) async {
    _session = {
      for (final e in snapshot.entries)
        e.key: Map<String, dynamic>.from(e.value as Map),
    };
  }

  @override
  Future<void> clearActiveSession() async => _session = {};

  @override
  Future<void> favorite(StudioTrack track, bool liked) async {}

  @override
  Future<void> play(StudioTrack track) => playAtQuality(track, quality);

  @override
  Future<void> playAtQuality(
    StudioTrack track,
    String level, {
    bool requireMatch = false,
  }) async {
    streamLevel = level;
    trial = false;
    final total = track.duration > Duration.zero
        ? track.duration
        : const Duration(milliseconds: 162751);
    final pos = track.remoteId == _dieLianId
        ? _dieLianPosition
        : Duration(milliseconds: (total.inMilliseconds * 0.36).round());
    output.emitPlaying(total, pos);
  }

  @override
  Future<List<StudioTrack>> searchCloud(String term) async {
    final res = await music.searchSongs(term);
    final songs = ((res['body'] as Map?)?['result'] as Map?)?['songs'];
    return songs is List
        ? songs.map(StudioTrack.fromCloud).whereType<StudioTrack>().toList()
        : const [];
  }

  @override
  Future<String> lyrics(StudioTrack track) async {
    if (track.remoteId == _dieLianId) return dieLianLyric;
    final res = await music.lyrics(track.remoteId);
    final lrc = ((res['body'] as Map?)?['lrc'] as Map?)?['lyric'];
    return lrc is String ? lrc : '';
  }

  @override
  Future<Uri?> artwork(StudioTrack track, {bool online = true}) =>
      art.resolve(track.id, track.art, download: online);

  @override
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  }) async {
    switch (endpoint) {
      case NeteaseEndpoint.loginStatus:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'profile': ferKimProfile},
          },
        };
      case NeteaseEndpoint.userDetail:
        if ('${parameters['uid']}' == _ferKimUid) {
          return {
            'status': 200,
            'body': {
              'code': 200,
              'level': 7,
              'listenSongs': 1678,
              'profile': ferKimProfile,
            },
          };
        }
        return music.call(endpoint, parameters);
      case NeteaseEndpoint.userDetailNew:
        return {
          'status': 200,
          'body': {'code': 200, 'data': const {}},
        };
      case NeteaseEndpoint.vipInfo:
      case NeteaseEndpoint.vipInfoV2:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {
              'redVipLevel': 7,
              'isSvip': true,
              'redplus': {
                'vipCode': 220,
                'expireTime': DateTime.now()
                    .add(const Duration(days: 180))
                    .millisecondsSinceEpoch,
              },
            },
          },
        };
      case NeteaseEndpoint.listenDataTotal:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'totalDuration': 583200},
          },
        };
      case NeteaseEndpoint.userPlaylist:
        if ('${parameters['uid']}' == _ferKimUid) {
          return {
            'status': 200,
            'body': {'code': 200, 'playlist': ferKimPlaylists},
          };
        }
        return music.call(endpoint, parameters);
      case NeteaseEndpoint.likelist:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'ids': [int.parse(_dieLianId)],
          },
        };
      case NeteaseEndpoint.recommendSongs:
        return {
          'status': 200,
          'body': {
            'code': 200,
            'data': {'dailySongs': dailySongsRaw},
          },
        };
      case NeteaseEndpoint.recommendResource:
        return {
          'status': 200,
          'body': {'code': 200, 'recommend': publicPlaylistsRaw},
        };
      case NeteaseEndpoint.personalized:
        return {
          'status': 200,
          'body': {'code': 200, 'result': publicPlaylistsRaw},
        };
      case NeteaseEndpoint.userEvent:
        return {
          'status': 200,
          'body': {'code': 200, 'events': const [], 'more': false},
        };
      default:
        return music.call(endpoint, parameters);
    }
  }

  @override
  Future<void> close() async {
    art.close();
    music.close();
    await output.close();
  }
}

void _drawRoundedShadowCard(
  img.Image canvas,
  img.Image src,
  int x,
  int y, {
  int radius = 26,
}) {
  // Subtle drop shadow
  final shadow = img.Image(width: src.width + 24, height: src.height + 24, numChannels: 4);
  img.fillRect(
    shadow,
    x1: 12,
    y1: 16,
    x2: src.width + 11,
    y2: src.height + 15,
    color: img.ColorRgba8(10, 14, 24, 48),
    radius: radius,
  );
  img.gaussianBlur(shadow, radius: 8);
  img.compositeImage(canvas, shadow, dstX: x - 12, dstY: y - 10);

  // Rounded clip for card
  final clipped = img.Image(width: src.width, height: src.height, numChannels: 4);
  final w = src.width, h = src.height;
  final r = radius.toDouble();
  for (var py = 0; py < h; py++) {
    for (var px = 0; px < w; px++) {
      var alpha = 1.0;
      double dx = 0, dy = 0;
      if (px < r && py < r) {
        dx = r - px;
        dy = r - py;
      } else if (px >= w - r && py < r) {
        dx = px - (w - 1 - r);
        dy = r - py;
      } else if (px < r && py >= h - r) {
        dx = r - px;
        dy = py - (h - 1 - r);
      } else if (px >= w - r && py >= h - r) {
        dx = px - (w - 1 - r);
        dy = py - (h - 1 - r);
      }
      if (dx > 0 || dy > 0) {
        final dist = (dx * dx + dy * dy);
        final r2 = r * r;
        if (dist > (r + 0.8) * (r + 0.8)) {
          alpha = 0;
        } else if (dist > (r - 0.8) * (r - 0.8)) {
          final d = dist > 0 ? (r + 0.8 - (dist > 0 ? _sqrt(dist) : 0)) / 1.6 : 1.0;
          alpha = d.clamp(0.0, 1.0);
        } else if (dist > r2) {
          alpha = 0.5;
        }
      }
      if (alpha <= 0) continue;
      final p = src.getPixel(px, py);
      clipped.setPixelRgba(
        px,
        py,
        p.r.toInt(),
        p.g.toInt(),
        p.b.toInt(),
        (p.a.toDouble() * alpha).round().clamp(0, 255),
      );
    }
  }
  img.compositeImage(canvas, clipped, dstX: x, dstY: y);
}

double _sqrt(double x) {
  if (x <= 0) return 0;
  var g = x * 0.5;
  for (var i = 0; i < 8; i++) {
    g = 0.5 * (g + x / g);
  }
  return g;
}

img.Image _gradientCanvas(int width, int height, img.ColorRgba8 top, img.ColorRgba8 bottom) {
  final canvas = img.Image(width: width, height: height, numChannels: 4);
  for (var y = 0; y < height; y++) {
    final t = y / (height - 1);
    final r = (top.r + (bottom.r - top.r) * t).round();
    final g = (top.g + (bottom.g - top.g) * t).round();
    final b = (top.b + (bottom.b - top.b) * t).round();
    img.drawLine(
      canvas,
      x1: 0,
      y1: y,
      x2: width - 1,
      y2: y,
      color: img.ColorRgba8(r, g, b, 255),
    );
  }
  return canvas;
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'render brand-new README media for FerKim and 蝶恋 (梶)',
    (tester) async {
      final outDir = Directory(
        Platform.environment['AONIA_README_MEDIA'] ?? 'docs/media',
      ).absolute;
      await outDir.create(recursive: true);
      final cacheDir = await Directory.systemTemp.createTemp('aonia-readme-art-');
      addTearDown(() async {
        if (cacheDir.existsSync()) await cacheDir.delete(recursive: true);
      });

      final network = _Network();
      debugNetworkImageHttpClientProvider = network.open;
      final oldShadow = debugDisableShadows;
      debugDisableShadows = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (call) async => switch (call.method) {
          'refreshRate' => 165,
          'state' => 0,
          _ => null,
        },
      );
      await DisplayRefresh.instance.refreshCapabilities();
      addTearDown(() {
        debugDisableShadows = oldShadow;
        debugNetworkImageHttpClientProvider = null;
        debugDefaultTargetPlatformOverride = null;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        );
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue();
      });

      final music = NeteaseMusic(
        offline: false,
        httpClient: IOClient(network.open()),
      );
      final art = AlbumArtCache(cacheDir, client: IOClient(network.open()));

      // Load system CJK fonts & CupertinoIcons, and fetch LIVE NetEase metadata
      final live = (await tester.runAsync(() async {
        await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
              rootBundle.load(
                'packages/cupertino_icons/assets/CupertinoIcons.ttf',
              ),
            ))
            .load();
        if (Platform.isWindows) {
          final fonts = '${Platform.environment['SystemRoot']}\\Fonts';
          final loader = FontLoader('Microsoft YaHei');
          for (final name in ['msyh.ttc', 'msyhbd.ttc']) {
            loader.addFont(
              File('$fonts/$name').readAsBytes().then(ByteData.sublistView),
            );
          }
          await loader.load();
        }

        final userRes = await music.call(NeteaseEndpoint.userDetail, {
          'uid': _ferKimUid,
        });
        final ferKimProfile = Map<String, dynamic>.from(
          (userRes['body'] as Map)['profile'] as Map,
        );
        ferKimProfile['vipType'] = 11;

        final userPlRes = await music.call(NeteaseEndpoint.userPlaylist, {
          'uid': _ferKimUid,
          'limit': 12,
        });
        final userPls = ((userPlRes['body'] as Map)['playlist'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        final dieLianRes = await music.call(NeteaseEndpoint.songDetail, {
          'ids': _dieLianId,
        });
        final dieLianRaw = Map<String, dynamic>.from(
          ((dieLianRes['body'] as Map)['songs'] as List).first as Map,
        );
        final lrcRes = await music.lyrics(_dieLianId);
        final dieLianLyric =
            (((lrcRes['body'] as Map)['lrc'] as Map?)?['lyric'] as String?) ?? '';

        final newSongsRes = await music.call(
          NeteaseEndpoint.personalizedNewsong,
          {'limit': 12},
        );
        final extraSongs = ((newSongsRes['body'] as Map)['result'] as List? ?? [])
            .whereType<Map>()
            .map((entry) => entry['song'])
            .whereType<Map>()
            .map((song) => Map<String, dynamic>.from(song))
            .where((song) => '${song['id']}' != _dieLianId)
            .take(11)
            .toList();

        final dailySongs = [dieLianRaw, ...extraSongs];

        final recPlRes = await music.call(NeteaseEndpoint.personalized, {
          'limit': 18,
        });
        final recPls = ((recPlRes['body'] as Map)['result'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        // Populate FerKim's sidebar playlists cleanly with FerKim喜欢的音乐 + real curated lists
        final sidebarPls = <Map<String, dynamic>>[
          ...userPls,
          for (final pl in recPls.take(5))
            if (!userPls.any((u) => '${u['id']}' == '${pl['id']}'))
              {
                ...pl,
                'coverImgUrl': pl['picUrl'] ?? pl['coverImgUrl'],
                'trackCount': pl['trackCount'] ?? 32,
                'creator': ferKimProfile,
                'subscribed': true,
              },
        ];

        final dieLianTrack = StudioTrack.fromCloud(dieLianRaw)!;
        final cachedArt = await art.resolve(
          dieLianTrack.id,
          dieLianTrack.art,
          download: true,
        );

        return (
          profile: ferKimProfile,
          sidebarPls: sidebarPls,
          dieLianRaw: dieLianRaw,
          dieLianTrack: dieLianTrack,
          dieLianArtPath: cachedArt!.toFilePath(),
          dieLianLyric: dieLianLyric,
          dailySongs: dailySongs,
          recPls: recPls,
        );
      }))!;

      final backend = _ReadmeBackend(
        directory: cacheDir,
        music: music,
        art: art,
        ferKimProfile: live.profile,
        ferKimPlaylists: live.sidebarPls,
        dieLianRaw: live.dieLianRaw,
        dieLianLyric: live.dieLianLyric,
        dailySongsRaw: live.dailySongs,
        publicPlaylistsRaw: live.recPls,
      );

      final frame = GlobalKey();
      const desktopSize = Size(1240, 780);
      const desktopDpr = 1.5;

      Future<void> setViewport(Size logical, double dpr) async {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(
          logical.width * dpr,
          logical.height * dpr,
        );
        await tester.binding.setSurfaceSize(logical);
      }

      await setViewport(desktopSize, desktopDpr);

      Finder keyed(String id) => find.byKey(ValueKey(id));
      Future<void> advance([int ms = 90]) async {
        await tester.runAsync(
          () => Future<void>.delayed(Duration(milliseconds: ms)),
        );
        await tester.pump(Duration(milliseconds: ms));
      }

      Future<void> until(
        Finder what, {
        int maxTicks = 100,
        bool hitTestable = true,
      }) async {
        Finder target() => hitTestable ? what.hitTestable() : what;
        for (var n = 0; n < maxTicks && target().evaluate().isEmpty; n++) {
          await advance(100);
        }
        expect(target(), findsWidgets);
      }

      Future<void> waitVisibleImages({int maxTicks = 55}) async {
        for (var n = 0; n < maxTicks; n++) {
          await advance(110);
          final raws = tester.widgetList<RawImage>(find.byType(RawImage)).toList();
          if (raws.isEmpty) continue;
          final ready = raws.where((r) => r.image != null && r.image!.width > 1).length;
          if (ready == raws.length && n >= 4) break;
        }
      }

      Future<Uint8List> capturePng({double pixelRatio = desktopDpr}) async {
        for (var n = 0; n < 4; n++) {
          await advance(80);
        }
        return (await tester.runAsync(() async {
          final boundary =
              frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: pixelRatio);
          try {
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            return bytes.buffer.asUint8List(
              bytes.offsetInBytes,
              bytes.lengthInBytes,
            );
          } finally {
            image.dispose();
          }
        }))!;
      }

      Future<void> saveShot(String fileName, {double pixelRatio = desktopDpr}) async {
        await waitVisibleImages();
        final bytes = await capturePng(pixelRatio: pixelRatio);
        await tester.runAsync(
          () => File.fromUri(outDir.uri.resolve(fileName)).writeAsBytes(bytes),
        );
      }

      // Mount full AoniaApp
      await tester.pumpWidget(
        RepaintBoundary(
          key: frame,
          child: AoniaApp(connect: () async => backend),
        ),
      );
      await until(keyed('sidebar-account'));
      await until(keyed('track-${live.dieLianTrack.id}'));
      await waitVisibleImages();

      // Start playing 《蝶恋》（作者：梶）
      await tester.tap(keyed('track-${live.dieLianTrack.id}'));
      await until(keyed('open-player'));
      backend.output.emitPlaying(
        live.dieLianTrack.duration,
        _dieLianPosition,
      );
      await waitVisibleImages();

      // 1. Discover Light & Dark (with FerKim sidebar + 《蝶恋》 Mini Player)
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      await saveShot('discover-light.png');

      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      await saveShot('discover-dark.png');

      // 2. Hero: Desktop Player Sheet open over FerKim workspace (Light Mode)
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      await advance(120);
      await tester.tap(keyed('open-player'));
      await until(keyed('sheet-fullscreen'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: desktopSize.center(Offset.zero));
      await advance(250);
      await saveShot('hero-nowplaying.png');

      // 3. Fullscreen Vinyl Player (Dark Mode - right big spinning vinyl hero + 3-style collage)
      final appearanceEl = tester.element(find.byType(CupertinoApp));
      final appearance = AppearanceScope.of(appearanceEl)!;
      appearance.setRefreshRate(165);

      Future<Uint8List> captureVinylStyle(
        FullVinylStyle style,
        Brightness mode, {
        String? saveAs,
        bool alreadyOpenSheet = false,
      }) async {
        tester.binding.platformDispatcher.platformBrightnessTestValue = mode;
        appearance.setFullVinyl(style);
        await advance(160);
        if (!alreadyOpenSheet) {
          await tester.tap(keyed('open-player'));
        }
        await mouse.moveTo(desktopSize.center(Offset.zero) + const Offset(10, 6));
        await advance(140);
        await until(keyed('sheet-fullscreen'));
        await tester.tap(keyed('sheet-fullscreen'));
        await until(keyed('exit-fullscreen'), hitTestable: false);
        await mouse.moveTo(const Offset(620, 420));
        await advance(320);
        if (saveAs != null) {
          await saveShot(saveAs);
        }
        final bytes = await capturePng(pixelRatio: 1.0);
        await mouse.moveTo(const Offset(1100, 60));
        await advance(160);
        await until(keyed('exit-fullscreen'));
        await tester.tap(keyed('exit-fullscreen'));
        await mouse.moveTo(desktopSize.center(Offset.zero));
        await advance(160);
        await until(keyed('close-sheet'));
        await tester.tap(keyed('close-sheet'));
        await advance(160);
        return bytes;
      }

      final vinylRightBytes = await captureVinylStyle(
        FullVinylStyle.right,
        Brightness.dark,
        saveAs: 'vinyl-fullscreen.png',
        alreadyOpenSheet: true,
      );
      final vinylClassicBytes = await captureVinylStyle(
        FullVinylStyle.classic,
        Brightness.dark,
      );
      final vinylTopRightBytes = await captureVinylStyle(
        FullVinylStyle.topRight,
        Brightness.light,
      );
      appearance.setFullVinyl(FullVinylStyle.classic);
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      await advance(120);

      // Compose 3-panel vinyl-styles.png
      await tester.runAsync(() async {
        final im1 = img.copyResize(img.decodePng(vinylClassicBytes)!, width: 580);
        final im2 = img.copyResize(img.decodePng(vinylRightBytes)!, width: 580);
        final im3 = img.copyResize(img.decodePng(vinylTopRightBytes)!, width: 580);
        const pad = 28;
        const gap = 22;
        final w = pad * 2 + im1.width * 3 + gap * 2;
        final h = pad * 2 + im1.height;
        final board = _gradientCanvas(
          w,
          h,
          img.ColorRgba8(242, 244, 249, 255),
          img.ColorRgba8(229, 234, 244, 255),
        );
        _drawRoundedShadowCard(board, im1, pad, pad, radius: 22);
        _drawRoundedShadowCard(board, im2, pad + im1.width + gap, pad, radius: 22);
        _drawRoundedShadowCard(board, im3, pad + (im1.width + gap) * 2, pad, radius: 22);
        await File.fromUri(
          outDir.uri.resolve('vinyl-styles.png'),
        ).writeAsBytes(img.encodePng(board));
      });

      // 4. Discover playlists 3D hover tilt & shimmer
      final recListFinder = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('recommended-list-'),
      );
      for (var step = 0; step < 10 && recListFinder.hitTestable().evaluate().length < 4; step++) {
        await tester.dragFrom(const Offset(800, 560), const Offset(0, -240));
        await advance(120);
      }
      await until(recListFinder);
      await Scrollable.ensureVisible(
        tester.element(keyed('open-discovery')),
        alignment: .04,
      );
      await waitVisibleImages();
      final hoverTarget = recListFinder.hitTestable().at(1);
      final hoverCenter = tester.getCenter(hoverTarget);
      await mouse.moveTo(hoverCenter + const Offset(28, -22));
      for (var n = 0; n < 5; n++) {
        await advance(60);
      }
      await saveShot('discover-tilt.png');
      await mouse.moveTo(const Offset(10, 10));
      await advance(200);

      // 5. Liquid Glass Mini Player + Queue Popover (with covers & artists)
      await tester.tap(keyed('mini-queue'));
      await advance(250);
      await saveShot('glass-queue.png');
      // Dismiss popover
      await tester.tapAt(const Offset(500, 120));
      await advance(200);

      // 6. FerKim's Profile Page
      await tester.tap(keyed('sidebar-account'));
      await until(keyed('profile-account-manager'));
      await waitVisibleImages();
      await saveShot('profile-ferkim.png');

      // 7. Redesigned Multi-Account Management Page (with FerKim + saved companion account)
      await tester.tap(keyed('profile-account-manager'));
      await until(keyed('active-account-hero'));
      final accState = tester.element(find.byType(AccountManagementPage));
      final accWidget = accState.widget as AccountManagementPage;
      final studio = accWidget.studio;
      // Inject a clean second saved account for the multi-account switching preview
      await tester.runAsync(() async {
        final token = await studio.accounts.beginAddAccount();
        await backend.applySession({
          'MUSIC_U': {'value': 'companion-preview-session', 'until': null},
        });
        await studio.accounts.syncCurrent(
          knownUser: SocialUser(
            '10086001',
            'Aonia 体验号',
            avatar: live.recPls.first['picUrl'] as String?,
            signature: '普通用户 · 支持看广告领时长',
            membership: const Membership(MemberTier.standard),
          ),
          knownMembership: const Membership(MemberTier.standard),
        );
        await studio.accounts.cancelAddAccount(token);
      });
      await advance(200);
      await waitVisibleImages();
      await saveShot('account-manager.png');

      // Back to workspace, then open Settings Page
      Navigator.of(tester.element(find.byType(AccountManagementPage))).pop();
      for (var n = 0; n < 6; n++) {
        await advance(90);
      }
      await until(keyed('app-settings'));
      await tester.tap(keyed('app-settings'));
      await until(keyed('refresh-rate-selector'));
      await saveShot('settings.png');
      Navigator.of(tester.element(keyed('settings-scroll'))).pop();
      for (var n = 0; n < 6; n++) {
        await advance(90);
      }

      // 8. Mobile 2-up showcase (Light Discover + Dark Player with 《蝶恋》— 梶)
      await mouse.removePointer();
      await until(keyed('nav-0'));
      await tester.tap(keyed('nav-0'));
      await advance(220);
      await setViewport(const Size(390, 882), 2.0);
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      await advance(200);
      await waitVisibleImages();
      final mobileDiscoverBytes = await capturePng(pixelRatio: 2.0);

      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      await advance(160);
      await tester.tapAt(
        tester.getTopLeft(keyed('open-player')) + const Offset(24, 24),
      );
      await advance(400);
      await waitVisibleImages();
      final mobilePlayerBytes = await capturePng(pixelRatio: 2.0);

      await tester.runAsync(() async {
        // Crop away the 38dp Windows desktop titlebar (76px @2x) so the mobile
        // cards display clean phone chrome without desktop min/max/close icons.
        img.Image cleanPhone(Uint8List raw) {
          final full = img.decodePng(raw)!;
          final cropped = img.copyCrop(
            full,
            x: 0,
            y: 76,
            width: full.width,
            height: full.height - 76,
          );
          return img.copyResize(cropped, width: 390);
        }

        final p1 = cleanPhone(mobileDiscoverBytes);
        final p2 = cleanPhone(mobilePlayerBytes);
        const pad = 36;
        const gap = 36;
        final w = pad * 2 + p1.width * 2 + gap;
        final h = pad * 2 + p1.height;
        final board = _gradientCanvas(
          w,
          h,
          img.ColorRgba8(244, 246, 251, 255),
          img.ColorRgba8(230, 235, 245, 255),
        );
        _drawRoundedShadowCard(board, p1, pad, pad, radius: 34);
        _drawRoundedShadowCard(board, p2, pad + p1.width + gap, pad, radius: 34);
        await File.fromUri(
          outDir.uri.resolve('mobile-preview.png'),
        ).writeAsBytes(img.encodePng(board));
      });

      // 9. Standalone Windows Floating Player (Light + Dark side-by-side) playing 《蝶恋》— 梶
      final parsedLyrics = parseLyrics(live.dieLianLyric);
      final floatingData = FloatingState(
        track: live.dieLianTrack.id,
        title: live.dieLianTrack.title,
        artist: live.dieLianTrack.credit,
        path: live.dieLianArtPath,
        lines: parsedLyrics,
        active: activeLyric(parsedLyrics, _dieLianPosition),
        playing: true,
        previous: true,
        next: true,
        loaded: true,
      );

      Future<Uint8List> captureFloating(Size logical, Brightness mode) async {
        await setViewport(logical, 2.0);
        await tester.pumpWidget(
          CupertinoApp(
            debugShowCheckedModeBanner: false,
            theme: CupertinoThemeData(brightness: mode),
            home: Center(
              child: RepaintBoundary(
                key: frame,
                child: SizedBox.fromSize(
                  size: logical,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: FloatingStage(
                      data: floatingData,
                      control: (_, [index]) {},
                      dock: () {},
                      close: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        for (var n = 0; n < 8; n++) {
          await advance(70);
        }
        return capturePng(pixelRatio: 2.0);
      }

      final floatLightBytes = await captureFloating(
        const Size(680, 380),
        Brightness.light,
      );
      final floatDarkBytes = await captureFloating(
        const Size(680, 380),
        Brightness.dark,
      );
      await tester.runAsync(() async {
        final f1 = img.copyResize(img.decodePng(floatLightBytes)!, width: 680);
        final f2 = img.copyResize(img.decodePng(floatDarkBytes)!, width: 680);
        const pad = 36;
        const gap = 32;
        final w = pad * 2 + f1.width * 2 + gap;
        final h = pad * 2 + f1.height;
        final board = _gradientCanvas(
          w,
          h,
          img.ColorRgba8(242, 245, 250, 255),
          img.ColorRgba8(227, 233, 244, 255),
        );
        _drawRoundedShadowCard(board, f1, pad, pad, radius: 36);
        _drawRoundedShadowCard(board, f2, pad + f1.width + gap, pad, radius: 36);
        await File.fromUri(
          outDir.uri.resolve('floating-player.png'),
        ).writeAsBytes(img.encodePng(board));
      });

      await tester.pumpWidget(const SizedBox.shrink());
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
