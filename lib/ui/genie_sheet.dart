import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';

/// Split points along the route animation (0 = closed in dock, 1 = fully open).
/// - Opening (`0 -> 1`): the Genie funnel runs continuously ALL THE WAY from
///   `0.0` to `1.0` until the popup has completely expanded into place.
/// - Closing (`1 -> 0`): `[1.00 -> 0.81]` (~78ms) immediately withdraws controls
///   and outer shadow with instant initial velocity (zero click latency);
///   `[0.81 -> 0.79]` commits the clean control-free card layer; `[0.79 -> 0.00]`
///   (~324ms) glides the card down a silk-light curved Genie funnel into the
///   bottom center contraction spout, from which MiniPlayer then pulls outward.
const double genieFunnelEnd = .79;
const double genieControlsStart = .81;

double genieControlsProgress(
  double routeAnimation, {
  bool closing = false,
}) {
  // On open, keep controls intact on the emerging card so the Genie animation
  // carries continuously all the way until the popup is 100% popped out.
  if (!closing) return 1.0;
  if (routeAnimation >= 1.0) return 1.0;
  if (routeAnimation <= genieControlsStart) return 0.0;
  final linear =
      ((routeAnimation - genieControlsStart) / (1.0 - genieControlsStart))
          .clamp(0.0, 1.0);
  // Immediate-start ease-out so clicking Close responds on the very first frame.
  return 1.0 - Curves.easeOutCubic.transform(1.0 - linear);
}

double genieFunnelProgress(
  double routeAnimation, {
  bool closing = true,
}) {
  if (!closing) {
    // Opening: Genie funnel spans the entire 0 -> 1 popup emergence!
    if (routeAnimation >= 1.0) return 0.0;
    if (routeAnimation <= 0.0) return 1.0;
    return (1.0 - routeAnimation).clamp(0.0, 1.0);
  }
  if (routeAnimation >= genieFunnelEnd) return 0.0;
  if (routeAnimation <= 0.0) return 1.0;
  return ((genieFunnelEnd - routeAnimation) / genieFunnelEnd).clamp(0.0, 1.0);
}

ui.FragmentProgram? _warmGenieProgram;
bool _warmingGenie = false;

Future<ui.FragmentProgram> get genieProgram =>
    ui.FragmentProgram.fromAsset('shaders/genie_warp.frag');

/// Pre-warms the Genie GLSL shader ahead of time (e.g. when MiniPlayer appears)
/// so the opening funnel renders immediately from frame 0 with zero jump.
void warmGenieShader() {
  if (_warmGenieProgram != null || _warmingGenie) return;
  _warmingGenie = true;
  unawaited(
    genieProgram.then(
      (program) {
        _warmGenieProgram = program;
        _warmingGenie = false;
      },
      onError: (Object _) {
        _warmingGenie = false;
      },
    ),
  );
}

/// Computes the pinched narrow funnel mouth rect centered on [dockRect] (or
/// bottom-center of [sourceRect] when no dock rect was measured).
Rect genieMouthRect({
  required Size canvasSize,
  required Rect sourceRect,
  Rect? dockRect,
}) {
  if (dockRect != null && !dockRect.isEmpty) {
    // Tight Aladdin's lamp spout centered right inside the MiniPlayer pill.
    final mouthWidth = (dockRect.width * .14).clamp(72.0, 124.0);
    final bottom = math
        .max(dockRect.center.dy + 14.0, sourceRect.top + 64.0)
        .clamp(64.0, canvasSize.height);
    final top = math.max(sourceRect.top + 32.0, bottom - 30.0);
    final cx = dockRect.center.dx.clamp(
      mouthWidth / 2,
      math.max(mouthWidth / 2, canvasSize.width - mouthWidth / 2),
    );
    return Rect.fromLTRB(cx - mouthWidth / 2, top, cx + mouthWidth / 2, bottom);
  }
  final mouthWidth = (sourceRect.width * .14).clamp(72.0, 124.0);
  final bottom = math.max(canvasSize.height - 26.0, sourceRect.top + 64.0);
  final cx = sourceRect.center.dx;
  return Rect.fromLTRB(
    cx - mouthWidth / 2,
    bottom - 30.0,
    cx + mouthWidth / 2,
    bottom,
  );
}

/// Smoothly retracts / blooms player card controls without disturbing the
/// underlying artwork and lyrics layout.
class GenieChromeRetract extends StatelessWidget {
  const GenieChromeRetract({
    super.key,
    required this.progress,
    required this.child,
    this.away = const Offset(0, 10),
  });

  final double progress;
  final Widget child;
  final Offset away;

  @override
  Widget build(BuildContext context) {
    if (progress >= .999) return child;
    final t = progress.clamp(0.0, 1.0);
    final scale = .96 + .04 * t;
    return IgnorePointer(
      ignoring: true,
      child: Opacity(
        opacity: t,
        child: Transform.translate(
          offset: away * (1.0 - t),
          child: Transform.scale(scale: scale, child: child),
        ),
      ),
    );
  }
}

/// Wraps the player card canvas to coordinate the two-stage transition:
/// 1. Controls and cast shadow retract/bloom via [builder] (`chromeOpacity`).
/// 2. GPU GLSL Genie funnel warps a single crisp snapshot of the clean card
///    between its live position and the bottom mini-player dock mouth.
class GenieSheetStage extends StatefulWidget {
  const GenieSheetStage({
    super.key,
    required this.animation,
    required this.cardKey,
    required this.builder,
    this.dockGlobalRect,
    this.reduced = false,
  });

  final Animation<double> animation;
  final GlobalKey cardKey;
  final Widget Function(BuildContext context, double chromeOpacity) builder;
  final Rect? dockGlobalRect;
  final bool reduced;

  @override
  State<GenieSheetStage> createState() => _GenieSheetStageState();
}

class _GenieSheetStageState extends State<GenieSheetStage> {
  final _hostKey = GlobalKey();
  ui.FragmentShader? _shader;
  ui.Image? _snapshot;
  Rect? _capturedSource;
  double _lastCaptureValue = -1;
  bool _capturing = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _shader = _warmGenieProgram?.fragmentShader();
    widget.animation.addListener(_onTick);
    if (_shader == null) unawaited(_loadShader());
  }

  @override
  void didUpdateWidget(GenieSheetStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeListener(_onTick);
      widget.animation.addListener(_onTick);
    }
  }

  Future<void> _loadShader() async {
    try {
      final program = await genieProgram;
      _warmGenieProgram = program;
      if (_disposed || !mounted) return;
      setState(() => _shader ??= program.fragmentShader());
    } on Exception {
      // Fall back gracefully if runtime shaders are unavailable.
    }
  }

  void _clearSnapshot() {
    _snapshot?.dispose();
    _snapshot = null;
    _capturedSource = null;
    _lastCaptureValue = -1;
  }

  Rect? _measureCardLocal() {
    final host = _hostKey.currentContext?.findRenderObject();
    final card = widget.cardKey.currentContext?.findRenderObject();
    if (host is! RenderBox ||
        card is! RenderBox ||
        !host.hasSize ||
        !card.hasSize ||
        card.size.isEmpty) {
      return null;
    }
    final topLeft = host.globalToLocal(card.localToGlobal(Offset.zero));
    return topLeft & card.size;
  }

  Rect? _measureDockLocal() {
    final dock = widget.dockGlobalRect;
    if (dock == null || dock.isEmpty) return null;
    final host = _hostKey.currentContext?.findRenderObject();
    if (host is! RenderBox || !host.hasSize) return null;
    final tl = host.globalToLocal(dock.topLeft);
    final br = host.globalToLocal(dock.bottomRight);
    return Rect.fromPoints(tl, br);
  }

  bool _needsRefresh(double value, {required bool closing}) {
    if (_snapshot == null) return true;
    // During close the card is already fully loaded & clean, so one snapshot
    // is exact. During open, cover art & lyrics finish decoding asynchronously
    // in the first frames — refresh periodically so the emerging funnel shows
    // live content immediately instead of freezing Frame 0's loading state.
    if (closing) return false;
    return (value - _lastCaptureValue).abs() >= .08;
  }

  void _captureNowIfReady({required bool closing}) {
    final value = widget.animation.value;
    if (_disposed || _capturing || widget.reduced) return;
    if (!_needsRefresh(value, closing: closing)) return;
    final cardObject = widget.cardKey.currentContext?.findRenderObject();
    if (cardObject is! RenderRepaintBoundary ||
        !cardObject.attached ||
        !cardObject.hasSize ||
        cardObject.size.isEmpty) {
      return;
    }
    if (cardObject.debugNeedsPaint) {
      _scheduleCapture(closing: closing);
      return;
    }
    final source = _measureCardLocal();
    if (source == null || source.isEmpty) return;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    // Cap capture dimensions (~1024px wide) so Windows GPU texture capture stays
    // sub-millisecond with zero UI hitch while staying crisp under bilinear filter.
    final maxRatio = (1024.0 / math.max(1.0, source.width)).clamp(1.0, 1.25);
    final ratio = math.min(dpr, maxRatio).clamp(1.0, 1.25);
    if (!Platform.isAndroid) {
      try {
        final image = cardObject.toImageSync(pixelRatio: ratio);
        _snapshot?.dispose();
        _snapshot = image;
        _capturedSource = source;
        _lastCaptureValue = value;
        return;
      } on Object {
        // Fall through to async capture if sync capture isn't supported.
      }
    }
    _capturing = true;
    unawaited(
      cardObject
          .toImage(pixelRatio: ratio)
          .then(
            (image) {
              _capturing = false;
              final closingNow =
                  widget.animation.status == AnimationStatus.reverse;
              if (_disposed ||
                  !mounted ||
                  genieFunnelProgress(
                        widget.animation.value,
                        closing: closingNow,
                      ) <=
                      0) {
                image.dispose();
                return;
              }
              setState(() {
                _snapshot?.dispose();
                _snapshot = image;
                _capturedSource = source;
                _lastCaptureValue = widget.animation.value;
              });
            },
            onError: (Object _) {
              _capturing = false;
            },
          ),
    );
  }

  void _scheduleCapture({required bool closing}) {
    if (_capturing) return;
    if (!_needsRefresh(widget.animation.value, closing: closing)) return;
    _capturing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _capturing = false;
      if (_disposed || !mounted) return;
      final closingNow = widget.animation.status == AnimationStatus.reverse;
      if (genieFunnelProgress(widget.animation.value, closing: closingNow) >
          0) {
        final before = _snapshot;
        _captureNowIfReady(closing: closingNow);
        if (!identical(before, _snapshot) && mounted) setState(() {});
      }
    });
  }

  void _onTick() {
    if (_disposed || !mounted) return;
    final closingNow = widget.animation.status == AnimationStatus.reverse;
    final value = widget.animation.value;
    final funnel = genieFunnelProgress(value, closing: closingNow);
    if (funnel <= 0) {
      if (_snapshot != null) {
        _clearSnapshot();
      }
    } else if (!widget.reduced && _needsRefresh(value, closing: closingNow)) {
      _captureNowIfReady(closing: closingNow);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    widget.animation.removeListener(_onTick);
    _clearSnapshot();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduced) {
      return KeyedSubtree(
        key: _hostKey,
        child: widget.builder(context, 1.0),
      );
    }
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final value = widget.animation.value;
        final status = widget.animation.status;
        final closing =
            status == AnimationStatus.reverse ||
            status == AnimationStatus.dismissed;
        if (status == AnimationStatus.dismissed && value <= 0.001) {
          return KeyedSubtree(key: _hostKey, child: const SizedBox.shrink());
        }
        final controls = genieControlsProgress(value, closing: closing);
        final funnel = genieFunnelProgress(value, closing: closing);
        final inFunnel = funnel > 0;

        if (inFunnel && _needsRefresh(value, closing: closing)) {
          _scheduleCapture(closing: closing);
        } else if (!inFunnel && _snapshot != null) {
          _clearSnapshot();
        }

        final shader = _shader;
        final snapshot = _snapshot;
        final usingShader = inFunnel && shader != null && snapshot != null;

        final liveChild = widget.builder(context, controls);
        final Widget cardLayer;
        if (usingShader) {
          // On close, freeze live painting at opacity 0 (100% loaded snapshot).
          // On open, keep opacity at 1/255 so RecordArt, CloudArt, AlbumBackdrop
          // and TrackLyrics actively decode & paint into the boundary layer so
          // the live Genie funnel shows real content right as it rises!
          cardLayer = IgnorePointer(
            ignoring: true,
            child: ExcludeSemantics(
              excluding: true,
              child: Opacity(opacity: closing ? 0 : 1 / 255, child: liveChild),
            ),
          );
        } else if (inFunnel) {
          if (snapshot == null) {
            cardLayer = IgnorePointer(
              ignoring: true,
              child: Opacity(opacity: 1 / 255, child: liveChild),
            );
          } else {
            final t = Curves.easeInOutCubic.transform(funnel);
            cardLayer = IgnorePointer(
              ignoring: true,
              child: Opacity(
                opacity: (1 - t).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, 180 * t),
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.diagonal3Values(
                      1 - .68 * t,
                      1 - .78 * t,
                      1,
                    ),
                    child: liveChild,
                  ),
                ),
              ),
            );
          }
        } else if (value < 1.0) {
          cardLayer = IgnorePointer(ignoring: true, child: liveChild);
        } else {
          cardLayer = liveChild;
        }

        return KeyedSubtree(
          key: _hostKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              cardLayer,
              if (usingShader)
                Positioned.fill(
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final canvasSize = bounds.biggest;
                        final source =
                            _capturedSource ??
                            _measureCardLocal() ??
                            Rect.fromCenter(
                              center: canvasSize.center(Offset.zero),
                              width: math.min(canvasSize.width * .78, 920),
                              height: math.min(canvasSize.height * .82, 648),
                            );
                        final target = genieMouthRect(
                          canvasSize: canvasSize,
                          sourceRect: source,
                          dockRect: _measureDockLocal(),
                        );
                        return RepaintBoundary(
                          key: const ValueKey('genie-funnel-boundary'),
                          child: CustomPaint(
                            key: const ValueKey('genie-funnel-paint'),
                            painter: _GenieFunnelPainter(
                              shader: shader,
                              image: snapshot,
                              source: source,
                              target: target,
                              progress: funnel,
                              closing: closing,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _GenieFunnelPainter extends CustomPainter {
  const _GenieFunnelPainter({
    required this.shader,
    required this.image,
    required this.source,
    required this.target,
    required this.progress,
    required this.closing,
  });

  final ui.FragmentShader shader;
  final ui.Image image;
  final Rect source;
  final Rect target;
  final double progress;
  final bool closing;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || progress >= .999) return;
    shader
      ..setFloat(0, source.left)
      ..setFloat(1, source.top)
      ..setFloat(2, source.right)
      ..setFloat(3, source.bottom)
      ..setFloat(4, target.left)
      ..setFloat(5, target.top)
      ..setFloat(6, target.right)
      ..setFloat(7, target.bottom)
      ..setFloat(8, progress)
      ..setFloat(9, closing ? 1.0 : 0.0)
      ..setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GenieFunnelPainter old) =>
      old.progress != progress ||
      old.closing != closing ||
      old.source != source ||
      old.target != target ||
      !identical(old.image, image) ||
      !identical(old.shader, shader);
}
