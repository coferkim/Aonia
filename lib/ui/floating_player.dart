import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:ffi/ffi.dart' as pkg_ffi;
import 'package:flutter/scheduler.dart';

import '../studio/controller.dart';
import '../studio/lyrics.dart';
import '../studio/track.dart';
import 'appearance.dart';
import 'cloud_art.dart';
import 'design.dart';
import 'floating_layout.dart';
import 'floating_motion.dart';
import 'floating_wire.dart';
import 'liquid_surface.dart';
import 'playback_shortcuts.dart';
import 'player_presence.dart';
import 'refresh_rate.dart';
import 'sheets.dart';
import 'water_scene.dart';
import 'window_chrome.dart';

const _windowCorner = 44;

// Cached edge gradient colors + brightness handed to the native glass & AA overlay.
int _edgeTop = -1, _edgeBottom = -1;
bool? _edgeDark;
int _argb(Color c) =>
    (c.a * 255.0).round() << 24 |
    (c.r * 255.0).round() << 16 |
    (c.g * 255.0).round() << 8 |
    (c.b * 255.0).round();

void _syncPlayerEdge(Color topLeft, Color bottomRight, bool dark) {
  final tl = _argb(topLeft), br = _argb(bottomRight);
  if (tl == _edgeTop && br == _edgeBottom && _edgeDark == dark) return;
  _edgeTop = tl;
  _edgeBottom = br;
  _edgeDark = dark;
  windowChannel.invokeMethod('playerEdge', [tl, br, dark]).ignore();
}

class FloatingBridge {
  FloatingBridge._(this.studio, this.appearance, this.navigator, this.scene);
  final StudioController studio;
  final Appearance? appearance;
  final NavigatorState navigator;
  final WaterSceneLink? scene;
  static FloatingBridge? _live;
  Process? _child;
  final _ready = Completer<bool>();
  late final Future<bool> _opening = _start();
  String? _id, _artPath;
  LyricRequestKey? _lyricKey;
  Future<String>? _lyricRequest;
  List<LyricLine> _lines = [];
  int _lastIndex = -1;
  final _cursorClock = Stopwatch()..start();
  bool _closed = false, _loaded = false;

  static Future<bool> open(
    BuildContext context,
    StudioController studio, {
    WaterSceneLink? scene,
  }) {
    final previous = _live;
    if (previous != null && previous.studio == studio && !previous._closed) {
      previous._send({'type': 'raise'});
      return previous._opening;
    }
    previous?._close();
    final link = _live = FloatingBridge._(
      studio,
      AppearanceScope.of(context),
      Navigator.of(context),
      scene ?? SceneScope.maybeOf(context),
    );
    return link._opening;
  }

  static void release(StudioController studio) {
    if (_live?.studio == studio) _live?._close();
  }

  Future<bool> _start() async {
    try {
      final child = await Process.start(Platform.resolvedExecutable, [
        '--aonia-floating-player',
        '$pid',
      ]);
      if (_closed) {
        child.kill();
        return false;
      }
      _child = child;
      child.stdin.encoding = utf8;
      child.stdin.done
          .then<void>((_) {}, onError: (Object _) => _close())
          .ignore();
      child.stderr.drain<void>().ignore();
      playerPackets(child.stdout)
          .listen(_receive, onError: (Object _) => _close(), onDone: _close);
      studio.addListener(_changed);
      studio.timeline.addListener(_tick);
      appearance?.addListener(_changed);
      _changed(document: true);
      if (await _ready.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      )) {
        return !_closed;
      }
    } on Exception {
      // Keep the in-window player open when the companion cannot be started.
    }
    if (!_closed || _live == null) studio.notifyUser('桌面浮窗未能打开，仍可使用窗口内播放器');
    _close();
    return false;
  }

  void _receive(PlayerPacket message) {
    if (_closed) return;
    final track = studio.current;
    switch (message['type']) {
      case 'ready':
        if (!_ready.isCompleted) _ready.complete(true);
        _changed(document: true);
      case 'sync':
        _changed(document: true);
      case 'dock':
        windowChannel.invokeMethod('raise').ignore();
        if (!navigator.mounted) return;
        final context =
            navigator.widget.observers
                .whereType<WindowScrim>()
                .firstOrNull
                ?.currentPageContext ??
            navigator.overlay?.context;
        if (track != null && context != null && context.mounted) {
          unawaited(openPlayer(context, studio, scene: scene));
        }
      case 'control':
        if (track == null || message['track'] != track.id) return;
        switch (message['action']) {
          case 'toggle':
            unawaited(studio.togglePlayback());
          case 'next':
            unawaited(studio.skip(1));
          case 'previous':
            unawaited(studio.skip(-1));
          case 'seek':
            final index = message['index'];
            if (index is int &&
                index >= 0 &&
                index < _lines.length &&
                _lines[index].time != null) {
              unawaited(studio.seekLyric(_lines[index].time!));
            }
        }
    }
  }

  void _changed({bool document = false}) {
    if (_closed) return;
    final track = studio.current;
    final newTrack = track?.id != _id;
    final lyricKey = track == null ? null : studio.lyricKeyFor(track);
    final newLyrics = lyricKey != _lyricKey;
    if (newTrack) {
      _id = track?.id;
      _artPath = null;
      if (track != null) {
        studio.backend.artwork(track).then((uri) {
          if (_closed || _id != track.id || uri?.scheme != 'file') return;
          _artPath = uri!.toFilePath();
          _changed();
        }).ignore();
      }
    }
    if (newLyrics) {
      _lyricKey = lyricKey;
      _lines = [];
      _loaded = false;
      _lyricRequest = null;
      if (track != null) {
        final request = _lyricRequest = studio.lyricsFor(track);
        void accept(String text) {
          if (_closed || !identical(_lyricRequest, request)) return;
          _lines = parseLyrics(text);
          _loaded = true;
          _changed(document: true);
        }

        unawaited(request.then(accept, onError: (Object _) => accept('')));
      }
    }
    final lyricPos = studio.lyricPosition;
    _lastIndex = activeLyric(_lines, lyricPos);
    _cursorClock.reset();
    _send({
      'type': 'state',
      'track': _id ?? '',
      'title': track?.title ?? '',
      'artist': track?.credit ?? '',
      'art': track?.art,
      'path': _artPath,
      'playing': studio.playing,
      'previous': studio.canSkip(-1),
      'next': studio.canSkip(1),
      'tint': appearance?.tint.name,
      'finish': appearance?.finish.name,
      'brightness': appearance?.brightness?.name,
      'rgb': appearance?.rgb,
      'fontId': appearance?.fontId,
      'fontScale': appearance?.fontScale,
      'refreshRate': appearance?.refreshRate,
      'active': _lastIndex,
      'position': lyricPos.inMilliseconds,
      'loaded': _loaded,
      if (document || newLyrics)
        'lyrics': [
          for (final line in _lines) [line.time?.inMilliseconds, line.text],
        ],
    });
  }

  void _tick() {
    if (studio.current?.id != _id) return;
    final position = studio.lyricPosition;
    final index = activeLyric(_lines, position);
    if (index == _lastIndex &&
        (!studio.playing || _cursorClock.elapsedMilliseconds < 250)) {
      return;
    }
    _lastIndex = index;
    _cursorClock.reset();
    _send({
      'type': 'cursor',
      'track': _id,
      'active': index,
      'position': position.inMilliseconds,
    });
  }

  void _send(PlayerPacket data) {
    if (_closed) return;
    try {
      _child?.stdin.writeln(playerPacket(data));
    } on StateError {
      _close();
    } on IOException {
      _close();
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    if (!_ready.isCompleted) _ready.complete(false);
    if (_live == this) _live = null;
    studio.removeListener(_changed);
    studio.timeline.removeListener(_tick);
    appearance?.removeListener(_changed);
    final child = _child;
    if (child != null) {
      child.stdin.close().ignore();
      child.exitCode
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              child.kill();
              return -1;
            },
          )
          .ignore();
    }
  }
}

class FloatingPlayerApp extends StatefulWidget {
  const FloatingPlayerApp({super.key, this.onLinePresented});
  final ValueChanged<int>? onLinePresented;
  @override
  State<FloatingPlayerApp> createState() => _FloatingPlayerAppState();
}

typedef _CaptureBackdropNative =
    ffi.Int32 Function(
      ffi.Int32 padDip,
      ffi.Pointer<ffi.Uint8> outBgra,
      ffi.Int32 maxBytes,
      ffi.Pointer<ffi.Int32> outW,
      ffi.Pointer<ffi.Int32> outH,
    );
typedef _CaptureBackdropDart =
    int Function(
      int padDip,
      ffi.Pointer<ffi.Uint8> outBgra,
      int maxBytes,
      ffi.Pointer<ffi.Int32> outW,
      ffi.Pointer<ffi.Int32> outH,
    );

class _FloatingPlayerAppState extends State<FloatingPlayerApp>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final look = Appearance();
  final backdrop = ValueNotifier<ui.Image?>(null);
  FloatingState data = const FloatingState();
  StreamSubscription<PlayerPacket>? input;
  Ticker? _backdropTicker;
  _CaptureBackdropDart? _captureNative;
  ffi.Pointer<ffi.Uint8>? _captureBuf;
  int _captureCap = 0;
  ffi.Pointer<ffi.Int32>? _captureW;
  ffi.Pointer<ffi.Int32>? _captureH;
  bool firstState = true, moving = false, _decodingBackdrop = false;
  double cornerRadius = _windowCorner.toDouble();
  static const _backdropPad = 48;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(DisplayRefresh.instance.refreshCapabilities());
    _initNativeCapture();
    windowChannel.setMethodCallHandler((call) async {
      if (call.method == 'playerMoving' && mounted) {
        final value = call.arguments == true;
        if (value != moving) {
          setState(() => moving = value);
          _captureBackdropNow();
        }
      }
    });
    stdout.encoding = utf8;
    input = playerPackets(stdin)
        .listen(accept, onDone: close, onError: (Object _) => close());
  }

  void _initNativeCapture() {
    if (!Platform.isWindows) return;
    try {
      _captureNative = ffi.DynamicLibrary.process()
          .lookupFunction<_CaptureBackdropNative, _CaptureBackdropDart>(
            'aonia_capture_backdrop',
          );
      _captureW = pkg_ffi.malloc<ffi.Int32>();
      _captureH = pkg_ffi.malloc<ffi.Int32>();
      _ensureCaptureBuffer(768 * 768 * 4);
    } catch (_) {
      _captureNative = null;
    }
  }

  void _ensureCaptureBuffer(int bytes) {
    if (bytes <= _captureCap && _captureBuf != null) return;
    if (_captureBuf != null) pkg_ffi.malloc.free(_captureBuf!);
    _captureBuf = pkg_ffi.malloc<ffi.Uint8>(bytes);
    _captureCap = bytes;
  }

  void _startBackdropTicker() {
    if (_captureNative == null || _backdropTicker != null) return;
    // Capture directly on every vsync tick with zero artificial throttling;
    // unchanged frames short-circuit in C++ via memcmp.
    _backdropTicker = createTicker((_) => _captureBackdropNow())..start();
  }

  void _captureBackdropNow() {
    final capture = _captureNative;
    final wPtr = _captureW;
    final hPtr = _captureH;
    final buf = _captureBuf;
    if (!mounted ||
        _decodingBackdrop ||
        capture == null ||
        wPtr == null ||
        hPtr == null ||
        buf == null) {
      return;
    }
    wPtr.value = 0;
    hPtr.value = 0;
    var status = capture(_backdropPad, buf, _captureCap, wPtr, hPtr);
    final w = wPtr.value;
    final h = hPtr.value;
    if (status == 0 && w > 0 && h > 0 && w * h * 4 > _captureCap) {
      _ensureCaptureBuffer(w * h * 4);
      status = capture(_backdropPad, _captureBuf!, _captureCap, wPtr, hPtr);
    }
    if (status != 1 || w <= 0 || h <= 0) return;

    _decodingBackdrop = true;
    final bgra = _captureBuf!.asTypedList(w * h * 4);
    ui.decodeImageFromPixels(
      bgra,
      w,
      h,
      ui.PixelFormat.bgra8888,
      (image) {
        _decodingBackdrop = false;
        if (!mounted) {
          image.dispose();
          return;
        }
        final old = backdrop.value;
        backdrop.value = image;
        old?.dispose();
      },
    );
  }

  void close() => windowChannel.invokeMethod('close').ignore();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!firstState && state == AppLifecycleState.resumed) {
      send({'type': 'sync'});
    }
  }

  void send(PlayerPacket packet) {
    stdout.writeln(playerPacket(packet));
  }

  void accept(PlayerPacket message) {
    if (!mounted) return;
    if (message['type'] == 'raise') {
      windowChannel.invokeMethod('raise').ignore();
      return;
    }
    final next = data.merge(message);
    if (identical(next, data)) return;
    if (message['type'] == 'state') {
      look.rgb = message['rgb'] as int?;
      look.fontScale =
          (message['fontScale'] as num?)?.toDouble().clamp(.8, 1.5) ?? 1;
      final id = message['fontId'] as String?;
      if (id != look.fontId) {
        look.fontId = id;
        Appearance.loadFont(id).then((_) {
          if (mounted && look.fontId == id) setState(() {});
        }, onError: (Object _) {});
      }
      final hz = (message['refreshRate'] as num?)?.round();
      if (hz != null && hz >= 60) {
        unawaited(DisplayRefresh.instance.apply(hz));
      }
      look.brightness = Brightness.values
          .where((mode) => mode.name == next.brightness)
          .firstOrNull;
      look.tint =
          StudioTint.values
              .where((tint) => tint.name == next.tint)
              .firstOrNull ??
          StudioTint.rose;
      look.finish =
          GlassFinish.values
              .where((finish) => finish.name == next.finish)
              .firstOrNull ??
          GlassFinish.balanced;
    }
    final observe = widget.onLinePresented;
    if (observe != null &&
        (next.track != data.track || next.active != data.active)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && data.track == next.track && data.active == next.active) {
          observe(next.active);
        }
      });
    }
    setState(() => data = next);
    if (firstState) {
      firstState = false;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final nativeCorner = await windowChannel.invokeMethod<dynamic>(
          'showPlayer',
          _windowCorner,
        );
        if (mounted && nativeCorner is int && nativeCorner >= 0) {
          final nextRadius = nativeCorner.toDouble();
          if (nextRadius != cornerRadius) {
            setState(() => cornerRadius = nextRadius);
          }
        }
        if (mounted) {
          send({'type': 'ready'});
          _captureBackdropNow();
          _startBackdropTicker();
        }
      });
    }
  }

  void control(String action, [int? index]) => send({
    'type': 'control',
    'track': data.track,
    'action': action,
    'index': ?index,
  });
  Future<void> dock() async {
    await windowChannel.invokeMethod('allowDock');
    send({'type': 'dock'});
    await stdout.flush();
    close();
  }

  @override
  void dispose() {
    _backdropTicker?.dispose();
    _backdropTicker = null;
    if (_captureBuf != null) {
      pkg_ffi.malloc.free(_captureBuf!);
      _captureBuf = null;
    }
    if (_captureW != null) {
      pkg_ffi.malloc.free(_captureW!);
      _captureW = null;
    }
    if (_captureH != null) {
      pkg_ffi.malloc.free(_captureH!);
      _captureH = null;
    }
    backdrop.value?.dispose();
    backdrop.dispose();
    WidgetsBinding.instance.removeObserver(this);
    windowChannel.setMethodCallHandler(null);
    input?.cancel();
    look.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppearanceScope(
    appearance: look,
    child: CupertinoApp(
      debugShowCheckedModeBanner: false,
      title: 'Aonia Player',
      theme: CupertinoThemeData(
        brightness: look.brightness,
        scaffoldBackgroundColor: const Color(0x00000000),
      ),
      // Render directly via builder without CupertinoPageRoute so its default
      // 0x18000000 barrier never paints a dark rectangle outside the capsule
      // corners, while rebuilding reactively on every track/lyric/resize update.
      builder: (context, _) => ThemeTypography(
        look,
        child: PlaybackShortcuts(
          toggle: () {
            if (data.track.isEmpty) return false;
            control('toggle');
            return true;
          },
          child: FloatingStage(
            data: data,
            control: control,
            dock: dock,
            close: close,
            moving: moving,
            cornerRadius: cornerRadius,
            backdrop: backdrop,
          ),
        ),
      ),
    ),
  );
}

class FloatingStage extends StatelessWidget {
  const FloatingStage({
    super.key,
    required this.data,
    required this.control,
    required this.dock,
    required this.close,
    this.moving = false,
    this.cornerRadius = 44,
    this.backdrop,
  });
  final FloatingState data;
  final void Function(String action, [int? index]) control;
  final VoidCallback dock, close;
  final bool moving;
  final double cornerRadius;
  final ValueNotifier<ui.Image?>? backdrop;
  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      final colors = palette(context);
      Widget art(int pixels) {
        final placeholder = ColoredBox(
          color: colors.accentWash,
          child: Center(
            child: Icon(CupertinoIcons.music_note, color: colors.accent),
          ),
        );
        final remote = CloudArt(
          cloudThumbnail(data.art, pixels),
          pixels: pixels,
          placeholder: placeholder,
        );
        return data.path == null
            ? remote
            : Image.file(
                File(data.path!),
                cacheWidth: pixels,
                fit: BoxFit.cover,
                errorBuilder: (_, error, stack) => remote,
              );
      }

      final rimTop = white.withValues(alpha: colors.dark ? .34 : .66);
      final rimBottom = colors.surface.withValues(
        alpha: colors.dark ? .20 : .34,
      );
      _syncPlayerEdge(rimTop, rimBottom, colors.dark);
      final previous = data.previous ? () => control('previous') : null;
      final next = data.next ? () => control('next') : null;
      return DefaultTextStyle(
        style: type(16, color: colors.ink),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Large liquid-glass corners; at minimum height (88dip) radius = 44dip
            // so left and right ends form exact semicircles.
            final dynamicRadius = math.min(
              cornerRadius,
              math.max(0.0, constraints.maxHeight / 2),
            );
            return ClipRRect(
              key: const ValueKey('floating-glass-clip'),
              borderRadius: BorderRadius.circular(dynamicRadius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LiquidSurface(
                    radius: dynamicRadius,
                    panel: true,
                    windowFrame: true,
                    windowBackdrop: backdrop,
                    density: colors.dark ? .22 : .16,
                    diffusion: 0,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PlayerPresence(
                          enabled: true,
                          initiallyIdle: true,
                          holdVisible: moving,
                          builder: (context, idle) => FloatingLayout(
                            idle: idle,
                            nativeMoving: moving,
                            trackId: data.track,
                            title: data.title,
                            artist: data.artist,
                            cover: art(480),
                            lines: data.lines,
                            active: data.active,
                            playing: data.playing,
                            position: data.position,
                            loaded: data.loaded,
                            previous: previous,
                            next: next,
                            onSeek: (index) => control('seek', index),
                            controls:
                                (transport, coverRight, compact, amount) =>
                                    FloatingChrome(
                                      transport: transport,
                                      coverRight: coverRight,
                                      compact: compact,
                                      amount: amount,
                                      idle: idle,
                                      playing: data.playing,
                                      previous: previous,
                                      next: next,
                                      toggle: data.track.isEmpty
                                          ? null
                                          : () => control('toggle'),
                                      drag: () =>
                                          windowChannel.invokeMethod('drag'),
                                      resize: () =>
                                          windowChannel.invokeMethod('resize'),
                                      dock: dock,
                                      close: close,
                                    ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _LiquidWindowRim(dynamicRadius, colors),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

class _LiquidWindowRim extends CustomPainter {
  const _LiquidWindowRim(this.radius, this.colors);
  final double radius;
  final StudioPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final clamped = radius.clamp(0.0, size.shortestSide / 2);
    final outer = RRect.fromRectAndRadius(
      rect.deflate(.8),
      Radius.circular((clamped - .8).clamp(0.0, size.shortestSide / 2)),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.high
              ? [colors.ink, colors.ink]
              : [
                  white.withValues(alpha: colors.dark ? .44 : .78),
                  white.withValues(alpha: colors.dark ? .14 : .22),
                  white.withValues(alpha: colors.dark ? .10 : .16),
                  white.withValues(alpha: colors.dark ? .28 : .54),
                ],
          stops: colors.high ? null : const [0, .30, .70, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LiquidWindowRim old) =>
      old.radius != radius ||
      old.colors.dark != colors.dark ||
      old.colors.high != colors.high;
}
