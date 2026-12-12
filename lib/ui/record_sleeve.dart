import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../studio/controller.dart';
import 'design.dart';
import 'tilt_surface.dart';

class RecordSleeve extends StatelessWidget {
  const RecordSleeve({
    super.key,
    required this.cover,
    required this.playing,
    this.vinyl = true,
    this.timeline,
    this.position = Duration.zero,
    this.coverKey,
  });

  final Widget cover;
  final bool playing, vinyl;
  final ValueListenable<Timeline>? timeline;
  final Duration position;
  final Key? coverKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final edge = bounds.biggest.shortestSide;
      if (edge < 3) return const SizedBox.shrink();
      final radius = (edge * .12).clamp(11.0, 30.0);
      return TiltSurface(
        angle: .065,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            if (vinyl)
              TweenAnimationBuilder<double>(
                tween: Tween(end: playing && !quiet(context) ? .29 : .205),
                duration: motionTime(context, 330),
                curve: cleanEase,
                builder: (_, amount, child) => Transform.translate(
                  offset: Offset(edge * amount, 0),
                  child: Transform.scale(scale: .92, child: child),
                ),
                child: RepaintBoundary(
                  child: _RecordRotation(
                    timeline: timeline,
                    position: position,
                    playing: playing,
                    child: const CustomPaint(painter: _Vinyl()),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x4912151c),
                    blurRadius: (edge * .095).clamp(5.0, 27.0),
                    offset: Offset(0, edge * .036),
                  ),
                ],
              ),
              child: ClipRRect(
                key: coverKey,
                borderRadius: BorderRadius.circular(radius),
                child: cover,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 完整圆形黑胶唱片：封面作为中央圆形标签，随唱片一同旋转。
class VinylDisc extends StatelessWidget {
  const VinylDisc({
    super.key,
    required this.size,
    required this.playing,
    required this.timeline,
    required this.cover,
    this.position = Duration.zero,
    this.label = .62,
  });

  final double size;
  final bool playing;
  final ValueListenable<Timeline>? timeline;
  final Duration position;
  final Widget cover;
  final double label;

  @override
  Widget build(BuildContext context) {
    if (size < 3) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0x5012151c),
            blurRadius: (size * .12).clamp(8.0, 60.0),
            offset: Offset(0, size * .04),
          ),
        ],
      ),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: _RecordRotation(
                timeline: timeline,
                position: position,
                playing: playing,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const CustomPaint(painter: _Vinyl()),
                    Align(
                      child: SizedBox.square(
                        dimension: size * label,
                        child: ClipOval(child: cover),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              child: SizedBox.square(
                dimension: (size * .024).clamp(3.0, 16.0),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xff0b0c0f),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordRotation extends StatefulWidget {
  const _RecordRotation({
    required this.playing,
    required this.position,
    required this.timeline,
    required this.child,
  });
  final bool playing;
  final Duration position;
  final ValueListenable<Timeline>? timeline;
  final Widget child;

  @override
  State<_RecordRotation> createState() => _RecordRotationState();
}

class _RecordRotationState extends State<_RecordRotation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController.unbounded(
    vsync: this,
  );
  late Duration previous = current;
  Duration get current => widget.timeline?.value.position ?? widget.position;

  @override
  void initState() {
    super.initState();
    previous = current;
    widget.timeline?.addListener(update);
  }

  void update() {
    final next = current;
    final movement = (next - previous).inMilliseconds;
    previous = next;
    if (!mounted) return;
    if (!widget.playing || quiet(context)) {
      _turns.stop();
      return;
    }
    if (movement <= 0 || movement >= 1100) return;
    // Anchor each step to the currently rendered angle (_turns.value) rather
    // than accumulating turns while the window is hidden and vsync is paused.
    final stepMs = movement.clamp(1, 300);
    final base = _turns.value % 1.0;
    _turns.value = base;
    _turns.animateTo(
      base + stepMs / 12500,
      duration: motionTime(context, stepMs),
      curve: Curves.linear,
    );
  }

  @override
  void didUpdateWidget(_RecordRotation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timeline != widget.timeline) {
      oldWidget.timeline?.removeListener(update);
      widget.timeline?.addListener(update);
      previous = current;
    } else if (oldWidget.playing != widget.playing) {
      if (!widget.playing) _turns.stop();
      previous = current;
    } else if (oldWidget.position != widget.position) {
      update();
    }
  }

  @override
  void dispose() {
    widget.timeline?.removeListener(update);
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    key: const ValueKey('vinyl-rotation'),
    turns: quiet(context) ? const AlwaysStoppedAnimation(0) : _turns,
    child: widget.child,
  );
}

class _Vinyl extends CustomPainter {
  const _Vinyl();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xff141519));
    canvas.drawCircle(
      center,
      radius - .65,
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-.70),
          colors: [
            Color(0xff1a1b20),
            Color(0xff333439),
            Color(0xff18191d),
            Color(0xff494a4e),
            Color(0xff1a1b20),
          ],
          stops: [0, .17, .50, .78, 1],
        ).createShader(bounds),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = const Color(0x2affffff);
    for (double band = .38; band < .99; band += .036) {
      canvas.drawCircle(center, radius * band, groove);
    }
    canvas.drawArc(
      bounds.deflate(1.2),
      -.40 * math.pi,
      .33 * math.pi,
      false,
      groove..color = const Color(0x6fffffff),
    );
    canvas.drawArc(
      bounds.deflate(radius * .16),
      .60 * math.pi,
      .08 * math.pi,
      false,
      groove..color = const Color(0x54ffffff),
    );
  }

  @override
  bool shouldRepaint(_Vinyl oldDelegate) => false;
}
