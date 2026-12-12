import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'design.dart' show quiet;

/// A [ScrollController] that replaces Flutter's instant desktop mouse-wheel
/// jumps with a single-ticker, velocity-preserving critically-damped spring
/// glide so notched wheel ticks, rapid wheel spins, and high-refresh-rate
/// displays feel silky and continuous with zero frame stalls.
class SmoothScrollController extends ScrollController {
  SmoothScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
    this.wheelDuration = const Duration(milliseconds: 320),
    this.edgeBounce = true,
  });

  /// Base settling duration for a discrete mouse wheel notch.
  final Duration wheelDuration;

  /// Whether scrolling into a clamped top/bottom boundary with a wheel triggers
  /// a delicate critically-damped elastic kiss when paired with bouncing
  /// physics.
  final bool edgeBounce;

  /// When true (reduced motion / accessibility), falls back to default instant
  /// wheel scrolling.
  bool reduceMotion = false;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _SmoothScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
    wheelDuration: wheelDuration,
    edgeBounce: edgeBounce,
    reduced: () => reduceMotion,
  );
}

bool _allowsOverscroll(ScrollPhysics? physics) {
  var current = physics;
  while (current != null) {
    if (current is BouncingScrollPhysics) return true;
    current = current.parent;
  }
  return false;
}

class _SmoothWheelActivity extends ScrollActivity {
  _SmoothWheelActivity({
    required ScrollActivityDelegate delegate,
    required TickerProvider vsync,
    required Simulation simulation,
    required this.target,
  }) : _simulation = simulation,
       _velocity = simulation.dx(0),
       super(delegate) {
    _ticker = vsync.createTicker(_tick)..start();
  }

  late final Ticker _ticker;
  Simulation _simulation;
  double target;
  double _velocity;
  Duration _lastElapsed = Duration.zero;
  Duration _simOrigin = Duration.zero;
  bool _hasTicked = false;
  bool _disposed = false;

  @override
  double get velocity => _velocity;

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  void retarget({required Simulation simulation, required double target}) {
    if (_disposed) return;
    _simulation = simulation;
    this.target = target;
    _velocity = simulation.dx(0);
    // Anchor the new simulation to the last vsync timestamp so the very next
    // frame advances immediately with zero 1-frame stall on consecutive ticks.
    _simOrigin = _lastElapsed;
  }

  void _tick(Duration elapsed) {
    if (_disposed) return;
    if (!_hasTicked) {
      _hasTicked = true;
      _lastElapsed = elapsed;
      _simOrigin = elapsed;
      // On the initial frame (t == 0), position is unchanged; wait for next vsync.
      return;
    }
    _lastElapsed = elapsed;
    final t =
        (elapsed - _simOrigin).inMicroseconds / Duration.microsecondsPerSecond;
    final nextPixels = _simulation.x(t);
    _velocity = _simulation.dx(t);
    final overscroll = delegate.setPixels(nextPixels);
    if (_disposed) return;
    if (overscroll.abs() > 0.01 &&
        !_allowsOverscroll((delegate as ScrollPosition).physics)) {
      delegate.goIdle();
      return;
    }
    if (_simulation.isDone(t)) {
      delegate.setPixels(target);
      if (!_disposed) delegate.goIdle();
    }
  }

  @override
  void applyNewDimensions() {
    if (_disposed) return;
    final position = delegate as ScrollPosition;
    if (target < position.minScrollExtent ||
        target > position.maxScrollExtent) {
      delegate.goBallistic(_velocity);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    super.dispose();
  }
}

class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
    required this.wheelDuration,
    required this.edgeBounce,
    required this.reduced,
  });

  final Duration wheelDuration;
  final bool edgeBounce;
  final bool Function() reduced;

  static const _fineTolerance = Tolerance(distance: .05, velocity: .5);

  Duration _durationForDelta(double absDelta) {
    final baseMs = wheelDuration.inMilliseconds;
    // Discrete mouse wheel ticks (>= 28px) use the full velvety spring; tiny
    // high-frequency precision trackpad events stay crisp and 1:1 responsive.
    if (absDelta >= 28) return wheelDuration;
    final t = ((absDelta - 6) / 22).clamp(0.0, 1.0);
    final ms = (135 + (baseMs - 135) * t).round();
    return Duration(milliseconds: ms);
  }

  void _applySimulation(Simulation simulation, double end) {
    final previous = activity;
    if (previous is _SmoothWheelActivity) {
      previous.retarget(simulation: simulation, target: end);
      return;
    }
    beginActivity(
      _SmoothWheelActivity(
        delegate: this,
        vsync: context.vsync,
        simulation: simulation,
        target: end,
      ),
    );
  }

  void _glideTo(double target, {required double delta}) {
    final end = target.clamp(minScrollExtent, maxScrollExtent);
    final previous = activity;
    final scrollable = maxScrollExtent > minScrollExtent;
    final pushingBoundary =
        (pixels <= minScrollExtent + .1 && delta < 0) ||
        (pixels >= maxScrollExtent - .1 && delta > 0);

    if (pushingBoundary) {
      if (edgeBounce &&
          scrollable &&
          _allowsOverscroll(physics) &&
          delta.abs() >= 18) {
        final impulse = delta.sign * delta.abs().clamp(24.0, 110.0) * 3.8;
        final current = previous?.velocity ?? 0.0;
        final velocity = current.sign == impulse.sign
            ? (current * .38 + impulse).clamp(-560.0, 560.0)
            : impulse;
        final spring = SpringDescription.withDurationAndBounce(
          duration: const Duration(milliseconds: 280),
          bounce: 0,
        );
        _applySimulation(
          ScrollSpringSimulation(
            spring,
            pixels,
            end,
            velocity,
            tolerance: _fineTolerance,
          ),
          end,
        );
      } else if (previous is _SmoothWheelActivity) {
        jumpTo(end);
      }
      return;
    }

    final distance = end - pixels;
    if (distance.abs() < .1) {
      if (previous is _SmoothWheelActivity) jumpTo(end);
      return;
    }

    final speed = previous?.velocity ?? 0.0;
    final hittingEdge =
        edgeBounce &&
        scrollable &&
        _allowsOverscroll(physics) &&
        (target < minScrollExtent - 10 || target > maxScrollExtent + 10);
    double inherited = speed.sign == distance.sign ? speed : 0.0;
    if (hittingEdge) {
      // Carry momentum cleanly into the boundary so the critically-damped
      // spring produces a subtle, natural rubber-band cushion and rebound.
      final excess = target < minScrollExtent
          ? (minScrollExtent - target)
          : (target - maxScrollExtent);
      final edgeFloor = distance.sign * (excess.clamp(20.0, 120.0) * 6.5);
      if (inherited.abs() < edgeFloor.abs()) {
        inherited = edgeFloor;
      }
      inherited = inherited.clamp(-1100.0, 1100.0);
    } else {
      inherited = inherited.clamp(-distance.abs() * 14, distance.abs() * 14);
    }
    final spring = hittingEdge
        ? SpringDescription.withDurationAndBounce(
            duration: const Duration(milliseconds: 340),
            bounce: .22,
          )
        : SpringDescription.withDurationAndBounce(
            duration: _durationForDelta(delta.abs()),
            bounce: 0,
          );
    _applySimulation(
      ScrollSpringSimulation(
        spring,
        pixels,
        end,
        inherited,
        tolerance: _fineTolerance,
      ),
      end,
    );
  }

  @override
  void pointerScroll(double delta) {
    if (reduced() || delta == 0 || !hasContentDimensions) {
      super.pointerScroll(delta);
      return;
    }
    final previous = activity;
    final pending = previous is _SmoothWheelActivity ? previous.target : pixels;
    final base = (pending - pixels) * delta < 0 ? pixels : pending;
    _glideTo(base + delta, delta: delta);
  }
}

/// GPU-composited top/bottom edge feather driven directly by a
/// [ScrollController] without triggering widget rebuilds during 165Hz scroll.
class SmoothWheelScroll extends StatefulWidget {
  const SmoothWheelScroll({
    super.key,
    required this.controller,
    required this.child,
    this.wheelDuration = const Duration(milliseconds: 380),
  });

  final ScrollController? controller;
  final Widget child;
  final Duration wheelDuration;

  @override
  State<SmoothWheelScroll> createState() => _SmoothWheelScrollState();
}

class _SmoothWheelScrollState extends State<SmoothWheelScroll>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  Simulation? _simulation;
  double _target = 0;
  double _velocity = 0;
  Duration _simOrigin = Duration.zero;
  Duration _lastElapsed = Duration.zero;
  bool _hasTicked = false;

  ScrollPosition? get _position {
    final c = widget.controller;
    if (c == null || !c.hasClients || c.positions.length != 1) return null;
    final pos = c.position;
    return pos.hasContentDimensions && pos.hasPixels ? pos : null;
  }

  void _stop() {
    _ticker?.stop();
    _simulation = null;
    _velocity = 0;
    _hasTicked = false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0 || quiet(context)) return;
    final pos = _position;
    if (pos == null) return;
    final canScroll =
        (dy > 0 && pos.pixels < pos.maxScrollExtent - 0.5) ||
        (dy < 0 && pos.pixels > pos.minScrollExtent + 0.5);
    final continuing = _simulation != null && (_target - pos.pixels) * dy > 0;
    if (!canScroll && !continuing) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      if (!mounted) return;
      _applyWheelDelta((resolved as PointerScrollEvent).scrollDelta.dy);
    });
  }

  void _applyWheelDelta(double dy) {
    final pos = _position;
    if (pos == null) return;
    final active = _simulation != null;
    final sameDir = active && _velocity.sign == dy.sign;
    // Momentum boost on rapid wheel flicks so scrolling feels fluid & nimble.
    final boost = sameDir ? (1.0 + (_velocity.abs() / 2200).clamp(0.0, .55)) : 1.0;
    final delta = dy * boost;
    final base = active && (_target - pos.pixels) * delta > 0
        ? _target
        : pos.pixels;
    final end = (base + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    final distance = end - pos.pixels;
    if (distance.abs() < 0.1) {
      _stop();
      return;
    }

    final inherited = sameDir
        ? _velocity.clamp(-distance.abs() * 14, distance.abs() * 14)
        : 0.0;
    final baseMs = widget.wheelDuration.inMilliseconds;
    final durMs = dy.abs() >= 28
        ? baseMs
        : (140 + (baseMs - 140) * ((dy.abs() - 6) / 22).clamp(0.0, 1.0)).round();
    final spring = SpringDescription.withDurationAndBounce(
      duration: Duration(milliseconds: durMs),
      bounce: 0,
    );
    _target = end;
    _simulation = ScrollSpringSimulation(
      spring,
      pos.pixels,
      end,
      inherited,
      tolerance: const Tolerance(distance: .08, velocity: .8),
    );
    _velocity = _simulation!.dx(0);
    if (_ticker == null) {
      _ticker = createTicker(_tick)..start();
      _hasTicked = false;
    } else if (!_ticker!.isActive) {
      _hasTicked = false;
      _ticker!.start();
    } else {
      _simOrigin = _lastElapsed;
    }
  }

  void _tick(Duration elapsed) {
    final sim = _simulation;
    final pos = _position;
    if (!mounted || sim == null || pos == null) {
      _stop();
      return;
    }
    if (!_hasTicked) {
      _hasTicked = true;
      _lastElapsed = elapsed;
      _simOrigin = elapsed;
      return;
    }
    _lastElapsed = elapsed;
    final t =
        (elapsed - _simOrigin).inMicroseconds / Duration.microsecondsPerSecond;
    final next = sim.x(t).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _velocity = sim.dx(t);
    pos.jumpTo(next);
    if (sim.isDone(t)) {
      if ((pos.pixels - _target).abs() > 0.05) {
        pos.jumpTo(_target.clamp(pos.minScrollExtent, pos.maxScrollExtent));
      }
      _stop();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _stop(),
    onPointerSignal: _handlePointerSignal,
    child: widget.child,
  );
}

class ScrollEdgeFade extends SingleChildRenderObjectWidget {
  const ScrollEdgeFade({
    super.key,
    required this.controller,
    required super.child,
    this.topExtent = 18,
    this.bottomExtent = 22,
  });

  final ScrollController controller;
  final double topExtent, bottomExtent;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderEdgeFadeMask(controller, topExtent, bottomExtent);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _RenderEdgeFadeMask)
      ..controller = controller
      ..topExtent = topExtent
      ..bottomExtent = bottomExtent;
  }
}

class _RenderEdgeFadeMask extends RenderProxyBox {
  _RenderEdgeFadeMask(this._controller, this._topExtent, this._bottomExtent);

  ScrollController _controller;
  double _topExtent, _bottomExtent;
  double _topStrength = 0, _bottomStrength = 0;

  set controller(ScrollController value) {
    if (identical(_controller, value)) return;
    if (attached) _controller.removeListener(_onScroll);
    _controller = value;
    if (attached) {
      _controller.addListener(_onScroll);
      _sync(repaint: true);
    }
  }

  set topExtent(double value) {
    if (_topExtent == value) return;
    _topExtent = value;
    _sync(repaint: true);
  }

  set bottomExtent(double value) {
    if (_bottomExtent == value) return;
    _bottomExtent = value;
    _sync(repaint: true);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller.addListener(_onScroll);
    _sync(repaint: false);
  }

  @override
  void detach() {
    _controller.removeListener(_onScroll);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    _sync(repaint: false);
  }

  void _onScroll() => _sync(repaint: true);

  void _sync({required bool repaint}) {
    double top = 0, bottom = 0;
    if (_controller.hasClients) {
      final pos = _controller.position;
      if (pos.hasContentDimensions) {
        top = (pos.pixels / math.max(1.0, _topExtent)).clamp(0.0, 1.0);
        bottom =
            ((pos.maxScrollExtent - pos.pixels) / math.max(1.0, _bottomExtent))
                .clamp(0.0, 1.0);
      }
    }
    if ((top - _topStrength).abs() <= .005 &&
        (bottom - _bottomStrength).abs() <= .005) {
      return;
    }
    final was = alwaysNeedsCompositing;
    _topStrength = top;
    _bottomStrength = bottom;
    if (was != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
    if (repaint) markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing =>
      child != null && (_topStrength > 0 || _bottomStrength > 0);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!alwaysNeedsCompositing || size.isEmpty) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    const opaque = Color(0xffffffff);
    final topColor = opaque.withValues(alpha: 1 - _topStrength);
    final bottomColor = opaque.withValues(alpha: 1 - _bottomStrength);
    final topStop = math.min(.22, _topExtent / size.height);
    final bottomStop = math.min(.22, _bottomExtent / size.height);
    final mask = (layer as ShaderMaskLayer? ?? ShaderMaskLayer())
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, opaque, opaque, bottomColor],
        stops: [0, topStop, 1 - bottomStop, 1],
      ).createShader(Offset.zero & size)
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}
