import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show Ticker;

import 'design.dart';
import 'refresh_rate.dart';

class AmbientMotion extends StatefulWidget {
  const AmbientMotion({
    super.key,
    required this.enabled,
    required this.period,
    required this.builder,
    this.interval,
  });
  final bool enabled;
  final Duration period;
  final Duration? interval;
  final Widget Function(BuildContext, ValueListenable<double>) builder;

  @override
  State<AmbientMotion> createState() => _AmbientMotionState();
}

class _AmbientMotionState extends State<AmbientMotion>
    with SingleTickerProviderStateMixin {
  final phase = ValueNotifier(0.0);
  Ticker? _ticker;
  Timer? _timer;
  Duration? _timerStep;
  double _anchor = 0.0;
  late final AppLifecycleListener lifecycle;
  AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
  bool visible = false, reduced = false;

  bool get _useVsyncTicker => WidgetsBinding.instance is AoniaWidgetsBinding;

  @override
  void initState() {
    super.initState();
    DisplayRefresh.instance.addListener(_onRefreshRateChanged);
    lifecycle = AppLifecycleListener(
      onStateChange: (value) {
        state = value;
        sync();
      },
    );
  }

  void _onRefreshRateChanged() {
    if (_useVsyncTicker || widget.interval != null || _timer == null) return;
    final next = DisplayRefresh.instance.ambientInterval;
    if (_timerStep != next) {
      stop();
      sync();
    }
  }

  void _onTick(Duration elapsed) {
    final periodUs = widget.period.inMicroseconds;
    if (periodUs <= 0) return;
    phase.value = (_anchor + elapsed.inMicroseconds / periodUs) % 1.0;
  }

  void sync() {
    final foreground =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (widget.enabled && visible && foreground && !reduced) {
      if (_useVsyncTicker) {
        _ticker ??= createTicker(_onTick);
        if (!_ticker!.isActive) {
          _anchor = phase.value;
          _ticker!.start();
        }
      } else {
        if (_timer != null) return;
        final target = widget.interval ?? DisplayRefresh.instance.ambientInterval;
        final step = target > Duration.zero
            ? target
            : const Duration(milliseconds: 16);
        final periodUs = widget.period.inMicroseconds;
        if (periodUs <= 0) return;
        final start = phase.value;
        _timerStep = step;
        _timer = Timer.periodic(step, (clock) {
          phase.value = (start + clock.tick * step.inMicroseconds / periodUs) % 1.0;
        });
      }
    } else {
      stop();
    }
  }

  void stop() {
    if (_ticker?.isActive == true) {
      _anchor = phase.value;
      _ticker!.stop();
    }
    _timer?.cancel();
    _timer = null;
    _timerStep = null;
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
    DisplayRefresh.instance.removeListener(_onRefreshRateChanged);
    stop();
    _ticker?.dispose();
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
      child: RepaintBoundary(
        child: AmbientMotion(
          enabled: playing,
          period: const Duration(seconds: 7),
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
