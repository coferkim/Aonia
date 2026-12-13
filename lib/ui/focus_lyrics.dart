part of 'lyric_view.dart';

/// Only source-timed words are eligible for individual emphasis.
class _TimedWords extends StatelessWidget {
  const _TimedWords({
    required this.line,
    required this.studio,
    required this.align,
    this.spotlight = false,
    this.orbit = false,
  });
  final LyricLine line;
  final StudioController studio;
  final TextAlign align;
  final bool spotlight, orbit;

  @override
  Widget build(BuildContext context) {
    if (line.words.isEmpty ||
        (!orbit && (palette(context).high || quiet(context)))) {
      return Text(line.text, textAlign: align);
    }
    return RepaintBoundary(
      child: _WordLight(
        key: ValueKey((line.time, line.text, line.words.length)),
        line: line,
        clock: studio.lyricTimeline,
        align: align,
        spotlight: spotlight,
        orbit: orbit,
      ),
    );
  }
}

class _WordLight extends StatefulWidget {
  const _WordLight({
    super.key,
    required this.line,
    required this.clock,
    required this.align,
    required this.spotlight,
    required this.orbit,
  });
  final LyricLine line;
  final ValueNotifier<Timeline> clock;
  final TextAlign align;
  final bool spotlight, orbit;

  @override
  State<_WordLight> createState() => _WordLightState();
}

class _WordLightState extends State<_WordLight>
    with SingleTickerProviderStateMixin {
  late final light = AnimationController(vsync: this, value: 1);
  int active = -1, done = 0;

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(sync);
    sync(initial: true);
  }

  @override
  void didUpdateWidget(_WordLight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clock != widget.clock) {
      oldWidget.clock.removeListener(sync);
      widget.clock.addListener(sync);
    }
    sync(initial: true);
  }

  // The clock may tick much faster than the words. Rebuild only on a word
  // boundary and let the small local controller interpolate between ticks.
  void sync({bool initial = false}) {
    final now = widget.clock.value.position.inMilliseconds;
    final i = widget.line.wordAt(now);
    final word = i < 0 ? null : widget.line.words[i];
    // A missing duration must not suppress a valid onset. Respect all real rests.
    final finished =
        word != null &&
        now >= word.startMs + (word.durationMs > 0 ? word.durationMs : 120);
    final next = finished ? -1 : i;
    final count = finished ? i + 1 : math.max(i, 0);
    if (active == next && done == count) return;

    // The new syllable owns the accent from its first frame. A short
    // brightness ramp softens the handoff without relighting its neighbor.
    if (initial ||
        next < 0 ||
        count < done ||
        count > done + 1 ||
        now - word!.startMs > 80) {
      light.value = 1;
    } else {
      light.duration = Duration(
        milliseconds: (word.durationMs * .3).round().clamp(24, 86),
      );
      light.forward(from: 0);
    }
    active = next;
    done = count;
    if (!initial) setState(() {});
  }

  double get attack => .75 + .25 * Curves.easeOutCubic.transform(light.value);

  @override
  void dispose() {
    widget.clock.removeListener(sync);
    light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final sung = colors.ink;
    final upcoming = sung.withValues(alpha: widget.spotlight ? .62 : .72);
    final highlight = colors.lyricInk;
    final glow =
        !colors.high &&
        (!widget.orbit || (AppearanceScope.of(context)?.orbitGlow ?? true));
    final parts = widget.line.words;
    final lead = parts.take(done).map((w) => w.text).join();
    final rest = parts
        .skip(active >= 0 ? active + 1 : done)
        .map((w) => w.text)
        .join();
    TextSpan lit(int index, double level, Color base) => TextSpan(
      text: parts[index].text,
      style: TextStyle(
        color: Color.lerp(base, highlight, quiet(context) ? 1 : level),
        decoration:
            (colors.high ||
                (highlight.computeLuminance() - sung.computeLuminance()).abs() <
                    .035)
            ? TextDecoration.underline
            : null,
        shadows: !glow || level <= .001
            ? null
            : [
                Shadow(
                  color: highlight.withValues(
                    alpha: (colors.dark ? .57 : .30) * level,
                  ),
                  blurRadius: widget.spotlight ? 10 : 6,
                ),
                Shadow(
                  color: highlight.withValues(
                    alpha: (colors.dark ? .29 : .12) * level,
                  ),
                  blurRadius: widget.spotlight ? 23 : 13,
                ),
              ],
      ),
    );
    return AnimatedBuilder(
      animation: light,
      builder: (_, _) => Text.rich(
        key: const ValueKey('word-timed-lyric'),
        TextSpan(
          style: TextStyle(
            shadows: widget.orbit && glow
                ? DefaultTextStyle.of(context).style.shadows
                : const [],
          ),
          children: [
            if (lead.isNotEmpty)
              TextSpan(
                text: lead,
                style: TextStyle(color: sung),
              ),
            if (active >= 0) lit(active, attack, sung),
            if (rest.isNotEmpty)
              TextSpan(
                text: rest,
                style: TextStyle(color: upcoming),
              ),
          ],
        ),
        semanticsLabel: widget.line.text,
        textAlign: widget.align,
      ),
    );
  }
}

class _FocusLyrics extends StatelessWidget {
  const _FocusLyrics({
    required this.line,
    required this.index,
    required this.studio,
    required this.showTranslation,
  });

  final LyricLine line;
  final int index;
  final StudioController studio;
  final bool showTranslation;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final translation = showTranslation ? line.translation : null;
    final reduced = colors.high || quiet(context);
    return LayoutBuilder(
      builder: (context, box) {
        final ideal = math
            .min(box.maxWidth / 15, box.maxHeight / 4.4)
            .clamp(27.0, 74.0);
        // Give medium-length lines a little room before falling back to
        // wrapping. Keep enlarged accessibility text at its requested scale.
        final scaler = MediaQuery.textScalerOf(context);
        var size = ideal;
        if (ideal >= 34 && scaler.scale(ideal) <= ideal) {
          final probe = TextPainter(
            text: TextSpan(
              text: line.text,
              style: type(
                ideal,
                weight: FontWeight.w600,
              ).copyWith(letterSpacing: ideal * .022),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          final fit = box.maxWidth / math.max(1, probe.width);
          if (fit < 1 && fit > .75) size = ideal * fit * .986;
          probe.dispose();
        }
        final style =
            type(
              size,
              weight: FontWeight.w600,
              color: colors.ink,
              height: 1.34,
            ).copyWith(
              letterSpacing: size * .022,
              shadows: colors.high
                  ? null
                  : [
                      Shadow(
                        color: colors.paper.withValues(alpha: .30),
                        blurRadius: 17,
                      ),
                      if (line.words.isEmpty)
                        const Shadow(color: Color(0x42ffda8d), blurRadius: 27),
                    ],
            );
        final span = line.words.isEmpty
            ? 3600
            : line.words.last.startMs +
                  line.words.last.durationMs -
                  line.words.first.startMs;
        final duration = motionTime(
          context,
          (span * .42).round().clamp(180, 560),
        );
        final caption = translation != null && translation.isNotEmpty
            ? Padding(
                padding: EdgeInsets.only(top: size * .45),
                child: Text(
                  translation,
                  textAlign: TextAlign.center,
                  style: type(
                    (size * .39).clamp(15, 28),
                    height: 1.5,
                    color: colors.high
                        ? colors.ink
                        : colors.ink.withValues(alpha: .80),
                  ),
                ),
              )
            : null;
        final phrase = SingleChildScrollView(
          key: ValueKey(('focus-line', index)),
          primary: false,
          physics: const ClampingScrollPhysics(),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DefaultTextStyle(
                  style: style,
                  textAlign: TextAlign.center,
                  child: _TimedWords(
                    line: line,
                    studio: studio,
                    align: TextAlign.center,
                    spotlight: true,
                  ),
                ),
                AnimatedSize(
                  duration: motionTime(context, 235),
                  curve: cleanEase,
                  child: caption == null || reduced
                      ? caption ?? const SizedBox.shrink()
                      : TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: duration,
                          curve: const Interval(
                            .28,
                            1,
                            curve: Curves.easeOutCubic,
                          ),
                          child: caption,
                          builder: (_, t, child) => Opacity(
                            opacity: t,
                            child: Transform.translate(
                              offset: Offset(0, (1 - t) * size * .28),
                              child: child,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
        if (reduced) return Center(child: phrase);
        return Center(
          child: AnimatedSwitcher(
            duration: duration,
            reverseDuration: Duration(
              milliseconds: math.min(230, duration.inMilliseconds ~/ 2),
            ),
            transitionBuilder: (entry, animation) =>
                _turnPhrase(entry, animation, ideal),
            layoutBuilder: (current, previous) {
              // Preserve element identity as the line moves into the outgoing
              // slot. Rapid seeks should never stack up a pile of past lines.
              Widget slot(Widget item, bool old) => ExcludeSemantics(
                key: item.key,
                excluding: old,
                child: IgnorePointer(ignoring: old, child: item),
              );
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (previous.isNotEmpty) slot(previous.last, true),
                  if (current != null) slot(current, false),
                ],
              );
            },
            child: phrase,
          ),
        );
      },
    );
  }
}

/// A short upward exit clears the baseline before the incoming words settle
/// into focus. On interruption DualTransitionBuilder retraces the active arc.
Widget _turnPhrase(Widget phrase, Animation<double> animation, double size) {
  Widget turn(Animation<double> clock, Widget? child, bool entering) =>
      AnimatedBuilder(
        animation: clock,
        child: child,
        builder: (context, child) {
          final t = clock.value;
          final distance = entering
              ? 1 -
                    const Interval(
                      .12,
                      1,
                      curve: Cubic(.22, .58, .22, 1),
                    ).transform(t)
              : Curves.easeOutSine.transform(t);
          final opacity = entering
              ? const Interval(0, .48, curve: Curves.easeOutCubic).transform(t)
              : 1 - const Interval(0, .94, curve: stateEase).transform(t);
          final amount = entering ? distance : -distance;
          final zoom = 1 - distance * (entering ? .062 : .044);
          final sigma = distance * (entering ? 4.2 : 5.0);
          return Opacity(
            opacity: opacity,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .001)
                ..translateByDouble(
                  0,
                  amount * size * (entering ? .86 : 1.07),
                  0,
                  1,
                )
                ..rotateX(-.21 * amount)
                ..scaleByDouble(zoom, zoom, 1, 1),
              child: ImageFiltered(
                enabled: sigma > .1,
                imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: child,
              ),
            ),
          );
        },
      );
  return DualTransitionBuilder(
    animation: animation,
    forwardBuilder: (_, clock, child) => turn(clock, child, true),
    reverseBuilder: (_, clock, child) => turn(clock, child, false),
    child: phrase,
  );
}
