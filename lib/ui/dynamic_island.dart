import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../studio/controller.dart';
import '../studio/track.dart';
import 'album_backdrop.dart';
import 'appearance.dart';
import 'cloud_art.dart';
import 'design.dart';
import 'floating_wire.dart';

const dynamicIslandChannel = MethodChannel('aonia/window');

// The native host reserves the gutter as well, so the 400 × 194 player
// never has to shrink or resize the window as it leaves the screen edge.
const _panel = Size(400, 194);
const _gap = 12.0;
const _handle = Size(132, 15);

/// The caption controls whether the companion exists. Hover only controls
/// its shape. An old process finishing its exit must not reset a new one.
class DynamicIslandBridge {
  DynamicIslandBridge._();

  static final instance = DynamicIslandBridge._();
  final enabled = ValueNotifier(false);
  StudioController? studio;
  Appearance? appearance;
  Process? _child;
  int _generation = 0;
  bool _expanded = false;
  bool _fullscreenSuppressed = false;
  String? _id, _path;
  Timer? _startup;

  Future<void> toggle() async {
    if (enabled.value) {
      close();
      return;
    }
    final player = studio;
    if (player == null) return;
    final generation = ++_generation;
    enabled.value = true;
    try {
      final child = await Process.start(Platform.resolvedExecutable, [
        '--aonia-dynamic-island',
        '$pid',
      ]);
      if (generation != _generation) {
        child.kill();
        return;
      }
      _child = child;
      child.stdin.encoding = utf8;
      void disconnected() {
        if (_child == child) close();
      }

      child.stdin.done.catchError((Object _) => disconnected());
      child.stderr.drain<void>().ignore();
      playerPackets(child.stdout).listen(
        (packet) {
          if (_child == child) _receive(packet, player);
        },
        onError: (Object _) => disconnected(),
        onDone: disconnected,
      );
      _startup = Timer(const Duration(seconds: 10), disconnected);
      if (_fullscreenSuppressed) {
        _send({'type': 'visibility', 'visible': false});
      }
      player.addListener(_sync);
      appearance?.addListener(_sync);
      _sync();
    } on Exception {
      if (generation == _generation) close();
    }
  }

  /// Keep the independent desktop companion off-screen while the lyric stage
  /// owns the monitor, then restore its compact state when the stage closes.
  void setFullscreen(bool value) {
    if (_fullscreenSuppressed == value) return;
    _fullscreenSuppressed = value;
    _send({'type': 'visibility', 'visible': !value});
  }

  void _sync() {
    final player = studio;
    if (player == null || _child == null) return;
    final track = player.current;
    if (track?.id != _id) {
      _id = track?.id;
      _path = null;
      if (track != null) {
        final generation = _generation;
        player.backend.artwork(track).then((uri) {
          if (generation != _generation ||
              track.id != _id ||
              uri?.scheme != 'file') {
            return;
          }
          _path = uri!.toFilePath();
          _sync();
        }).ignore();
      }
    }
    if (!_expanded && _startup == null) return;
    _send({
      'type': 'state',
      'track': _id ?? '',
      'title': track?.title ?? 'Aonia',
      'artist': track?.credit ?? '灵动岛',
      'art': track?.art,
      'path': _path,
      'playing': player.playing,
      'previous': player.canSkip(-1),
      'next': player.canSkip(1),
      'tint': appearance?.tint.name,
      'rgb': appearance?.rgb,
      'reduceMotion': appearance?.reduceMotion == true,
      ..._time(player.timeline.value),
    });
  }

  PlayerPacket _time(Timeline value) => {
    'position': value.position.inMilliseconds,
    'total': value.total.inMilliseconds,
  };

  void _tick() {
    final player = studio;
    if (!_expanded || player == null || player.current?.id != _id) return;
    _send({'type': 'cursor', 'track': _id, ..._time(player.timeline.value)});
  }

  void _receive(PlayerPacket packet, StudioController player) {
    switch (packet['type']) {
      case 'expanded':
        _startup?.cancel();
        _startup = null;
        final show = packet['value'] == true;
        if (show == _expanded) return;
        _expanded = show;
        if (show) {
          player.timeline.addListener(_tick);
          _sync();
        } else {
          player.timeline.removeListener(_tick);
        }
      case 'control':
        final track = player.current;
        if (track == null || packet['track'] != track.id) return;
        switch (packet['action']) {
          case 'toggle':
            unawaited(player.togglePlayback());
          case 'previous':
            unawaited(player.skip(-1));
          case 'next':
            unawaited(player.skip(1));
          case 'seek':
            if (packet['position'] case final int ms) {
              unawaited(player.seek(Duration(milliseconds: ms)));
            }
        }
    }
  }

  void _send(PlayerPacket packet) {
    try {
      _child?.stdin.writeln(playerPacket(packet));
    } on StateError {
      close();
    } on IOException {
      close();
    }
  }

  void close() {
    if (!enabled.value) return;
    _generation++;
    _startup?.cancel();
    _startup = null;
    final child = _child;
    _child = null;
    studio?.timeline.removeListener(_tick);
    studio?.removeListener(_sync);
    appearance?.removeListener(_sync);
    _expanded = false;
    _id = _path = null;
    enabled.value = false;
    if (child == null) return;
    // EOF lets the child finish its exit animation even if the parent quits.
    child.stdin.close().ignore();
    child.exitCode
        .timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            child.kill();
            return -1;
          },
        )
        .ignore();
  }
}

class IslandButton extends StatelessWidget {
  const IslandButton({super.key});

  @override
  Widget build(BuildContext context) {
    final bridge = DynamicIslandBridge.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: bridge.enabled,
      builder: (_, shown, _) => RoundTool(
        key: const ValueKey('dynamic-island-button'),
        hint: false,
        label: shown ? '收回灵动岛' : '打开灵动岛',
        icon: shown
            ? CupertinoIcons.arrowtriangle_down_fill
            : CupertinoIcons.arrowtriangle_up_fill,
        iconSize: 14,
        size: 34,
        onTap: bridge.toggle,
      ),
    );
  }
}

class DynamicIslandApp extends StatefulWidget {
  const DynamicIslandApp({super.key});

  @override
  State<DynamicIslandApp> createState() => _DynamicIslandAppState();
}

class _DynamicIslandAppState extends State<DynamicIslandApp> {
  final look = Appearance();
  final timeline = ValueNotifier<Timeline>((
    position: Duration.zero,
    total: Duration.zero,
  ));
  StreamSubscription<PlayerPacket>? input;
  FloatingState? state;
  bool closing = false, shown = false, suppressed = false;

  @override
  void initState() {
    super.initState();
    stdout.encoding = utf8;
    input = playerPackets(stdin)
        .listen(accept, onDone: close, onError: (Object _) => close());
  }

  void accept(PlayerPacket packet) {
    if (!mounted || closing) return;
    if (packet['type'] == 'state') {
      final first = state == null;
      setState(() {
        state = const FloatingState().merge(packet);
        look.tint =
            StudioTint.values
                .where((color) => color.name == state!.tint)
                .firstOrNull ??
            StudioTint.graphite;
        look.rgb = packet['rgb'] as int?;
        look.reduceMotion = packet['reduceMotion'] == true;
      });
      if (first) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted || closing) return;
          try {
            await dynamicIslandChannel.invokeMethod<void>('showIsland');
            if (mounted && !closing) setState(() => shown = true);
          } on PlatformException {
            close();
          }
        });
      }
    } else if (packet['type'] == 'visibility' && packet['visible'] is bool) {
      final visible = packet['visible'] == true;
      setState(() => suppressed = !visible);
      final method = visible ? 'showIsland' : 'hideIsland';
      unawaited(dynamicIslandChannel.invokeMethod<void>(method));
      return;
    } else if (packet['type'] != 'cursor' || packet['track'] != state?.track) {
      return;
    }
    if (packet case {
      'position': final int position,
      'total': final int total,
    }) {
      timeline.value = (
        position: Duration(milliseconds: position),
        total: Duration(milliseconds: total),
      );
    }
  }

  void send(PlayerPacket packet) {
    if (!closing) stdout.writeln(playerPacket(packet));
  }

  void close() {
    if (!mounted || closing) return;
    setState(() => closing = true);
    if (!shown) quit();
  }

  void quit() => dynamicIslandChannel.invokeMethod<void>('close').ignore();

  @override
  void dispose() {
    input?.cancel();
    look.dispose();
    timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoApp(
    debugShowCheckedModeBanner: false,
    theme: const CupertinoThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: clear,
    ),
    builder: (context, _) {
      final data = state;
      if (data == null) return const SizedBox.shrink();
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations:
              look.reduceMotion || MediaQuery.disableAnimationsOf(context),
        ),
        child: AppearanceScope(
          appearance: look,
          child: DynamicIslandSurface(
            data: data,
            timeline: timeline,
            shown: shown,
            active: !suppressed,
            closing: closing,
            onClosed: quit,
            onExpanded: (value) => send({'type': 'expanded', 'value': value}),
            onRegion: (region) => dynamicIslandChannel
                .invokeMethod<void>('islandRegion', region.name)
                .ignore(),
            onControl: (action, position) => send({
              'type': 'control',
              'action': action,
              'track': data.track,
              'position': ?position,
            }),
          ),
        ),
      );
    },
  );
}

typedef IslandAction = void Function(String action, int? position);

enum IslandRegion { compact, moving, expanded }

class DynamicIslandSurface extends StatefulWidget {
  const DynamicIslandSurface({
    super.key,
    required this.data,
    required this.timeline,
    required this.shown,
    this.active = true,
    required this.closing,
    required this.onClosed,
    required this.onExpanded,
    required this.onRegion,
    required this.onControl,
  });

  final FloatingState data;
  final ValueNotifier<Timeline> timeline;
  final bool shown, active, closing;
  final VoidCallback onClosed;
  final ValueChanged<bool> onExpanded;
  final ValueChanged<IslandRegion> onRegion;
  final IslandAction onControl;

  @override
  State<DynamicIslandSurface> createState() => _DynamicIslandSurfaceState();
}

class _DynamicIslandSurfaceState extends State<DynamicIslandSurface>
    with TickerProviderStateMixin {
  late final motion = AnimationController(vsync: this);
  late final presence = AnimationController(vsync: this);
  Timer? collapse;
  bool expanded = false, inside = false, pressed = false;

  @override
  void initState() {
    super.initState();
    if (widget.shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.closing) open();
      });
    }
  }

  @override
  void didUpdateWidget(DynamicIslandSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing && !oldWidget.closing) {
      collapse?.cancel();
      motion.stop();
      widget.onRegion(IslandRegion.moving);
      presence
          .animateTo(0, duration: motionTime(context, 160), curve: stateEase)
          .then((_) {
            if (mounted) widget.onClosed();
          });
    } else if (oldWidget.active && !widget.active) {
      collapse?.cancel();
      motion.stop();
      motion.value = 0;
      inside = false;
      if (expanded) {
        expanded = false;
        widget.onExpanded(false);
      }
      widget.onRegion(IslandRegion.compact);
    } else if (!oldWidget.shown && widget.shown) {
      open();
    }
  }

  void open() {
    presence.animateTo(1, duration: motionTime(context, 150), curve: cleanEase);
    showPanel();
  }

  void showPanel() {
    collapse?.cancel();
    if (expanded || widget.closing || !widget.shown || !widget.active) return;
    expanded = true;
    widget.onRegion(IslandRegion.moving);
    widget.onExpanded(true);
    motion
        .animateTo(1, duration: motionTime(context, 320), curve: sheetEase)
        .then((_) {
          if (!mounted || !expanded || widget.closing) return;
          widget.onRegion(IslandRegion.expanded);
          if (collapse?.isActive != true) waitToCollapse();
        });
  }

  void waitToCollapse() {
    collapse?.cancel();
    if (!expanded || inside || pressed || widget.closing) return;
    collapse = Timer(const Duration(milliseconds: 500), () {
      expanded = false;
      widget.onExpanded(false);
      widget.onRegion(IslandRegion.moving);
      motion
          .animateTo(
            0,
            duration: motionTime(context, 265),
            curve: const Cubic(.42, 0, .12, 1),
          )
          .then((_) {
            if (mounted && !expanded && !widget.closing) {
              widget.onRegion(IslandRegion.compact);
            }
          });
    });
  }

  void release(PointerEvent _) {
    pressed = false;
    waitToCollapse();
  }

  void trackPointer(PointerEvent event) {
    // The morph can sweep over a stationary cursor in the sides of the
    // gutter. Only the resting shapes should trigger a new expansion.
    final point = event.localPosition;
    final over =
        _compactIslandPath(_windowSize).contains(point) ||
        _panelBounds.contains(point);
    if (over == inside) return;
    inside = over;
    if (inside) {
      showPanel();
    } else {
      waitToCollapse();
    }
  }

  @override
  void dispose() {
    collapse?.cancel();
    motion.dispose();
    presence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final backdrop = AlbumBackdrop(
      art: widget.data.art,
      path: widget.data.path,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: presence,
        child: ScaleTransition(
          scale: Tween(begin: .92, end: 1.0).animate(presence),
          alignment: Alignment.topCenter,
          child: FittedBox(
            alignment: Alignment.topCenter,
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: _panel.width,
              height: _panel.height + _gap,
              child: MouseRegion(
                key: const ValueKey('desktop-dynamic-island'),
                hitTestBehavior: HitTestBehavior.deferToChild,
                onEnter: trackPointer,
                onHover: trackPointer,
                onExit: (_) {
                  inside = false;
                  waitToCollapse();
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Keep the original trigger under a stationary pointer
                    // while the visible panel moves away from the top edge.
                    Positioned.fromRect(
                      rect: Rect.fromLTWH(
                        (_panel.width - _handle.width) / 2,
                        0,
                        _handle.width,
                        _handle.height,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            _handle.height / 2,
                          ),
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: motion,
                      child: _IslandPlayer(
                        data: widget.data,
                        timeline: widget.timeline,
                        onControl: widget.onControl,
                      ),
                      builder: (context, player) {
                        final t = motion.value;
                        final reveal = const Interval(
                          .5,
                          1,
                          curve: Curves.easeOut,
                        ).transform(t);
                        return ClipPath(
                          clipBehavior: Clip.antiAlias,
                          key: const ValueKey('island-silhouette'),
                          clipper: _IslandShape(t),
                          child: Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (_) {
                              pressed = true;
                              collapse?.cancel();
                            },
                            onPointerUp: release,
                            onPointerCancel: release,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(
                                  color: colors.paper.withValues(alpha: .58),
                                ),
                                // Keep the sampled cover palette between
                                // hovers. No blur or ticker runs at rest.
                                Opacity(opacity: t, child: backdrop),
                                if (t < .5)
                                  Positioned(
                                    top: 6 + _gap * t,
                                    left: 182,
                                    right: 182,
                                    child: DecoratedBox(
                                      key: const ValueKey(
                                        'desktop-dynamic-island-collapsed',
                                      ),
                                      decoration: BoxDecoration(
                                        color: white.withValues(
                                          alpha: .68 * (1 - t * 2),
                                        ),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                      child: const SizedBox(height: 3),
                                    ),
                                  ),
                                if (reveal > 0)
                                  Positioned.fill(
                                    top: _gap,
                                    child: IgnorePointer(
                                      ignoring: reveal < .9,
                                      child: Opacity(
                                        opacity: reveal,
                                        child: Transform.scale(
                                          alignment: Alignment.topCenter,
                                          scale: .9 + .1 * reveal,
                                          child: player,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final _windowSize = Size(_panel.width, _panel.height + _gap);
final _panelBounds = RRect.fromRectAndRadius(
  const Offset(0, _gap) & _panel,
  const Radius.circular(40),
);

Path _compactIslandPath(Size size) {
  return const _IslandShape(0).getClip(_windowSize);
}

class _IslandShape extends CustomClipper<Path> {
  const _IslandShape(this.t);
  final double t;

  @override
  Path getClip(Size size) {
    final sx = size.width / _panel.width;
    final sy = size.height / (_panel.height + _gap);
    final cx = size.width / 2;
    final top = _gap * t * sy;
    final bottom = size.height;
    final topHalf = (66 * (1 - t) + 200 * t) * sx;
    final sideHalf = (66 * (1 - t) + 200 * t) * sx;
    final bottomFlatHalf = (51 * (1 - t) + 160 * t) * sx;
    final bottomCorner = (15 * (1 - t) + 40 * t) * math.min(sx, sy);
    final topCorner = 40 * t * math.min(sx, sy);
    final topInset = topCorner;
    final compactHeight = _handle.height * sy;
    final height = compactHeight * (1 - t) + (bottom - top) * t;
    final sideBottom = top + height;
    final sideY = sideBottom - bottomCorner;
    return Path()
      ..moveTo(cx - topHalf + topInset, top)
      ..lineTo(cx + topHalf - topInset, top)
      ..cubicTo(
        cx + topHalf - topInset + topCorner * _quarterCircleKappa,
        top,
        cx + topHalf - topInset + topCorner,
        top + topCorner * (1 - _quarterCircleKappa),
        cx + topHalf,
        top + topCorner,
      )
      ..lineTo(cx + sideHalf, sideY)
      ..cubicTo(
        cx + sideHalf,
        sideY + bottomCorner * _quarterCircleKappa,
        cx + bottomFlatHalf + bottomCorner * _quarterCircleKappa,
        sideBottom,
        cx + bottomFlatHalf,
        sideBottom,
      )
      ..lineTo(cx - bottomFlatHalf, sideBottom)
      ..cubicTo(
        cx - bottomFlatHalf - bottomCorner * _quarterCircleKappa,
        sideBottom,
        cx - sideHalf,
        sideY + bottomCorner * _quarterCircleKappa,
        cx - sideHalf,
        sideY,
      )
      ..lineTo(cx - topHalf, top + topCorner)
      ..cubicTo(
        cx - topHalf,
        top + topCorner * (1 - _quarterCircleKappa),
        cx - topHalf + topCorner * (1 - _quarterCircleKappa),
        top,
        cx - topHalf + topCorner,
        top,
      )
      ..close();
  }

  @override
  bool shouldReclip(_IslandShape oldClipper) => t != oldClipper.t;
}

const _quarterCircleKappa = .5522847498307936;

class _IslandPlayer extends StatelessWidget {
  const _IslandPlayer({
    required this.data,
    required this.timeline,
    required this.onControl,
  });
  final FloatingState data;
  final ValueNotifier<Timeline> timeline;
  final IslandAction onControl;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final fallback = CloudArt(
      cloudThumbnail(data.art, 180),
      pixels: 180,
      placeholder: ColoredBox(
        color: colors.accentWash,
        child: Icon(
          CupertinoIcons.music_note_2,
          color: colors.lyricInk,
          size: 29,
        ),
      ),
    );
    final art = data.path == null
        ? fallback
        : Image.file(
            File(data.path!),
            cacheWidth: 180,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    final title = data.title.trim();
    final artist = data.artist.trim();
    Widget button(String action, String label, IconData icon, bool enabled) {
      final primary = action == 'toggle';
      return RoundTool(
        key: ValueKey('island-$action'),
        hint: false,
        label: label,
        size: 48,
        iconSize: primary ? 25 : 23,
        fill: primary ? (enabled ? colors.ink : colors.fill) : null,
        color: primary ? colors.paper : colors.ink,
        icon: icon,
        onTap: enabled ? () => onControl(action, null) : null,
      );
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: Stack(
        key: const ValueKey('desktop-dynamic-island-expanded'),
        children: [
          Positioned(
            left: 24,
            top: 22,
            right: 26,
            height: 64,
            child: Row(
              children: [
                SizedBox.square(
                  key: const ValueKey('island-cover'),
                  dimension: 64,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x38000000),
                          offset: Offset(0, 4),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: softSwap(
                      context,
                      expand: true,
                      child: KeyedSubtree(
                        key: ValueKey(data.track),
                        child: art,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: softSwap(
                    context,
                    alignment: Alignment.centerLeft,
                    lift: true,
                    child: Column(
                      key: ValueKey((data.track, title, artist)),
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty ? 'Aonia' : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            17,
                            color: colors.ink,
                            weight: FontWeight.w600,
                            height: 1.16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          artist.isEmpty ? '灵动岛' : artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            14,
                            color: colors.muted,
                            weight: FontWeight.w400,
                            height: 1.16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Align(
                  alignment: const Alignment(0, -.72),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: const Size(26, 22),
                      painter: _IslandWave(
                        timeline,
                        data.playing && !quiet(context),
                        colors.lyricInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 94,
            left: 24,
            right: 24,
            height: 30,
            child: RepaintBoundary(
              child: _IslandProgress(
                key: ValueKey(data.track),
                timeline: timeline,
                onSeek: (ms) => onControl('seek', ms),
              ),
            ),
          ),
          Positioned(
            top: 128,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 30,
              children: [
                button(
                  'previous',
                  '上一首',
                  CupertinoIcons.backward_end_fill,
                  data.previous,
                ),
                button(
                  'toggle',
                  data.playing ? '暂停播放' : '继续播放',
                  data.playing
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  data.track.isNotEmpty,
                ),
                button(
                  'next',
                  '下一首',
                  CupertinoIcons.forward_end_fill,
                  data.next,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IslandProgress extends StatefulWidget {
  const _IslandProgress({
    super.key,
    required this.timeline,
    required this.onSeek,
  });
  final ValueNotifier<Timeline> timeline;
  final ValueChanged<int> onSeek;

  @override
  State<_IslandProgress> createState() => _IslandProgressState();
}

class _IslandProgressState extends State<_IslandProgress> {
  double? drag;
  bool hover = false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Timeline>(
    valueListenable: widget.timeline,
    builder: (context, value, _) {
      final total = math.max(0, value.total.inMilliseconds);
      final enabled = total > 0;
      final position = drag == null
          ? value.position.inMilliseconds.clamp(0, total)
          : (drag! * total).round();
      final elapsed = clockText(Duration(milliseconds: position));
      final remaining = clockText(Duration(milliseconds: total - position));
      final fraction = enabled ? position / total : 0.0;
      final colors = palette(context);
      final digits = mono(12.5, color: colors.muted);
      Widget time(String label, Alignment alignment, double width) => SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: Text(label, style: digits, maxLines: 1),
        ),
      );
      return Row(
        children: [
          time(elapsed, Alignment.centerLeft, 36),
          Expanded(
            child: LayoutBuilder(
              builder: (_, bounds) {
                double at(Offset point) =>
                    (point.dx / bounds.maxWidth).clamp(0.0, 1.0);
                void preview(Offset point) => setState(() => drag = at(point));
                void commit(double fraction) {
                  widget.onSeek((fraction * total).round());
                  setState(() => drag = null);
                }

                return MouseRegion(
                  cursor: enabled
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  onEnter: (_) => setState(() => hover = true),
                  onExit: (_) => setState(() => hover = false),
                  child: GestureDetector(
                    key: const ValueKey('island-progress'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: enabled
                        ? (event) => commit(at(event.localPosition))
                        : null,
                    onHorizontalDragStart: enabled
                        ? (event) => preview(event.localPosition)
                        : null,
                    onHorizontalDragUpdate: enabled
                        ? (event) => preview(event.localPosition)
                        : null,
                    onHorizontalDragEnd: enabled
                        ? (_) => commit(drag ?? fraction)
                        : null,
                    onHorizontalDragCancel: () => setState(() => drag = null),
                    child: Semantics(
                      slider: true,
                      enabled: enabled,
                      label: '播放进度',
                      value: elapsed,
                      child: Center(
                        child: AnimatedContainer(
                          duration: motionTime(context, feedbackTime),
                          curve: cleanEase,
                          height: drag != null
                              ? 9
                              : hover && enabled
                              ? 7
                              : 4.5,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: colors.ink.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: fraction,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.lyricInk,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          time('-$remaining', Alignment.centerRight, 41),
        ],
      );
    },
  );
}

class _IslandWave extends CustomPainter {
  _IslandWave(this.timeline, this.playing, this.tint)
    : super(repaint: playing ? timeline : null);
  final ValueNotifier<Timeline> timeline;
  final bool playing;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = timeline.value.position.inMilliseconds / 1000;
    final brush = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6;
    const heights = [9.0, 19.0, 13.0, 8.0, 12.0, 7.0];
    const opacity = [.62, .82, 1.0, 1.0, .82, .62];
    for (var i = 0; i < heights.length; i++) {
      final x = 1.5 + 4.6 * i;
      final h = playing
          ? heights[i] * (.76 + .24 * math.cos(phase * (4.3 + i * .35) + i))
          : 2.5;
      canvas.drawLine(
        Offset(x, 11 - h / 2),
        Offset(x, 11 + h / 2),
        brush..color = tint.withValues(alpha: opacity[i]),
      );
    }
  }

  @override
  bool shouldRepaint(_IslandWave oldDelegate) =>
      oldDelegate.timeline != timeline ||
      oldDelegate.playing != playing ||
      oldDelegate.tint != tint;
}
