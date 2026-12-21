part of 'lyric_view.dart';

/// One camera for both the fixed credit and the scrolling score. Only the
/// camera and the particle painter listen to the ambient clock. Playback time
/// independently controls the current row and its light.
class SnowStage extends StatelessWidget {
  const SnowStage({
    super.key,
    required this.track,
    required this.playing,
    required this.child,
  });

  final StudioTrack track;
  final bool playing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final look = AppearanceScope.of(context);
    final still = quiet(context) || colors.high;
    final blur = _snowBlurEnabled(context);
    final flakes = !still && (look?.snowflakes ?? true);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          if (w <= 0 || h <= 0) return const SizedBox.shrink();
          final metrics = _SnowLayout(Size(w, h));
          final plane = Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(top: metrics.headerHeight, child: child),
              _SnowCredit(track: track, layout: metrics, blur: blur),
            ],
          );
          return AmbientMotion(
            enabled: playing && !still,
            period: const Duration(seconds: 36),
            builder: (context, phase) => Stack(
              fit: StackFit.expand,
              children: [
                if (flakes)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const ValueKey('snow-field'),
                          painter: _Snowfall(
                            phase,
                            dark: colors.dark,
                            blur: blur,
                          ),
                          willChange: true,
                        ),
                      ),
                    ),
                  ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: blur && playing ? 1.0 : 0.0, end: 0),
                  duration: motionTime(context, 1550),
                  curve: Curves.easeOutCubic,
                  child: plane,
                  builder: (context, entrance, child) {
                    final defocus = blur ? entrance : 0.0;
                    final sigma = math.min(h, w) * .016 * defocus;
                    return ValueListenableBuilder<double>(
                      valueListenable: phase,
                      child: ImageFiltered(
                        enabled: sigma > .12,
                        imageFilter: ImageFilter.blur(
                          sigmaX: sigma,
                          sigmaY: sigma,
                        ),
                        child: child,
                      ),
                      builder: (context, value, child) => Transform(
                        key: const ValueKey('snow-camera'),
                        alignment: const Alignment(0, .06),
                        transform: still
                            ? Matrix4.identity()
                            : _camera(metrics.size, value, defocus),
                        child: child,
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Slow travel plus a shorter hand-held arc. All frequencies close on
  // the same 36 s period, including their velocities at the loop seam.
  static Matrix4 _camera(Size size, double phase, double entrance) {
    final t = 2 * math.pi * phase;
    final h = size.height;
    final reach = math.min(h, size.width * 1.22);
    final x = reach * (.014 * math.sin(8 * t) + .009 * math.sin(15 * t + .8));
    final y = h * (.008 * math.sin(14 * t + .3) + .004 * math.sin(23 * t));
    final roll =
        -.058 + .024 * math.sin(11 * t + 1.6) + .012 * math.sin(17 * t);
    final yaw = .34 + .09 * math.sin(6 * t + .15);
    final zoom = 1.0 + .012 * math.sin(7 * t) + .24 * entrance;
    return Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..setEntry(3, 2, -.74 / h)
      ..rotateZ(roll - .13 * entrance)
      ..rotateY(yaw)
      ..rotateX(.085 + .025 * math.sin(9 * t))
      ..scaleByDouble(zoom, zoom, 1, 1);
  }
}

bool _snowBlurEnabled(BuildContext context) {
  final colors = palette(context);
  return !quiet(context) &&
      !colors.high &&
      !colors.antiGhosting &&
      (AppearanceScope.of(context)?.snowBlur ?? true);
}

class _SnowLayout {
  const _SnowLayout(this.size);
  final Size size;
  double get titleSize => (size.height * .041).clamp(20, 57);
  double get artistSize => (size.height * .022).clamp(13, 30);
  double get titleY => math.max(
    size.height * .117,
    size.width < 760 ? (size.height < 460 ? 67.0 : 87.0) : 52.0,
  );
  double get artistY => titleY + titleSize * 1.35;
  double get headerHeight =>
      math.max(size.height * .226, artistY + artistSize * 1.13);
  double get width => math.min(size.width * .76, size.height * .97);
}

class _SnowCredit extends StatelessWidget {
  const _SnowCredit({
    required this.track,
    required this.layout,
    required this.blur,
  });
  final StudioTrack track;
  final _SnowLayout layout;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final ink = colors.dark ? white : colors.ink;
    final h = layout.size.height;
    Widget label(String key, String value, double y, double size, bool title) {
      final style = type(
        size,
        height: 1.12,
        weight: title ? FontWeight.w500 : FontWeight.w400,
        color: ink.withValues(alpha: title || colors.high ? 1 : .71),
      ).copyWith(letterSpacing: size * (title ? .035 : .06));
      return Positioned(
        top: y - size * .64,
        height: size * 1.28,
        left: (layout.size.width - layout.width) / 2,
        width: layout.width,
        child: Center(
          child: RepaintBoundary(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _SnowExposure(
                label: value,
                textKey: ValueKey(key),
                style: style,
                distance: y - h * .53,
                strength: blur ? (title ? .53 : .35) : 0,
              ),
            ),
          ),
        ),
      );
    }

    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          label(
            'snow-title',
            track.title,
            layout.titleY,
            layout.titleSize,
            true,
          ),
          label(
            'snow-artist',
            track.credit,
            layout.artistY,
            layout.artistSize,
            false,
          ),
        ],
      ),
    );
  }
}

/// Sample a short arc around the *stage* focus, not the centre of each
/// glyph. The title and bottom rows sweep in opposite directions. Keep a
/// sharp central exposure so the type remains legible even on small screens.
class _SnowExposure extends StatelessWidget {
  const _SnowExposure({
    required this.label,
    required this.style,
    required this.distance,
    required this.strength,
    this.textKey,
  });
  final String label;
  final TextStyle style;
  final double distance, strength;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    Widget copy(double weight, [Key? key]) => Text(
      label,
      key: key,
      textAlign: TextAlign.center,
      style: style.copyWith(
        color: style.color!.withValues(alpha: style.color!.a * weight),
      ),
    );
    if (strength < .03) return copy(1, textKey);
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        for (var sample = -3; sample <= 3; sample++)
          if (sample != 0)
            ExcludeSemantics(
              child: Transform.rotate(
                angle: sample * .0075 * strength,
                origin: Offset(0, -distance),
                child: copy(strength * const [0, .21, .15, .075][sample.abs()]),
              ),
            ),
        copy(1 - .51 * strength, textKey),
      ],
    );
  }
}

class _SnowRows extends StatefulWidget {
  const _SnowRows({
    required this.studio,
    required this.lines,
    required this.index,
    required this.showTranslation,
    required this.chromeVisible,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool showTranslation, chromeVisible;

  @override
  State<_SnowRows> createState() => _SnowRowsState();
}

class _SnowRowsState extends State<_SnowRows>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glide = AnimationController(
    vsync: this,
    value: 1,
  );
  late double _from = _target;
  double get _target => math.max(0, widget.index).toDouble();
  double _position(double target) => ui.lerpDouble(
    _from,
    target,
    Curves.easeOutCubic.transform(_glide.value),
  )!;

  @override
  void didUpdateWidget(_SnowRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index) return;
    final current = _position(math.max(0, oldWidget.index).toDouble());
    final duration = motionTime(context, 360);
    if (duration == Duration.zero ||
        !widget.studio.playing ||
        oldWidget.index < 0 ||
        widget.index != oldWidget.index + 1 ||
        (_target - current).abs() > 1.6) {
      _from = _target;
      _glide.value = 1;
      return;
    }
    _from = current;
    _glide
      ..duration = duration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final blur = _snowBlurEnabled(context);
    final calm = colors.high || quiet(context);
    final ink = colors.dark ? white : colors.ink;
    return LayoutBuilder(
      builder: (context, bounds) {
        final w = bounds.maxWidth, h = bounds.maxHeight;
        if (h <= 0 || w <= 0) return const SizedBox.shrink();
        final focus = h * .395;
        final step = (h * .10).clamp(40.0, 156.0);
        final base = math.min(step * .411, w * .063);
        final width = math.min(w * .80, h * 1.53);
        final lowerLimit = widget.chromeVisible
            ? h - (h < 360 ? 62 : math.max(94.0, h * .16))
            : h;
        final normal = type(
          base,
          color: ink,
          height: 1.16,
          weight: FontWeight.w400,
        );
        Widget row(int i, double d, double bottom) {
          final line = widget.lines[i];
          final y = focus + d * step;
          final distance = d.abs();
          final near = math.exp(-2.8 * d * d);
          final selected = i == widget.index;
          final fade = math.min(y, bottom - y) / step;
          final rim = ((fade - .32) / 1.33).clamp(0.0, 1.0);
          if (rim <= .001) return const SizedBox.shrink();
          final opacity =
              rim *
              (colors.high
                  ? 1.0
                  : (.87 - distance * .069 + near * .13).clamp(.3, 1.0));
          final emphasis = widget.index < 0 ? 0.0 : near;
          final style = normal.copyWith(
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            letterSpacing: base * .016,
          );
          final translation = selected && widget.showTranslation
              ? line.translation
              : null;
          final soft = blur ? ((distance - 3.45) * .55).clamp(0.0, .86) : 0.0;
          final words = selected && !calm
              ? _SnowLight(
                  line: line,
                  until: i + 1 < widget.lines.length
                      ? widget.lines[i + 1].time
                      : null,
                  clock: widget.studio.lyricTimeline,
                  style: style,
                  dark: colors.dark,
                )
              : _SnowExposure(
                  label: line.text,
                  style: style,
                  distance: d * step,
                  strength: soft,
                );
          return Positioned(
            key: ValueKey(('snow-row', i)),
            top: y - step * .46,
            height: step * .92,
            left: (w - width) / 2,
            width: width,
            child: IgnorePointer(
              ignoring: rim < .28,
              child: Opacity(
                opacity: opacity,
                child: Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.studio.seekLyric(line.time!),
                    child: Semantics(
                      button: true,
                      selected: selected,
                      child: Transform.scale(
                        scale: 1 + .215 * emphasis,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: step * .74),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: width / 1.22,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  words,
                                  if (translation != null &&
                                      translation.trim().isNotEmpty)
                                    Text(
                                      translation,
                                      key: const ValueKey('snow-translation'),
                                      textAlign: TextAlign.center,
                                      style: type(
                                        base * .59,
                                        height: 1.26,
                                        color: ink.withValues(alpha: .8),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return TweenAnimationBuilder<double>(
          tween: Tween(end: lowerLimit),
          duration: motionTime(context, 340),
          curve: Curves.easeInOutCubic,
          builder: (context, bottom, _) => AnimatedBuilder(
            animation: _glide,
            builder: (context, _) {
              final position = calm ? _target : _position(_target);
              final first = math.max(0, (position - focus / step).ceil());
              final last = math.min(
                widget.lines.length - 1,
                (position + (bottom - focus) / step).floor(),
              );
              return Stack(
                key: const ValueKey('snow-rows'),
                clipBehavior: Clip.none,
                children: [
                  for (var i = first; i <= last; i++)
                    row(i, i - position, bottom),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Tint only the glyph shadows. The mask has transparent padding for the
/// light to dissipate before it reaches the next line.
class _SnowLight extends StatelessWidget {
  const _SnowLight({
    required this.line,
    required this.until,
    required this.clock,
    required this.style,
    required this.dark,
  });
  final LyricLine line;
  final Duration? until;
  final ValueListenable<Timeline> clock;
  final TextStyle style;
  final bool dark;

  double _progress(int ms) {
    if (line.words.isEmpty) {
      final start = line.time!.inMilliseconds;
      final span = (until?.inMilliseconds ?? start + 3800) - start;
      return ((ms - start) / math.max(1, span)).clamp(0.0, 1.0);
    }
    final i = line.wordAt(ms);
    if (i < 0) return 0;
    final word = line.words[i];
    final t = ((ms - word.startMs) / math.max(1, word.durationMs)).clamp(
      0.0,
      1.0,
    );
    var count = 0;
    for (var j = 0; j < i; j++) {
      count += line.words[j].text.length;
    }
    return ((count + t * word.text.length) / math.max(1, line.text.length))
        .clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final padding = size * 1.6;
    final pink = dark ? const Color(0xffff48bc) : const Color(0xffb32685);
    return Stack(
      key: const ValueKey('snow-active'),
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: -padding,
          right: -padding,
          top: -padding,
          bottom: -padding,
          child: ExcludeSemantics(
            child: ValueListenableBuilder<Timeline>(
              valueListenable: clock,
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: Text(
                  line.text,
                  textAlign: TextAlign.center,
                  // A fractional line height can round up by one physical
                  // pixel. Never let RenderParagraph clip the shadow to it.
                  overflow: TextOverflow.visible,
                  style: style.copyWith(
                    color: clear,
                    shadows: [
                      Shadow(
                        color: pink.withValues(alpha: dark ? .80 : .32),
                        blurRadius: size * .32,
                      ),
                      Shadow(
                        color: pink.withValues(alpha: dark ? .86 : .20),
                        blurRadius: size * .77,
                      ),
                    ],
                  ),
                ),
              ),
              builder: (context, time, child) {
                final progress = _progress(time.position.inMilliseconds);
                return ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) {
                    final textWidth = rect.width - 2 * padding;
                    final x = padding + progress * textWidth;
                    final spread = math.max(size * 2.55, textWidth * .32);
                    return ui.Gradient.linear(
                      Offset(x - spread, 0),
                      Offset(x + spread, 0),
                      const [Color(0xbaffffff), white, Color(0x18ffffff)],
                      const [0, .48, 1],
                    );
                  },
                  child: child,
                );
              },
            ),
          ),
        ),
        Text(line.text, style: style, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Deterministic, bounded snowfall. The path and the population never grow
/// during playback. Each particle makes a whole number of trips per loop.
class _Snowfall extends CustomPainter {
  _Snowfall(this.phase, {required this.dark, required this.blur})
    : super(repaint: phase);
  final ValueListenable<double> phase;
  final bool dark, blur;

  static final _crystal = _makeCrystal();

  static Path _makeCrystal() {
    final path = Path();
    for (var arm = 0; arm < 6; arm++) {
      final angle = arm * math.pi / 3;
      final tip = Offset.fromDirection(angle);
      path.moveTo(0, 0);
      path.lineTo(tip.dx, tip.dy);
      for (final joint in [.44, .71]) {
        final base = tip * joint;
        for (final direction in [-1, 1]) {
          final end = base + Offset.fromDirection(angle + direction * .95, .27);
          path.moveTo(base.dx, base.dy);
          path.lineTo(end.dx, end.dy);
        }
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wave = phase.value * 2 * math.pi;
    final w = size.width, h = size.height;
    final unit = math.min(w / .75, h).clamp(380.0, 1420.0);
    final count = (47 * w / h).round().clamp(34, 96);
    final ink = dark ? white : const Color(0xff816781);
    final paint = Paint()..strokeCap = StrokeCap.round;
    final haze = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2);
    final pivot = Offset(w / 2, h * .53);
    for (var i = 0; i < count; i++) {
      final depth = (.29 + i * .618033989) % 1;
      final seed = i * 2.39996;
      final trips = 2 + (depth * 4).floor();
      final p = (phase.value * trips + i * .41421356 + .17) % 1;
      final y = (p * 1.1 - .05) * h;
      final x =
          w * ((i * .75487766 + .31) % 1) +
          unit *
              (.027 * math.sin(4 * wave + seed) +
                  .012 * math.sin(9 * wave - seed) +
                  .04 * math.sin(2 * math.pi * p + seed));
      final dx = x - pivot.dx, dy = y - pivot.dy;
      final edge = ((dy.abs() / h - .27) * 5.5).clamp(0.0, 1.0);
      // Let snow cross the column without washing out the sung words.
      final centre =
          (1 - dx.abs() / (unit * .32)).clamp(0.0, 1.0) *
          (1 - dy.abs() / (unit * .19)).clamp(0.0, 1.0);
      final alpha =
          (.42 + .47 * depth + .10 * math.sin(wave * 13 + seed)) *
          (1 - .84 * centre) *
          (dark ? 1.0 : .65);
      final radius = unit * (.00165 + .0108 * depth * depth);
      final spin = seed + wave * (i.isEven ? 3 : -4);
      final shimmer = i % 13 == 0;
      final color = shimmer && dark ? const Color(0xffd8dfff) : ink;
      final glow = shimmer ? const Color(0xff829bff) : const Color(0xffff89d5);
      if (dark && (depth > .75 || shimmer)) {
        canvas.drawCircle(
          Offset(x, y),
          radius * .88,
          haze..color = glow.withValues(alpha: alpha * (shimmer ? .55 : .25)),
        );
      }
      final samples = blur && edge > .12 ? 2 : 0;
      canvas.save();
      canvas.translate(pivot.dx, pivot.dy);
      for (var j = -samples; j <= samples; j++) {
        final weight = samples == 0
            ? 1.0
            : (j == 0
                  ? .45
                  : j.abs() == 1
                  ? .22
                  : .105);
        canvas.save();
        canvas.rotate(j * edge * .006);
        canvas.translate(dx, dy);
        paint.color = color.withValues(alpha: alpha * weight);
        if (shimmer) {
          paint.style = PaintingStyle.fill;
          canvas.drawOval(
            Rect.fromLTRB(
              -radius * 1.5,
              -radius * .22,
              radius * 1.5,
              radius * .22,
            ),
            paint,
          );
          canvas.drawOval(
            Rect.fromLTRB(-radius * .20, -radius, radius * .20, radius),
            paint,
          );
        } else if (radius < 2.85) {
          canvas.drawCircle(
            Offset.zero,
            radius * .86,
            paint..style = PaintingStyle.fill,
          );
        } else {
          canvas.rotate(spin);
          canvas.scale(radius, radius * (.86 + .14 * math.sin(spin)));
          canvas.drawPath(
            _crystal,
            paint
              ..style = PaintingStyle.stroke
              ..strokeWidth = .16,
          );
        }
        canvas.restore();
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Snowfall oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.dark != dark ||
      oldDelegate.blur != blur;
}
