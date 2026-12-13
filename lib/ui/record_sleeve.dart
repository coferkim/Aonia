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
      return PlaybackScale(
        playing: playing,
        child: TiltSurface(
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
                    child: RecordRotation(
                      timeline: timeline,
                      position: position,
                      playing: playing,
                      child: const CustomPaint(painter: VinylPainter()),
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
    return PlaybackScale(
      playing: playing,
      child: DecoratedBox(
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
                child: RecordRotation(
                  timeline: timeline,
                  position: position,
                  playing: playing,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const CustomPaint(painter: VinylPainter()),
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
      ),
    );
  }
}

class PlaybackScale extends StatelessWidget {
  const PlaybackScale({
    super.key,
    required this.playing,
    required this.child,
    this.paused = .93,
  });
  final bool playing;
  final double paused;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: playing || quiet(context) ? 1 : paused,
    duration: motionTime(context, playing ? 145 : 120),
    curve: cleanEase,
    child: child,
  );
}

/// Drive the spinning surface from short decoder samples. Each new animation
/// starts at the painted pose, so a backgrounded window can never queue turns.
class RecordRotation extends StatefulWidget {
  const RecordRotation({
    super.key,
    required this.playing,
    this.position = Duration.zero,
    this.timeline,
    required this.child,
    this.periodMs = 12500,
    this.rotationKey = const ValueKey('vinyl-rotation'),
  });
  final bool playing;
  final Duration position;
  final ValueListenable<Timeline>? timeline;
  final Widget child;
  final int periodMs;
  final Key rotationKey;

  @override
  State<RecordRotation> createState() => _RecordRotationState();
}

class _RecordRotationState extends State<RecordRotation>
    with SingleTickerProviderStateMixin {
  late final AnimationController turns = AnimationController.unbounded(
    vsync: this,
  );
  late Duration previous;
  bool visible = false, reduced = false;
  late final AppLifecycleListener lifecycle;

  Duration get current => widget.timeline?.value.position ?? widget.position;
  bool get active =>
      visible &&
      !reduced &&
      widget.playing &&
      switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.resumed || AppLifecycleState.inactive || null => true,
        _ => false,
      };

  void reset() {
    turns.stop();
    previous = current;
  }

  @override
  void initState() {
    super.initState();
    previous = current;
    widget.timeline?.addListener(update);
    lifecycle = AppLifecycleListener(onStateChange: (_) => reset());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final calm = quiet(context);
    if (visible != shown || reduced != calm) {
      visible = shown;
      reduced = calm;
      reset();
    }
  }

  void update() {
    final next = current;
    final ms = (next - previous).inMilliseconds;
    previous = next;
    if (!active || ms <= 0 || ms > 500) {
      turns.stop();
      return;
    }
    // The mini-player gets ~120 ms ticks and detached windows get ~250 ms.
    // Extend each segment through ordinary delivery jitter with the same speed.
    final span = (ms + 42).clamp(90, 350);
    turns.animateTo(
      turns.value + span / widget.periodMs,
      duration: Duration(milliseconds: span),
      curve: Curves.linear,
    );
  }

  @override
  void didUpdateWidget(RecordRotation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timeline != widget.timeline) {
      oldWidget.timeline?.removeListener(update);
      widget.timeline?.addListener(update);
      reset();
    } else if (oldWidget.playing != widget.playing) {
      reset();
    } else if (oldWidget.position != widget.position) {
      update();
    }
  }

  @override
  void dispose() {
    lifecycle.dispose();
    widget.timeline?.removeListener(update);
    turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: turns,
    child: RepaintBoundary(child: widget.child),
    builder: (_, child) => Transform.rotate(
      key: widget.rotationKey,
      angle: reduced ? 0 : turns.value * 2 * math.pi,
      child: child,
    ),
  );
}

class VinylPainter extends CustomPainter {
  const VinylPainter();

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
  bool shouldRepaint(VinylPainter oldDelegate) => false;
}
