part of 'lyric_view.dart';

class _KineticLyrics extends StatelessWidget {
  const _KineticLyrics({
    required this.studio,
    required this.lines,
    required this.index,
    required this.chat,
    required this.showTranslation,
    required this.intro,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool chat, showTranslation, intro;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final calm = colors.high || quiet(context);
    final line = lines[index];
    final translation = showTranslation && !intro ? line.translation : null;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final tiny = h < 460;
        final bottom = tiny ? 78.0 : math.max(114.0, h * .14);
        return Stack(
          key: ValueKey(chat ? 'chat-stage' : 'orbit-stage'),
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            if (chat)
              Positioned(
                left: w < 580 ? 14 : w * .125,
                right: w < 580 ? 14 : w * .125,
                top: tiny ? 50 : 60,
                bottom: bottom + (translation == null ? (tiny ? 4 : 20) : 44),
                child: AmbientMotion(
                  enabled: studio.playing && !calm,
                  period: const Duration(seconds: 10),
                  builder: (_, phase) => AnimatedBuilder(
                    animation: phase,
                    child: _Dialogue(
                      studio: studio,
                      lines: lines,
                      index: index,
                      calm: calm,
                      phase: phase,
                      intro: intro,
                    ),
                    builder: (_, child) {
                      final a = phase.value * math.pi * 2;
                      return Transform.translate(
                        offset: calm
                            ? Offset.zero
                            : Offset(
                                math.sin(a) * math.min(18.0, w * .019),
                                math.sin(2 * a + .42) *
                                    math.min(13.0, h * .017),
                              ),
                        child: Transform.rotate(
                          angle: calm
                              ? 0
                              : math.sin(a) * (w < 580 ? .014 : .021),
                          child: child,
                        ),
                      );
                    },
                  ),
                ),
              )
            else
              Positioned.fill(
                child: _FlyingLine(
                  studio: studio,
                  lines: lines,
                  index: index,
                  line: line,
                  calm: calm,
                  intro: intro,
                ),
              ),
            if (translation != null)
              Positioned(
                left: w * .09,
                right: w * .09,
                bottom: bottom,
                child: softSwap(
                  context,
                  millis: 220,
                  lift: !calm,
                  child: Text(
                    translation,
                    key: ValueKey((index, translation)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: type((w * .018).clamp(14, 23), color: colors.ink),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// Stable across rebuilds and seeks. Do not re-roll effects every clock tick.
int _phraseSeed(LyricLine line) =>
    (line.text.hashCode ^ (line.time?.inMilliseconds ?? 0)) & 0x7fffffff;

/// Camera travel is retargeted in world coordinates. A change of the current
/// lyric never resets the ambient motion or the positions of the other planes.
class _FlyingLine extends StatefulWidget {
  const _FlyingLine({
    required this.studio,
    required this.lines,
    required this.index,
    required this.line,
    required this.calm,
    required this.intro,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final LyricLine line;
  final bool calm, intro;

  @override
  State<_FlyingLine> createState() => _FlyingLineState();
}

class _FlyingLineState extends State<_FlyingLine>
    with TickerProviderStateMixin {
  late double start;
  late int goal;
  late bool playing;
  late final travel = AnimationController(vsync: this, value: 1);
  late final drift = ValueNotifier<double>(approach);
  late final Ticker follow = createTicker(_followClock);
  Duration lastFrame = Duration.zero;

  double get distance {
    // Analytic easing avoids solving a Bezier at each frame. The derivative
    // stays positive and flattens to zero as the sustained motion takes over.
    final t = travel.value;
    final u = 1 - t;
    final progress = 1 - u * u * u * (1 + 2.6 * t);
    return start + (goal + drift.value - start) * progress;
  }

  int get span {
    final next = widget.index + 1;
    return next == widget.lines.length
        ? 4200
        : math.max(
            1,
            (widget.lines[next].time! - widget.line.time!).inMilliseconds,
          );
  }

  double get approach {
    final elapsed =
        (widget.studio.lyricTimeline.value.position - widget.line.time!)
            .inMilliseconds;
    return -.09 + .14 * (elapsed / span).clamp(0.0, 1.0);
  }

  void syncDrift() {
    if (widget.calm ||
        !widget.studio.playing ||
        follow.isActive ||
        approach <= drift.value) {
      return;
    }
    lastFrame = Duration.zero;
    follow.start();
  }

  // Filter the lyric clock on vsync without restarting a tween for every
  // sample. Never pull an in-flight plane away from the viewer.
  void _followClock(Duration elapsed) {
    final dt = (elapsed - lastFrame).inMicroseconds;
    lastFrame = elapsed;
    final gap = approach - drift.value;
    if (gap < .00001 || !widget.studio.playing) {
      if (gap > 0 && widget.studio.playing) drift.value += gap;
      follow.stop();
      return;
    }
    drift.value += gap * (1 - math.exp(-dt / 85000));
  }

  @override
  void initState() {
    super.initState();
    playing = widget.studio.playing;
    goal = widget.index;
    start = goal + drift.value;
    widget.studio.lyricTimeline.addListener(syncDrift);
  }

  @override
  void didUpdateWidget(_FlyingLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedStudio = widget.studio != oldWidget.studio;
    if (changedStudio) {
      oldWidget.studio.lyricTimeline.removeListener(syncDrift);
      widget.studio.lyricTimeline.addListener(syncDrift);
    }
    final wasPlaying = playing;
    playing = widget.studio.playing;
    if (!changedStudio &&
        oldWidget.index == widget.index &&
        oldWidget.calm == widget.calm &&
        oldWidget.line.time == widget.line.time &&
        oldWidget.line.text == widget.line.text) {
      if (wasPlaying && !playing) {
        travel.stop();
        follow.stop();
      } else if (!wasPlaying && playing) {
        if (travel.value < 1) travel.forward();
        syncDrift();
      }
      return;
    }
    final here = distance;
    follow.stop();
    goal = widget.index;
    drift.value = approach;
    if (changedStudio ||
        widget.calm ||
        oldWidget.calm ||
        goal != oldWidget.index + 1 ||
        goal - here > 1.9) {
      // Re-anchor seeks, including a one-line rewind, without flying backwards.
      start = goal + drift.value;
      travel.value = 1;
      return;
    }
    start = here;
    travel.duration = Duration(
      milliseconds: (span * .47 / widget.studio.effectiveSpeed).round().clamp(
        175,
        860,
      ),
    );
    travel.forward(from: 0);
  }

  @override
  void dispose() {
    widget.studio.lyricTimeline.removeListener(syncDrift);
    follow.dispose();
    drift.dispose();
    travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final settings = AppearanceScope.of(context);
    final glow = !widget.calm && (settings?.orbitGlow ?? true);
    final blur = !widget.calm && (settings?.orbitBlur ?? true);
    final font = type(100, weight: FontWeight.w600, height: 1.29, color: c.ink)
        .copyWith(
          fontFamily: Appearance.activeFont ?? 'SimSun',
          fontFamilyFallback: [systemFace, ...systemFallback],
        );
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final w = size.width, h = size.height;
        final index = widget.index;
        Widget phrase(int i) {
          final current = i == index;
          final live = current && !widget.intro;
          final row = widget.lines[i];
          final base = font.copyWith(
            color: current && widget.intro
                ? c.ink.withValues(alpha: .62)
                : c.ink,
            shadows: !glow || !live
                ? null
                : [
                    Shadow(
                      color: c.accent.withValues(alpha: c.dark ? .44 : .23),
                      blurRadius: 19,
                    ),
                    Shadow(
                      color: c.paper.withValues(alpha: .72),
                      blurRadius: 7,
                    ),
                  ],
          );
          Widget text = live
              ? _TimedWords(
                  line: row,
                  studio: widget.studio,
                  align: TextAlign.center,
                  spotlight: true,
                  orbit: true,
                )
              : Text(row.text);
          if (live &&
              row.words.isEmpty &&
              !widget.calm &&
              (settings?.orbitSweep ?? true)) {
            // LRC only marks line starts. A soft band carries the accent across
            // the whole phrase without claiming to know individual onsets.
            final span = i + 1 < widget.lines.length
                ? (widget.lines[i + 1].time! - row.time!).inMilliseconds
                : 4200;
            text = _LineSheen(
              clock: widget.studio.lyricTimeline,
              start: row.time!.inMilliseconds,
              span: span.clamp(500, 7500),
              child: text,
            );
          }
          if (live &&
              row.words.isNotEmpty &&
              !widget.calm &&
              (settings?.orbitEcho ?? true) &&
              _phraseSeed(row) % 10 < 7) {
            text = _GlyphEcho(
              key: ValueKey(('orbit-echo', i)),
              studio: widget.studio,
              line: row,
              endMs: i + 1 < widget.lines.length
                  ? widget.lines[i + 1].time!.inMilliseconds
                  : null,
              style: font.copyWith(color: c.lyricInk),
              child: text,
            );
          }
          final plane = RepaintBoundary(
            child: SizedBox(
              width: w * .775,
              height: math.min(h * .225, w * .153),
              child: FittedBox(
                fit: BoxFit.contain,
                child: DefaultTextStyle(style: base, child: text),
              ),
            ),
          );
          return ExcludeSemantics(excluding: !current, child: plane);
        }

        if (widget.calm) return Center(child: phrase(index));
        final first = math.max(0, math.min(index, start.floor()) - 1);
        final last = math.min(
          widget.lines.length - 1,
          math.max(index, start.ceil()) + 3,
        );
        final captions = {for (int i = last; i >= first; i--) i: phrase(i)};
        return IgnorePointer(
          child: AmbientMotion(
            enabled: widget.studio.playing,
            period: const Duration(seconds: 26),
            builder: (_, phase) => AnimatedBuilder(
              animation: Listenable.merge([travel, drift, phase]),
              builder: (_, _) {
                final frame = _OrbitFrame(
                  size,
                  distance,
                  phase.value * math.pi * 2,
                );
                final planes = <Widget>[];
                for (final entry in captions.entries) {
                  final i = entry.key;
                  final (matrix, alpha) = frame.plane(i);
                  if (alpha < .005) continue;
                  final depth = (i - distance).abs();
                  final sigma =
                      ((depth - .11) * 1.14).clamp(0.0, 3.2) *
                      (w / 1240).clamp(.42, 1.6);
                  planes.add(
                    Transform(
                      key: ValueKey(('orbit-plane', i)),
                      alignment: Alignment.center,
                      transform: matrix,
                      child: Opacity(
                        opacity: alpha,
                        child: !blur
                            ? entry.value
                            : ImageFiltered(
                                key: ValueKey(('orbit-blur', i)),
                                enabled: sigma > .055,
                                imageFilter: ImageFilter.blur(
                                  sigmaX: sigma,
                                  sigmaY: sigma,
                                ),
                                child: entry.value,
                              ),
                      ),
                    ),
                  );
                }
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        key: const ValueKey('orbit-mesh'),
                        painter: _OrbitMesh(frame, c.dark, c.lyricInk),
                        willChange: true,
                      ),
                    ),
                    ...planes,
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Place the echoes in the same shaped run as the base lyrics. Only words
/// with source timing can launch a burst, never inferred LRC syllables.
class _GlyphEcho extends StatelessWidget {
  const _GlyphEcho({
    super.key,
    required this.studio,
    required this.line,
    required this.endMs,
    required this.style,
    required this.child,
  });
  final StudioController studio;
  final LyricLine line;
  final int? endMs;
  final TextStyle style;
  final Widget child;
  static final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  @override
  Widget build(BuildContext context) {
    final seed = _phraseSeed(line);
    final candidates = <({int offset, String glyph, int onset})>[];
    var offset = 0;
    for (final word in line.words) {
      if (!line.text.startsWith(word.text, offset)) return child;
      // Several code points (or even multiple words) can share one onset.
      // Keep a single complete grapheme at its original UTF-16 position.
      if ((candidates.isEmpty || candidates.last.onset != word.startMs) &&
          (endMs == null || endMs! - word.startMs >= 140)) {
        var at = offset;
        for (final glyph in word.text.characters) {
          if (_letter.hasMatch(glyph)) {
            candidates.add((offset: at, glyph: glyph, onset: word.startMs));
            break;
          }
          at += glyph.length;
        }
      }
      offset += word.text.length;
    }
    if (candidates.length < 2 || offset != line.text.length) return child;
    final length = math.min(candidates.length, 3 + (seed >> 4) % 3);
    final first = (seed >> 9) % (candidates.length - length + 1);
    final paragraph = TextPainter(
      text: TextSpan(text: line.text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = paragraph.height;
    final echoes = <Widget>[];
    for (var j = 0; j < length; j++) {
      final hit = candidates[first + j];
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: hit.offset,
          extentOffset: hit.offset + hit.glyph.length,
        ),
      );
      if (boxes.isEmpty) continue;
      final rect = boxes.first.toRect();
      final twist =
          ((seed + j).isOdd ? -1 : 1) *
          (.134 + ((seed >> 5) + 37 * j) % 91 * .0028);
      final lift = .49 + ((seed >> 2) + j * 11) % 14 / 100;
      final lifetime = 690 + (seed + 73 * j) % 170;
      echoes.add(
        Positioned(
          key: ValueKey((hit.offset, hit.onset)),
          left: rect.left,
          width: rect.width,
          top: 0,
          height: height,
          child: ExcludeSemantics(
            child: _EchoFlight(
              studio: studio,
              onset: hit.onset,
              lifetime: endMs == null
                  ? lifetime
                  : math.min(lifetime, endMs! - hit.onset),
              builder: (t, glyph) {
                final rise = 1 - math.pow(1 - t, 3).toDouble();
                final attack = Curves.easeOut.transform((t / .105).clamp(0, 1));
                final fade =
                    1 -
                    Curves.easeInOutSine.transform(
                      ((t - .21) / .79).clamp(0, 1),
                    );
                return Transform.translate(
                  offset: Offset(
                    rect.width * twist * rise * .53,
                    -height * lift * rise,
                  ),
                  child: Transform.rotate(
                    key: ValueKey(('echo-glyph', hit.offset)),
                    angle: twist * (rise + .18 * math.sin(math.pi * t)),
                    child: Transform.scale(
                      scale: 1 + .13 * math.sin(math.pi * rise) - .23 * rise,
                      child: Opacity(
                        opacity: .68 * attack * fade,
                        child: glyph,
                      ),
                    ),
                  ),
                );
              },
              child: OverflowBox(
                maxWidth: double.infinity,
                child: Text(hit.glyph, style: style, maxLines: 1),
              ),
            ),
          ),
        ),
      );
    }
    paragraph.dispose();
    return Stack(clipBehavior: Clip.none, children: [...echoes, child]);
  }
}

/// Start on the same source timestamp as the highlighted word. Between
/// clock samples, interpolate on vsync for at most a short lookahead.
class _EchoFlight extends StatefulWidget {
  const _EchoFlight({
    required this.studio,
    required this.onset,
    required this.lifetime,
    required this.builder,
    required this.child,
  });
  final StudioController studio;
  final int onset, lifetime;
  final Widget Function(double, Widget?) builder;
  final Widget child;

  @override
  State<_EchoFlight> createState() => _EchoFlightState();
}

class _EchoFlightState extends State<_EchoFlight>
    with SingleTickerProviderStateMixin {
  late final flight = AnimationController(vsync: this)..addListener(checkLead);
  int get age =>
      widget.studio.lyricTimeline.value.position.inMilliseconds - widget.onset;

  // Let the compositor run between samples without letting an echo finish
  // on its own if audio stalls. Resume from this frame on the next sample.
  void checkLead() {
    if (flight.isAnimating && flight.value * widget.lifetime - age >= 95) {
      flight.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.studio.lyricTimeline.addListener(sync);
    sync();
  }

  @override
  void didUpdateWidget(_EchoFlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.studio != oldWidget.studio) {
      oldWidget.studio.lyricTimeline.removeListener(sync);
      widget.studio.lyricTimeline.addListener(sync);
    }
    sync();
  }

  void sync() {
    final studio = widget.studio;
    final span = widget.lifetime;
    final elapsed = age;
    if (elapsed < 0 || elapsed >= span || !studio.playing) {
      final value = (elapsed / span).clamp(0.0, 1.0);
      if (flight.isAnimating || flight.value != value) flight.value = value;
      return;
    }
    final delta = elapsed - flight.value * span;
    final duration = Duration(
      microseconds: (span * 1000 / studio.effectiveSpeed).round(),
    );
    if (delta.abs() > 100 || (!flight.isAnimating && delta > 0)) {
      flight.value = elapsed / span;
    }
    if (delta >= -55 && (!flight.isAnimating || flight.duration != duration)) {
      flight.duration = duration;
      flight.forward();
    }
  }

  @override
  void dispose() {
    widget.studio.lyricTimeline.removeListener(sync);
    flight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: flight,
    child: widget.child,
    builder: (_, glyph) => flight.value <= 0 || flight.value >= 1
        ? const SizedBox.shrink()
        : widget.builder(flight.value, glyph),
  );
}

class _LineSheen extends StatelessWidget {
  const _LineSheen({
    required this.clock,
    required this.start,
    required this.span,
    required this.child,
  });
  final ValueListenable<Timeline> clock;
  final int start, span;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    return AnimatedBuilder(
      animation: clock,
      child: child,
      builder: (_, child) {
        final t = ((clock.value.position.inMilliseconds - start) / span).clamp(
          0.0,
          1.0,
        );
        final x = -1.16 + t * 2.32;
        return ShaderMask(
          key: const ValueKey('orbit-line-sheen'),
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(x - .68, 0),
            end: Alignment(x + .68, 0),
            colors: [c.ink, c.lyricInk, c.ink],
            stops: const [0, .5, 1],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

class _Dialogue extends StatefulWidget {
  const _Dialogue({
    required this.phase,
    required this.intro,
    required this.studio,
    required this.lines,
    required this.index,
    required this.calm,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool calm, intro;
  final ValueListenable<double> phase;
  @override
  State<_Dialogue> createState() => _DialogueState();
}

class _DialogueState extends State<_Dialogue> {
  bool get imminent {
    final i = widget.index;
    if (widget.intro || widget.calm || i + 1 >= widget.lines.length) {
      return false;
    }
    final next = widget.lines[i + 1].time!;
    final remaining =
        (next - widget.studio.lyricTimeline.value.position).inMilliseconds;
    final length = (next - widget.lines[i].time!).inMilliseconds;
    return length > 680 &&
        remaining > 0 &&
        remaining <= math.min(920, length * .37);
  }

  late bool typing = imminent;

  void update() {
    if (typing != imminent) setState(() => typing = imminent);
  }

  @override
  void initState() {
    super.initState();
    widget.studio.lyricTimeline.addListener(update);
  }

  @override
  void didUpdateWidget(_Dialogue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.studio != oldWidget.studio) {
      oldWidget.studio.lyricTimeline.removeListener(update);
      widget.studio.lyricTimeline.addListener(update);
    }
    typing = imminent;
  }

  @override
  void dispose() {
    widget.studio.lyricTimeline.removeListener(update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final studio = widget.studio, index = widget.index, lines = widget.lines;
    final calm = widget.calm, phase = widget.phase;
    final track = studio.current;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        if (h <= 0 || w <= 0) return const SizedBox.shrink();
        final count = (h / 91).floor().clamp(1, 7);
        final slot = h / (count + 1.05);
        final waiting = typing && h > 115;
        final reserve = waiting ? slot * 1.08 : 0.0;
        final avatar = math.min(w * .115, (slot * .53).clamp(19.0, 47.0));
        final mainSize = math.min(slot * .5, w * .065).clamp(14.0, 39.0);
        final stamp = w > 440;
        final maxBubble = math.max(
          1.0,
          math.min(w * .8, w - avatar - (stamp ? 73 : 14)),
        );
        final duration = calm
            ? Duration.zero
            : const Duration(milliseconds: 485);
        Widget message(int i) {
          final age = index - i;
          final right = i % 5 == 1 || i % 5 == 2 || i % 5 == 4;
          final active = age == 0;
          final row = lines[i];
          final ink = right ? const Color(0xff151821) : white;
          final edge = right ? Alignment.bottomRight : Alignment.bottomLeft;
          final style = type(mainSize, color: ink, weight: FontWeight.w500);
          final pending = (widget.intro && active) || age < 0;
          final bubble = _MessageGlass(
            phase: phase,
            right: right,
            radius: mainSize * .8,
            calm: calm,
            index: i,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: mainSize * .7,
                vertical: mainSize * .40,
              ),
              child: AnimatedSize(
                duration: calm
                    ? Duration.zero
                    : const Duration(milliseconds: 165),
                alignment: right ? Alignment.centerRight : Alignment.centerLeft,
                curve: Curves.easeOutCubic,
                child: AnimatedSwitcher(
                  duration: calm
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: right
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  child: pending
                      ? KeyedSubtree(
                          key: ValueKey(('chat-typing', i)),
                          child: _TypingDots(
                            phase: phase,
                            color: ink,
                            size: mainSize,
                          ),
                        )
                      : _BubbleText(
                          line: row,
                          studio: studio,
                          live: active && !calm,
                          style: style,
                          maxWidth: math.max(1.0, maxBubble - 1.4 * mainSize),
                        ),
                ),
              ),
            ),
          );
          final faded =
              age >= count || (waiting && age >= count - 1 && age > 0);
          return AnimatedPositioned(
            key: ValueKey(('bubble', i)),
            duration: duration,
            curve: const Cubic(.25, .69, .22, 1),
            left: right ? null : 0,
            right: right ? 0 : null,
            bottom: age < 0 ? 0 : reserve + (age == 0 ? 0 : slot * (age + .29)),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: calm || age > 0 ? 1 : 0, end: 1),
              duration: duration,
              builder: (_, value, child) {
                final t = const Interval(
                  .06,
                  1,
                  curve: Curves.easeOutCubic,
                ).transform(value);
                final lift = math.sin(math.pi * t);
                return Opacity(
                  opacity: const Interval(
                    .065,
                    .58,
                    curve: stateEase,
                  ).transform(value),
                  child: Transform.translate(
                    offset: Offset(
                      (right ? -1 : 1) * (1 - t) * 10,
                      (1 - t) * 10,
                    ),
                    child: Transform.scale(
                      alignment: edge,
                      scale: .82 + .18 * t + .053 * lift,
                      child: child,
                    ),
                  ),
                );
              },
              child: IgnorePointer(
                ignoring: faded || pending,
                child: AnimatedOpacity(
                  duration: duration,
                  curve: stateEase,
                  opacity: faded
                      ? 0
                      : active || pending || colors.high
                      ? 1
                      : (.99 - age * .053).clamp(.60, 1),
                  child: GestureDetector(
                    onTap: () => studio.seekLyric(row.time!),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      textDirection: right
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      children: [
                        if (track != null)
                          SizedBox.square(
                            dimension: avatar,
                            child: ClipOval(
                              child: LyricArtwork(
                                slot: right
                                    ? LyricArt.rightAvatar
                                    : LyricArt.leftAvatar,
                                fallback: right
                                    ? RecordArt(
                                        track,
                                        backend: studio.backend,
                                        online: true,
                                        size: avatar,
                                        radius: avatar / 2,
                                        placeholder: const ColoredBox(
                                          color: Color(0xff6954a7),
                                          child: Center(
                                            child: Icon(
                                              CupertinoIcons.waveform,
                                              color: white,
                                              size: 17,
                                            ),
                                          ),
                                        ),
                                      )
                                    : Image.asset(
                                        'assets/brand/aonia.png',
                                        fit: BoxFit.cover,
                                      ),
                              ),
                            ),
                          ),

                        const SizedBox(width: 8),
                        TweenAnimationBuilder<double>(
                          tween: Tween(
                            end: active || pending
                                ? 1
                                : math.max(.65, math.min(1.0, 15 / mainSize)),
                          ),
                          duration: duration,
                          curve: cleanEase,
                          child: bubble,
                          builder: (_, scale, child) => Align(
                            alignment: edge,
                            widthFactor: scale,
                            heightFactor: scale,
                            child: Transform.scale(
                              scale: scale,
                              alignment: edge,
                              child: child,
                            ),
                          ),
                        ),
                        if (stamp)
                          AnimatedOpacity(
                            duration: duration,
                            opacity: active || pending ? 0 : 1,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              child: SizedBox(
                                width: 38,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    clockText(row.time!),
                                    style: type(
                                      12,
                                      color: colors.ink.withValues(
                                        alpha: colors.high ? 1 : .68,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (var i = math.max(0, index - count); i <= index; i++)
              message(i),
            if (waiting) message(index + 1),
          ],
        );
      },
    );
  }
}

/// Shape a phrase once. Reveal the ink up to the current syllable using
/// the paragraph's actual caret positions. The bubble follows the same
/// continuous edge, so extending it doesn't reflow already visible words.
class _BubbleText extends StatefulWidget {
  const _BubbleText({
    required this.line,
    required this.studio,
    required this.live,
    required this.style,
    required this.maxWidth,
  });
  final LyricLine line;
  final StudioController studio;
  final bool live;
  final TextStyle style;
  final double maxWidth;
  @override
  State<_BubbleText> createState() => _BubbleTextState();
}

class _BubbleTextState extends State<_BubbleText>
    with SingleTickerProviderStateMixin {
  late final stroke = AnimationController(vsync: this, value: 1);
  double from = 1, target = 1;
  List<double> edges = const [];
  int visible = -1;
  double width = 0, height = 0;
  TextDirection direction = TextDirection.ltr;
  double get progress =>
      from + (target - from) * Curves.easeInOutSine.transform(stroke.value);
  @override
  void initState() {
    super.initState();
    if (widget.live) widget.studio.lyricTimeline.addListener(sync);
  }

  @override
  void didUpdateWidget(_BubbleText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.live != widget.live || oldWidget.studio != widget.studio) {
      if (oldWidget.live) oldWidget.studio.lyricTimeline.removeListener(sync);
      if (widget.live) widget.studio.lyricTimeline.addListener(sync);
    }
    if (widget.line.text != oldWidget.line.text ||
        widget.line.time != oldWidget.line.time ||
        widget.style != oldWidget.style ||
        widget.maxWidth != oldWidget.maxWidth ||
        widget.line.words.length != oldWidget.line.words.length ||
        widget.live != oldWidget.live) {
      measure();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    measure();
  }

  void measure() {
    final line = widget.line;
    direction = Directionality.of(context);
    final probe = TextPainter(
      text: TextSpan(text: line.text, style: widget.style),
      maxLines: 1,
      textDirection: direction,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final full = math.max(1.0, probe.width);
    width = math.min(full, widget.maxWidth);
    height = math.min(
      widget.style.fontSize! * 1.45,
      probe.height * width / full,
    );
    edges = [];
    if (widget.live) {
      var cursor = 0;
      for (final word in line.words) {
        cursor = (cursor + word.text.length).clamp(0, line.text.length);
        final x = probe
            .getOffsetForCaret(TextPosition(offset: cursor), Rect.zero)
            .dx;
        final extent = direction == TextDirection.rtl ? full - x : x;
        edges.add(
          math.max(
            edges.isEmpty ? 0.0 : edges.last,
            (extent / full).clamp(0.0, 1.0),
          ),
        );
      }
      if (edges.isNotEmpty) edges.last = 1;
    }
    probe.dispose();
    visible = -1;
    if (widget.live && edges.isEmpty) {
      // One continuous entrance for line-only lyrics. Do not invent
      // syllable timestamps for spaces, credits or instrumental breaks.
      final delta =
          widget.studio.lyricTimeline.value.position.inMilliseconds -
          (line.time?.inMilliseconds ?? 0);
      from = 0;
      target = 1;
      if (delta >= 0 && delta < 280) {
        stroke.duration = const Duration(milliseconds: 385);
        stroke.forward(from: delta / 385);
      } else {
        stroke.value = 1;
      }
    } else {
      sync(initial: true);
    }
  }

  void sync({bool initial = false}) {
    final line = widget.line;
    final now = widget.studio.lyricTimeline.value.position.inMilliseconds;
    final index = edges.isEmpty ? -1 : line.wordAt(now);
    if (!initial && visible == index) return;
    final next = index < 0 ? (edges.isEmpty ? 1.0 : 0.0) : edges[index];
    final entering =
        initial && index == 0 && now <= line.words.first.startMs + 240;
    if (entering ||
        (!initial &&
            index == visible + 1 &&
            now - line.words[index].startMs <= 160)) {
      from = entering ? 0 : progress;
      target = next;
      stroke.duration = Duration(
        milliseconds:
            (line.words[index].durationMs * .7 / widget.studio.effectiveSpeed)
                .round()
                .clamp(42, 255),
      );
      stroke.forward(from: 0);
    } else {
      from = target = next;
      stroke.value = 1;
    }
    visible = index;
  }

  @override
  void dispose() {
    if (widget.live) widget.studio.lyricTimeline.removeListener(sync);
    stroke.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = direction == TextDirection.rtl;
    final edge = rtl ? Alignment.centerRight : Alignment.centerLeft;
    final text = SizedBox(
      width: width,
      height: height,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: edge,
        child: Text(
          widget.line.text,
          style: widget.style,
          maxLines: 1,
          softWrap: false,
        ),
      ),
    );
    if (!widget.live) return text;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: stroke,
        child: text,
        builder: (_, child) {
          final amount = progress;
          final softness = math.min(
            .24,
            widget.style.fontSize! * .66 / math.max(1.0, width),
          );
          // Never fade a completed syllable when the next one starts.
          final start = math.max(from, amount - softness * (1 - stroke.value));
          final end = math.max(start, amount);
          return ClipRect(
            child: Align(
              key: const ValueKey('chat-ink'),
              alignment: edge,
              heightFactor: 1,
              widthFactor: amount,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => LinearGradient(
                  begin: edge,
                  end: -edge,
                  colors: const [white, clear],
                  stops: [start, end],
                ).createShader(rect),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MessageGlass extends StatelessWidget {
  const _MessageGlass({
    required this.phase,
    required this.index,
    required this.right,
    required this.calm,
    required this.radius,
    required this.child,
  });
  final ValueListenable<double> phase;
  final int index;
  final bool right, calm;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final paletteData = palette(context);
    final base = HSLColor.fromColor(paletteData.accent);
    final shape = BorderRadius.only(
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
      bottomLeft: Radius.circular(right ? radius : 5),
      bottomRight: Radius.circular(right ? 5 : radius),
    );
    final shadow = calm
        ? null
        : [
            BoxShadow(
              color: paletteData.accent.withValues(alpha: .17),
              offset: const Offset(0, 5),
              blurRadius: 18,
            ),
          ];
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: phase,
        child: child,
        builder: (_, content) {
          final a = phase.value * math.pi * 2 + index * .76;
          Color hue(double shift, double luminance) {
            final tone = base
                .withHue((base.hue + shift) % 360)
                .withSaturation(base.saturation.clamp(0.0, .76))
                .withLightness(luminance)
                .toColor();
            if (right) return tone;
            // Warm yellows and greens can otherwise wash out white text.
            final intensity = tone.computeLuminance();
            return intensity <= .18
                ? tone
                : Color.lerp(
                    const Color(0xff000000),
                    tone,
                    math.sqrt(.18 / intensity),
                  )!;
          }

          final swing = 24 * math.sin(a);
          final light = hue(swing + 20, right ? .86 : .33);
          final mid = hue(swing * .44, right ? .80 : .36);
          final end = hue(swing - 19, right ? .74 : .29);
          return DecoratedBox(
            key: ValueKey(('chat-gradient', index)),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1, math.cos(a)),
                end: Alignment(1, -math.cos(a)),
                colors: [light, mid, end],
                stops: [0, .5 + .25 * math.sin(a * 2), 1],
              ),
              borderRadius: shape,
              boxShadow: shadow,
            ),
            child: content,
          );
        },
      ),
    );
  }
}

class _TypingDots extends StatelessWidget {
  const _TypingDots({
    required this.phase,
    required this.color,
    required this.size,
  });
  final ValueListenable<double> phase;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '正在输入',
    child: SizedBox(
      width: size * 1.55,
      height: size * 1.24,
      child: AnimatedBuilder(
        animation: phase,
        builder: (_, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var j = 0; j < 3; j++)
              Builder(
                builder: (_) {
                  final t =
                      .5 + .5 * math.sin(phase.value * math.pi * 20 - j * 1.08);
                  return Transform.translate(
                    offset: Offset(0, (.5 - t) * size * .23),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .36 + t * .64),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(dimension: size * .245),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    ),
  );
}
