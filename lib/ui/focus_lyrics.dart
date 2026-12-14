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
        studio: studio,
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
    required this.studio,
    required this.align,
    required this.spotlight,
    required this.orbit,
  });
  final LyricLine line;
  final StudioController studio;
  final TextAlign align;
  final bool spotlight, orbit;

  @override
  State<_WordLight> createState() => _WordLightState();
}

class _WordLightState extends State<_WordLight>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _repaint = ValueNotifier<int>(0);
  Duration _lastTick = Duration.zero;
  late Float64List _glow;
  late Float64List _sung;
  int active = -1, done = 0;
  int? _lastNowMs;
  bool _playing = false;

  ValueNotifier<Timeline> get _clock => widget.studio.lyricTimeline;

  void _initBuffers() {
    final count = widget.line.words.length;
    _glow = Float64List(count);
    _sung = Float64List(count);
  }

  void _snapState() {
    _ticker.stop();
    _lastTick = Duration.zero;
    for (var i = 0; i < _glow.length; i++) {
      _sung[i] = (i < done || i == active) ? 1.0 : 0.0;
      _glow[i] = i == active ? 1.0 : 0.0;
    }
  }

  void _ensureTicking() {
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  @override
  void initState() {
    super.initState();
    _initBuffers();
    _playing = widget.studio.playing;
    _clock.addListener(_onClock);
    widget.studio.addListener(_onStudio);
    sync(initial: true);
  }

  @override
  void didUpdateWidget(_WordLight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio != widget.studio) {
      oldWidget.studio.lyricTimeline.removeListener(_onClock);
      oldWidget.studio.removeListener(_onStudio);
      _clock.addListener(_onClock);
      widget.studio.addListener(_onStudio);
    }
    if (oldWidget.line.words.length != widget.line.words.length ||
        oldWidget.line.text != widget.line.text ||
        oldWidget.line.time != widget.line.time) {
      _initBuffers();
      _lastNowMs = null;
      sync(initial: true);
    } else {
      sync();
    }
  }

  void _onClock() => sync();

  void _onStudio() {
    final nowPlaying = widget.studio.playing;
    if (nowPlaying == _playing) return;
    _playing = nowPlaying;
    if (!nowPlaying) {
      _ticker.stop();
    } else if (_needsMoreFrames()) {
      _ensureTicking();
    }
  }

  // Smoothly blend word illumination across syllables: incoming words ease from
  // upcoming -> highlight instead of snapping to 75%, while outgoing words
  // release with a soft afterglow so rapid English or Chinese phrases glide
  // continuously instead of strobing word-by-word.
  void sync({bool initial = false}) {
    final now = _clock.value.position.inMilliseconds;
    final playing = widget.studio.playing;
    _playing = playing;
    final words = widget.line.words;
    final i = widget.line.wordAt(now);
    final word = i < 0 ? null : words[i];
    // A missing duration must not suppress a valid onset. Respect all real rests.
    final finished =
        word != null &&
        now >= word.startMs + (word.durationMs > 0 ? word.durationMs : 120);
    final next = finished ? -1 : i;
    final count = finished ? i + 1 : math.max(i, 0);
    final prevNow = _lastNowMs;
    _lastNowMs = now;

    final continuous =
        !initial &&
        playing &&
        prevNow != null &&
        now >= prevNow &&
        now - prevNow <= 480 &&
        count >= done;

    if (!initial && active == next && done == count) {
      if (playing && !_ticker.isActive && _needsMoreFrames()) {
        _ensureTicking();
      }
      return;
    }

    active = next;
    done = count;

    final enteringFirst =
        initial &&
        playing &&
        next == 0 &&
        word != null &&
        now - word.startMs >= 0 &&
        now - word.startMs <= 140;

    if (!continuous && !enteringFirst) {
      _snapState();
      if (!initial) _repaint.value++;
      return;
    }

    // Give the newly entered word an immediate subtle spark on beat so fast
    // syllables feel responsive while still gliding smoothly to peak glow.
    if (active >= 0 && active < _glow.length) {
      if (_glow[active] < .16) _glow[active] = .16;
      if (_sung[active] < .24) _sung[active] = .24;
    }
    // Zero-duration punctuation skipped between two real words should join the
    // sung state cleanly without breaking the previous word's release tail.
    for (var k = 0; k < done && k < _sung.length; k++) {
      if (words[k].durationMs == 0 && _sung[k] < 1.0) {
        _sung[k] = 1.0;
      }
    }
    _ensureTicking();
    if (!initial) _repaint.value++;
  }

  bool _needsMoreFrames() {
    for (var i = 0; i < _glow.length; i++) {
      final targetGlow = i == active ? 1.0 : 0.0;
      final targetSung = (i < done || i == active) ? 1.0 : 0.0;
      if ((_glow[i] - targetGlow).abs() > .012 ||
          (_sung[i] - targetSung).abs() > .012) {
        return true;
      }
    }
    return false;
  }

  void _onTick(Duration elapsed) {
    if (!_playing) {
      _ticker.stop();
      return;
    }
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, .25);
    _lastTick = elapsed;
    if (dt <= 0) return;

    final speed = widget.studio.effectiveSpeed;
    final words = widget.line.words;
    var anyPending = false;
    var changed = false;

    for (var i = 0; i < _glow.length; i++) {
      final isActive = i == active;
      final targetGlow = isActive ? 1.0 : 0.0;
      final targetSung = (i < done || isActive) ? 1.0 : 0.0;

      final double tauGlow;
      if (isActive) {
        final dur = (words[i].durationMs > 0 ? words[i].durationMs : 120) / speed;
        tauGlow = (dur * .22).clamp(42.0, 118.0) / 1000.0;
      } else {
        tauGlow = .092 / math.max(.75, math.min(1.6, speed));
      }
      final tauSung = isActive ? tauGlow * .72 : .065;

      final gGap = targetGlow - _glow[i];
      if (gGap.abs() > .012) {
        _glow[i] += gGap * (1 - math.exp(-dt / tauGlow));
        if ((targetGlow - _glow[i]).abs() <= .012) {
          _glow[i] = targetGlow;
        } else {
          anyPending = true;
        }
        changed = true;
      } else if (_glow[i] != targetGlow) {
        _glow[i] = targetGlow;
        changed = true;
      }

      final sGap = targetSung - _sung[i];
      if (sGap.abs() > .012) {
        _sung[i] += sGap * (1 - math.exp(-dt / tauSung));
        if ((targetSung - _sung[i]).abs() <= .012) {
          _sung[i] = targetSung;
        } else {
          anyPending = true;
        }
        changed = true;
      } else if (_sung[i] != targetSung) {
        _sung[i] = targetSung;
        changed = true;
      }
    }

    if (changed) _repaint.value++;
    if (!anyPending) _ticker.stop();
  }

  @override
  void dispose() {
    _clock.removeListener(_onClock);
    widget.studio.removeListener(_onStudio);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final reduced = quiet(context);
    final sung = colors.ink;
    final upcoming = sung.withValues(alpha: widget.spotlight ? .62 : .72);
    final highlight = colors.lyricInk;
    final glow =
        !colors.high &&
        (!widget.orbit || (AppearanceScope.of(context)?.orbitGlow ?? true));
    final parts = widget.line.words;
    final underline =
        colors.high ||
        (highlight.computeLuminance() - sung.computeLuminance()).abs() < .035;

    TextSpan lit(int index, double level, double sungAmount) {
      final base = Color.lerp(upcoming, sung, sungAmount)!;
      final t = reduced ? (index == active ? 1.0 : 0.0) : level;
      final effective = t.clamp(0.0, 1.0);
      return TextSpan(
        text: parts[index].text,
        style: TextStyle(
          color: Color.lerp(base, highlight, effective),
          decoration: underline && effective > .15
              ? TextDecoration.underline
              : null,
          shadows: !glow || effective <= .01
              ? null
              : widget.orbit
              ? [
                  Shadow(
                    color: Color.lerp(
                      highlight,
                      white,
                      colors.dark ? .28 : .72,
                    )!.withValues(
                      alpha: (colors.dark ? .41 : .34) * effective,
                    ),
                    blurRadius: 13,
                  ),
                ]
              : [
                  Shadow(
                    color: highlight.withValues(
                      alpha: (colors.dark ? .57 : .30) * effective,
                    ),
                    blurRadius: widget.spotlight ? 10 : 6,
                  ),
                  Shadow(
                    color: highlight.withValues(
                      alpha: (colors.dark ? .29 : .12) * effective,
                    ),
                    blurRadius: widget.spotlight ? 23 : 13,
                  ),
                ],
        ),
      );
    }

    return AnimatedBuilder(
      animation: _repaint,
      builder: (_, _) {
        final children = <InlineSpan>[];
        var leadEnd = 0;
        while (leadEnd < parts.length &&
            _sung[leadEnd] >= .995 &&
            _glow[leadEnd] <= .01) {
          leadEnd++;
        }
        var restStart = parts.length;
        while (restStart > leadEnd &&
            _sung[restStart - 1] <= .005 &&
            _glow[restStart - 1] <= .01) {
          restStart--;
        }
        if (leadEnd > 0) {
          children.add(
            TextSpan(
              text: parts.take(leadEnd).map((w) => w.text).join(),
              style: TextStyle(color: sung),
            ),
          );
        }
        for (var i = leadEnd; i < restStart; i++) {
          final g = reduced ? (i == active ? 1.0 : 0.0) : _glow[i];
          final s = reduced ? ((i < done || i == active) ? 1.0 : 0.0) : _sung[i];
          if (g <= .01 && s >= .995) {
            children.add(
              TextSpan(text: parts[i].text, style: TextStyle(color: sung)),
            );
          } else if (g <= .01 && s <= .005) {
            children.add(
              TextSpan(text: parts[i].text, style: TextStyle(color: upcoming)),
            );
          } else {
            children.add(lit(i, g, s));
          }
        }
        if (restStart < parts.length) {
          children.add(
            TextSpan(
              text: parts.skip(restStart).map((w) => w.text).join(),
              style: TextStyle(color: upcoming),
            ),
          );
        }
        return Text.rich(
          key: const ValueKey('word-timed-lyric'),
          TextSpan(
            style: TextStyle(
              shadows: widget.orbit && glow
                  ? DefaultTextStyle.of(context).style.shadows
                  : const [],
            ),
            children: children,
          ),
          semanticsLabel: widget.line.text,
          textAlign: widget.align,
        );
      },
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
