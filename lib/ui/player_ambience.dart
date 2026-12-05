import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import 'design.dart';
import 'refresh_rate.dart';

class AmbientMotion extends StatefulWidget {
  const AmbientMotion({
    super.key,
    required this.enabled,
    required this.period,
    required this.builder,
    this.interval = const Duration(milliseconds: 40),
  });
  final bool enabled;
  final Duration period;
  final Duration interval;
  final Widget Function(BuildContext, ValueListenable<double>) builder;

  @override
  State<AmbientMotion> createState() => _AmbientMotionState();
}

class _AmbientMotionState extends State<AmbientMotion> {
  final phase = ValueNotifier(0.0);
  Timer? timer;
  late final AppLifecycleListener lifecycle;
  AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
  bool visible = false, reduced = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onStateChange: (value) {
        state = value;
        sync();
      },
    );
  }

  void sync() {
    final foreground =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (widget.enabled && visible && foreground && !reduced) {
      if (timer != null) return;
      final interval = widget.interval;
      final start = phase.value;
      timer = Timer.periodic(interval, (clock) {
        phase.value =
            (start +
                clock.tick *
                    interval.inMilliseconds /
                    widget.period.inMilliseconds) %
            1;
      });
    } else {
      stop();
    }
  }

  void stop() {
    timer?.cancel();
    timer = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    reduced = quiet(context) || MediaQuery.highContrastOf(context);
    sync();
  }

  @override
  void didUpdateWidget(AmbientMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period ||
        oldWidget.interval != widget.interval) {
      stop();
    }
    sync();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, reduced ? kAlwaysDismissedAnimation : phase);

  @override
  void dispose() {
    stop();
    lifecycle.dispose();
    phase.dispose();
    super.dispose();
  }
}

class PlayerAmbience extends StatelessWidget {
  const PlayerAmbience({super.key, required this.playing});
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    if (colors.high) return const SizedBox.shrink();
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: DisplayRefresh.instance,
        builder: (context, _) => AmbientMotion(
          enabled: playing,
          period: const Duration(seconds: 7),
          interval: DisplayRefresh.instance.ambientInterval,
          builder: (context, phase) => Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .28, .62, 1],
                      colors: [
                        Color.fromRGBO(13, 14, 18, colors.dark ? .23 : .065),
                        clear,
                        clear,
                        Color.fromRGBO(13, 14, 18, colors.dark ? .38 : .14),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: _WaveStrip(phase: phase, colors: colors, top: true),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _WaveStrip(phase: phase, colors: colors, top: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaveStrip extends StatelessWidget {
  const _WaveStrip({
    required this.phase,
    required this.colors,
    required this.top,
  });
  final ValueListenable<double> phase;
  final StudioPalette colors;
  final bool top;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => SizedBox(
      height: top ? 60 : 66,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (var layer = 0; layer < 3; layer++)
              OverflowBox(
                minWidth: bounds.maxWidth + 68,
                maxWidth: bounds.maxWidth + 68,
                child: AnimatedBuilder(
                  animation: phase,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _WaterBand(
                        layer,
                        (layer == 1
                                ? colors.accent
                                : Color.lerp(colors.ink, colors.paper, .6)!)
                            .withValues(
                              alpha: colors.dark
                                  ? (top
                                        ? [.065, .06, .11][layer]
                                        : [.07, .065, .13][layer])
                                  : (top
                                        ? [.05, .06, .08][layer]
                                        : [.055, .065, .09][layer]),
                            ),
                        top: top,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  builder: (_, child) {
                    const speeds = [1.0, -1.0, 2.0];
                    const horizontal = [24.0, 19.0, 14.0];
                    const vertical = [3.2, 2.6, 2.0];
                    final dir = top ? -1.0 : 1.0;
                    final angle =
                        dir * speeds[layer] * phase.value * 2 * math.pi +
                        layer * 1.8 +
                        (top ? 1.1 : 0.0);
                    return Transform.translate(
                      key: ValueKey((
                        top ? 'player-wave-top' : 'player-wave',
                        layer,
                      )),
                      offset: Offset(
                        math.sin(angle) * horizontal[layer],
                        dir * math.cos(angle) * vertical[layer],
                      ),
                      child: child,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _WaterBand extends CustomPainter {
  const _WaterBand(this.layer, this.color, {this.top = false});
  final int layer;
  final Color color;
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, y = 16.0 + layer * 13;
    final relief = 14.0 - layer * 2;
    final drift = (layer - 1) * w * .09;
    final shore = Path()
      ..moveTo(-1, y + relief * .42)
      ..cubicTo(
        w * .14 + drift,
        y - relief,
        w * .27 + drift,
        y - relief,
        w * .44 + drift,
        y + relief * .26,
      )
      ..cubicTo(
        w * .62 + drift,
        y + relief * 1.7,
        w * .79 + drift,
        y - relief * .78,
        w + 1,
        y + relief * .10,
      )
      ..lineTo(w + 1, size.height + 4)
      ..lineTo(-1, size.height + 4)
      ..close();
    if (top) {
      canvas.save();
      canvas.translate(0, size.height);
      canvas.scale(1, -1);
      canvas.drawPath(shore, Paint()..color = color);
      canvas.restore();
    } else {
      canvas.drawPath(shore, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_WaterBand oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.layer != layer ||
      oldDelegate.top != top;
}
