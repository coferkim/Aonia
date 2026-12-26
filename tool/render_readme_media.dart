import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/library/native_audio.dart';
import 'package:aonia/main.dart';
import 'package:aonia/studio/album_art_cache.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/refresh_rate.dart';
import 'package:aonia/ui/window_chrome.dart' show windowChannel;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';

const _ferKimUid = '4894841228';
const _winterId = '2758289151'; // 万乐体、鱼骨妹《冬与你》
const _letGoId = '1333336513'; // Beau Young Prince, Let Go
const _winterPosition = Duration(milliseconds: 59300);
const _letGoPosition = Duration(milliseconds: 19900);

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
    required this.catalogLyrics,
    required this.dailySongsRaw,
    required this.publicPlaylistsRaw,
  });

  final Directory directory;
  final NeteaseMusic music;
  final AlbumArtCache art;
  final Map<String, dynamic> ferKimProfile;
  final List<Map<String, dynamic>> ferKimPlaylists;
  final Map<String, String> catalogLyrics;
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
    bool Function()? shouldStart,
  }) async {
    if (shouldStart != null && !shouldStart()) return;
    streamLevel = level;
    trial = false;
    final total = track.duration > Duration.zero
        ? track.duration
        : const Duration(milliseconds: 162751);
    final pos = track.remoteId == _letGoId ? _letGoPosition : _winterPosition;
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
    return catalogLyrics[track.remoteId] ?? '';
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
      case NeteaseEndpoint.vipInfo:
      case NeteaseEndpoint.vipInfoV2:
      case NeteaseEndpoint.listenDataTotal:
        return {
          'status': 200,
          'body': {'code': 200, 'data': const {}},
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
            'ids': [int.parse(_winterId)],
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

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('render Aonia with FerKim’s public profile, 冬与你 and Let Go', (
    tester,
  ) async {
    final outDir = Directory(
      Platform.environment['AONIA_README_MEDIA'] ?? 'build/readme-media',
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
      expect(ferKimProfile['nickname'], 'FerKim');

      final userPlRes = await music.call(NeteaseEndpoint.userPlaylist, {
        'uid': _ferKimUid,
        'limit': 12,
      });
      final userPls = ((userPlRes['body'] as Map)['playlist'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      // Read public song metadata only. No audio, cookies or user library
      // are loaded from the computer. The playback clock is a test double.
      final catalogLyrics = <String, String>{};
      final songs = <Map<String, dynamic>>[];
      for (final id in [_winterId, _letGoId]) {
        final res = await music.call(NeteaseEndpoint.songDetail, {'ids': id});
        final raw = Map<String, dynamic>.from(
          ((res['body'] as Map)['songs'] as List).first as Map,
        );
        final track = StudioTrack.fromCloud(raw)!;
        expect(track.title, id == _winterId ? '冬与你' : 'Let Go');
        songs.add(raw);
        final lyrics = await music.call(NeteaseEndpoint.lyricNew, {'id': id});
        final body = lyrics['body'] as Map;
        final yrc = body['yrc']?['lyric'] as String? ?? '';
        final lrc = body['lrc']?['lyric'] as String? ?? '';
        catalogLyrics[id] = yrc.trim().isEmpty ? lrc : yrc;
        expect(parseLyrics(catalogLyrics[id]!), isNotEmpty);
        expect(
          await art.resolve(track.id, track.art, download: true),
          isNotNull,
        );
      }
      final newSongsRes = await music.call(
        NeteaseEndpoint.personalizedNewsong,
        {'limit': 12},
      );
      final extraSongs = ((newSongsRes['body'] as Map)['result'] as List? ?? [])
          .whereType<Map>()
          .map((entry) => entry['song'])
          .whereType<Map>()
          .map((song) => Map<String, dynamic>.from(song))
          .where((song) => !catalogLyrics.containsKey('${song['id']}'))
          .take(10)
          .toList();

      final dailySongs = [...songs, ...extraSongs];

      final recPlRes = await music.call(NeteaseEndpoint.personalized, {
        'limit': 18,
      });
      final recPls = ((recPlRes['body'] as Map)['result'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      return (
        profile: ferKimProfile,
        sidebarPls: userPls,
        winter: StudioTrack.fromCloud(songs.first)!,
        letGo: StudioTrack.fromCloud(songs.last)!,
        lyrics: catalogLyrics,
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
      catalogLyrics: live.lyrics,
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

    Future<void> waitVisibleImages({int maxTicks = 16}) async {
      for (var n = 0; n < maxTicks; n++) {
        await advance(110);
        final raws = tester
            .widgetList<RawImage>(find.byType(RawImage))
            .toList();
        if (raws.isEmpty) continue;
        final ready = raws
            .where((r) => r.image != null && r.image!.width > 1)
            .length;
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

    Future<void> saveShot(
      String fileName, {
      double pixelRatio = desktopDpr,
    }) async {
      debugPrint('Capturing $fileName');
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
    final appearance = AppearanceScope.of(
      tester.element(find.byType(CupertinoApp)),
    )!;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));

    Future<void> play(StudioTrack song, Duration position) async {
      final row = keyed('track-${song.id}');
      await until(row);
      // The byline is a separate link. Hit the cover to play the song.
      await tester.tapAt(tester.getTopLeft(row) + const Offset(22, 22));
      await until(keyed('open-player'));
      await advance(300);
      expect(
        tester.widget<MiniPlayer>(find.byType(MiniPlayer)).studio.current?.id,
        song.id,
      );
      backend.output.emitPlaying(song.duration, position);
      await waitVisibleImages();
    }

    Future<void> sheet() async {
      await tester.tapAt(
        tester.getTopLeft(keyed('open-player')) + const Offset(24, 24),
      );
      await advance(320);
      await mouse.moveTo(desktopSize.center(Offset.zero));
      await advance(550);
      await until(keyed('sheet-fullscreen'));
    }

    Future<void> fullscreen(LyricScene scene, String name) async {
      appearance.setLyricScene(scene);
      await mouse.moveTo(const Offset(618, 381));
      await advance(150);
      await tester.tap(keyed('sheet-fullscreen'));
      await until(keyed('exit-fullscreen'), hitTestable: false);
      await advance(480);
      await mouse.moveTo(const Offset(633, 472));
      await advance(220);
      await saveShot(name);
      await mouse.moveTo(const Offset(1120, 60));
      await advance(330);
      await until(keyed('exit-fullscreen'));
      await tester.tap(keyed('exit-fullscreen'));
      await advance(470);
      await mouse.moveTo(desktopSize.center(Offset.zero));
      await advance(350);
      await until(keyed('close-sheet'));
    }

    await play(live.winter, _winterPosition);
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.light;
    await saveShot('winter-library.png');

    // Capture FerKim's profile page with 1.7.3 Graphite + 冬与你 playing.
    await tester.tap(keyed('sidebar-account'));
    await advance(650);
    await saveShot('profile-ferkim.png');

    // Capture queue popover over FerKim's profile/discover with 冬与你 & Let Go.
    await tester.tap(keyed('mini-queue'));
    await advance(420);
    await saveShot('glass-queue.png');
    await tester.tapAt(const Offset(240, 140));
    await advance(380);

    // Capture 1.7.3 Settings page (Graphite default, 通透|均衡|浓郁, Cover wallpaper).
    appearance.setAppBackgroundMode(AppBackgroundMode.cover);
    await advance(420);
    await tester.tap(find.byIcon(CupertinoIcons.slider_horizontal_3).first);
    await advance(520);
    await saveShot('settings.png');
    await tester.tap(find.byIcon(CupertinoIcons.chevron_back).first);
    await advance(420);
    await tester.tap(find.text('推荐').first);
    await advance(420);

    await sheet();
    await saveShot('winter-player.png');
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    appearance.setFullVinyl(FullVinylStyle.right);
    await fullscreen(LyricScene.classic, 'winter-vinyl.png');
    await fullscreen(LyricScene.focus, 'winter-duet.png');
    await tester.tap(keyed('close-sheet'));
    await advance(540);
    await play(live.letGo, _letGoPosition);
    await saveShot('let-go-library.png');
    await sheet();
    await saveShot('let-go-player.png');
    await fullscreen(LyricScene.orbit, 'let-go-orbit.png');
    backend.output.emitPlaying(
      live.letGo.duration,
      const Duration(milliseconds: 26400),
    );
    await advance(600);
    await fullscreen(LyricScene.chat, 'let-go-chat.png');
    await tester.tap(keyed('close-sheet'));
    await advance(540);
    await mouse.removePointer();

    // Keep Windows platform font loading for crisp glyphs; caption is cropped when compositing mobile preview.
    await setViewport(const Size(390, 844), 2.0);
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.light;
    await advance(520);
    await saveShot('let-go-compact.png', pixelRatio: 2);
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    await advance(320);
    await tester.tapAt(
      tester.getTopLeft(keyed('open-player')) + const Offset(24, 24),
    );
    await advance(680);
    await saveShot('let-go-compact-player.png', pixelRatio: 2);
    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: const Timeout(Duration(minutes: 5)));
}
