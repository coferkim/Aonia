import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import 'design.dart';

/// Exact critical damping, preserving velocity across pointer reversals.
class TiltSpring {
  double target = 0;
  double value = 0;
  double _velocity = 0;

  void reset() {
    value = target = _velocity = 0;
  }

  bool advance(double seconds, double rate) {
    if (target == value && _velocity == 0) return false;
    final displacement = value - target;
    final impulse = _velocity + rate * displacement;
    final decay = math.exp(-rate * seconds);
    value = target + (displacement + impulse * seconds) * decay;
    _velocity = (_velocity - rate * impulse * seconds) * decay;
    if ((target - value).abs() < .0005 && _velocity.abs() < .015) {
      value = target;
      _velocity = 0;
      return false;
    }
    return true;
  }
}

class TiltSurface extends StatefulWidget {
  const TiltSurface({super.key, required this.child, this.angle = .095});
  final Widget child;
  final double angle;
  @override
  State<TiltSurface> createState() => _TiltSurfaceState();
}

class _TiltSurfaceState extends State<TiltSurface>
    with SingleTickerProviderStateMixin {
  final _x = TiltSpring(), _y = TiltSpring();
  late final Ticker _ticker = createTicker(_frame);
  Duration? _previous;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = quiet(context);
    if (_reduced) {
      _ticker.stop();
      _x.reset();
      _y.reset();
    }
  }

  void _follow(PointerEvent event) {
    if (_reduced || event.kind == PointerDeviceKind.touch) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    _aim(
      (event.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
      (event.localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
    );
  }

  void _aim(double dx, double dy) {
    if (_x.target == dx && _y.target == dy) return;
    _x.target = dx;
    _y.target = dy;
    if (!_ticker.isActive) {
      _previous = null;
      _ticker.start();
    }
  }

  void _frame(Duration elapsed) {
    final dt = _previous == null
        ? 1 / 120
        : (elapsed - _previous!).inMicroseconds / 1e6;
    _previous = elapsed;
    final movingX = _x.advance(dt, 39);
    final movingY = _y.advance(dt, 39);
    if (!movingX && !movingY) _ticker.stop();
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: _follow,
    onHover: _follow,
    onExit: (_) => _aim(0, 0),
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, -.0012)
        ..rotateX(-_y.value * widget.angle)
        ..rotateY(_x.value * widget.angle),
      child: widget.child,
    ),
  );
}
