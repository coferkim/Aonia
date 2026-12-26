part of 'lyric_view.dart';

/// Only source-timed words are eligible for individual emphasis.
class _TimedWords extends StatelessWidget {
  const _TimedWords({
    required this.line,
    required this.studio,
    required this.align,
    this.spotlight = false,
    this.orbit = false,
    this.glowEnabled = true,
  });
  final LyricLine line;
  final StudioController studio;
  final TextAlign align;
  final bool spotlight, orbit, glowEnabled;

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
        glowEnabled: glowEnabled,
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
    required this.glowEnabled,
  });
  final LyricLine line;
  final StudioController studio;
  final TextAlign align;
  final bool spotlight, orbit, glowEnabled;

  @override
  State<_WordLight> createState() => _WordLightState();
}

class _WordLightState extends State<_WordLight>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _repaint = ValueNotifier<int>(0);
  final _sweepTick = ValueNotifier<int>(0);
  final _cache = _KaraokeLayoutCache();
  Duration _lastTick = Duration.zero;
  late Float64List _glow;
  late Float64List _sung;
  late Float64List _paintedGlow;
  late Float64List _paintedSung;
  int active = -1, done = 0;
  int? _lastNowMs;
  double _sampleMs = 0;
  double _playMs = 0;
  bool _playing = false;
  bool _useSweep = true;
  bool _foreground = true;
  late final AppLifecycleListener lifecycle;

  ValueNotifier<Timeline> get _clock => widget.studio.lyricTimeline;

  double get _lineEndMs {
    final words = widget.line.words;
    if (words.isEmpty) return 0;
    final last = words.last;
    return (last.startMs + (last.durationMs > 0 ? last.durationMs : 120))
        .toDouble();
  }

  void _initBuffers() {
    final count = widget.line.words.length;
    _glow = Float64List(count);
    _sung = Float64List(count);
    _paintedGlow = Float64List(count);
    _paintedSung = Float64List(count);
  }

  void _syncPaintedBuffers() {
    for (var i = 0; i < _glow.length; i++) {
      _paintedGlow[i] = _glow[i];
      _paintedSung[i] = _sung[i];
    }
  }

  void _snapState() {
    _ticker.stop();
    _lastTick = Duration.zero;
    for (var i = 0; i < _glow.length; i++) {
      _sung[i] = (i < done || i == active) ? 1.0 : 0.0;
      _glow[i] = i == active ? 1.0 : 0.0;
    }
    _syncPaintedBuffers();
  }

  void _ensureTicking() {
    if (!_foreground || _ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _initBuffers();
    _playing = widget.studio.playing;
    _clock.addListener(_onClock);
    widget.studio.addListener(_onStudio);
    sync(initial: true);
  }

  void _onLifecycle(AppLifecycleState state) {
    final foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _ticker.stop();
      _lastTick = Duration.zero;
      return;
    }
    _lastNowMs = null;
    sync(initial: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _useSweep = !quiet(context) && !palette(context).high;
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
      _cache.invalidate();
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

  // Smoothly drive both continuous left-to-right karaoke fill (_playMs) and
  // word glow release tails across syllables at vsync rate.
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
    _sampleMs = now.toDouble();

    final continuous =
        !initial &&
        playing &&
        prevNow != null &&
        now >= prevNow &&
        now - prevNow <= 480 &&
        count >= done;

    if (!continuous) {
      _playMs = _sampleMs;
      _sweepTick.value++;
    } else if (_sampleMs > _playMs + 220 || _sampleMs < _playMs - 140) {
      _playMs = _sampleMs;
      _sweepTick.value++;
    }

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
      if (playing && _needsSweepFrames()) _ensureTicking();
      if (!initial) {
        _repaint.value++;
        _sweepTick.value++;
      }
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
    _syncPaintedBuffers();
    _ensureTicking();
    if (!initial) {
      _repaint.value++;
      _sweepTick.value++;
    }
  }

  bool _needsSweepFrames() {
    if (!_playing || widget.line.words.isEmpty) return false;
    final firstStart = widget.line.words.first.startMs.toDouble();
    final finishEnd = _lineEndMs + 130.0;
    // Allow at most 150ms lookahead beyond the last audio sample so stalled
    // streams or test pumpAndSettle settle promptly without runaway tickers.
    final capMs = math.min(finishEnd, _sampleMs + 150.0);
    return _playMs >= firstStart - 80.0 && _playMs < capMs - .5;
  }

  bool _needsMoreFrames() {
    if (_needsSweepFrames()) return true;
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
    if (!_playing || !_foreground) {
      _ticker.stop();
      return;
    }
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, .25);
    _lastTick = elapsed;
    if (dt <= 0) return;

    final speed = widget.studio.effectiveSpeed;
    final words = widget.line.words;
    var anyPending = false;
    var spanChanged = false;
    var sweepChanged = false;

    // Advance continuous karaoke clock smoothly on vsync, gently converging
    // toward audio samples while capping lookahead to 150ms.
    if (words.isNotEmpty) {
      final finishEnd = _lineEndMs + 130.0;
      final capMs = math.min(finishEnd, _sampleMs + 150.0);
      if (_playMs < capMs - .5) {
        final advance = dt * 1000.0 * speed;
        var nextPlay = _playMs + advance;
        final lag = _sampleMs - nextPlay;
        if (lag > 18) {
          nextPlay += lag * (1 - math.exp(-dt * 12));
        }
        nextPlay = math.min(nextPlay, capMs);
        if ((nextPlay - _playMs).abs() > .05) {
          _playMs = nextPlay;
          sweepChanged = true;
        }
        if (_playMs < capMs - .5) anyPending = true;
      }
    }

    // In sweep mode the hidden RichText is opacity-0 metadata only; throttle
    // its span rebuilds to coarse milestones (~8% delta or settled endpoints)
    // so we avoid 60-120fps invisible TextSpan reshaping on the CPU.
    final minDelta = _useSweep ? .12 : .012;
    for (var i = 0; i < _glow.length; i++) {
      final isActive = i == active;
      final targetGlow = isActive ? 1.0 : 0.0;
      final targetSung = (i < done || isActive) ? 1.0 : 0.0;

      final double tauGlow;
      if (isActive) {
        final dur =
            (words[i].durationMs > 0 ? words[i].durationMs : 120) / speed;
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
      } else if (_glow[i] != targetGlow) {
        _glow[i] = targetGlow;
      }

      final sGap = targetSung - _sung[i];
      if (sGap.abs() > .012) {
        _sung[i] += sGap * (1 - math.exp(-dt / tauSung));
        if ((targetSung - _sung[i]).abs() <= .012) {
          _sung[i] = targetSung;
        } else {
          anyPending = true;
        }
      } else if (_sung[i] != targetSung) {
        _sung[i] = targetSung;
      }

      if ((_glow[i] - _paintedGlow[i]).abs() >= minDelta ||
          (_glow[i] == targetGlow && _paintedGlow[i] != targetGlow) ||
          (_sung[i] - _paintedSung[i]).abs() >= minDelta ||
          (_sung[i] == targetSung && _paintedSung[i] != targetSung)) {
        spanChanged = true;
      }
    }

    if (spanChanged) {
      _syncPaintedBuffers();
      _repaint.value++;
    }
    if (sweepChanged) _sweepTick.value++;
    if (!anyPending) _ticker.stop();
  }

  @override
  void dispose() {
    lifecycle.dispose();
    _clock.removeListener(_onClock);
    widget.studio.removeListener(_onStudio);
    _ticker.dispose();
    _repaint.dispose();
    _sweepTick.dispose();
    _cache.dispose();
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
        widget.glowEnabled &&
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
                    )!.withValues(alpha: (colors.dark ? .41 : .34) * effective),
                    blurRadius: 13,
                  ),
                ]
              : [
                  Shadow(
                    color: (colors.dark ? highlight : colors.accent).withValues(
                      alpha: (colors.dark ? .57 : .18) * effective,
                    ),
                    blurRadius: widget.spotlight
                        ? (colors.dark ? 10 : 5)
                        : (colors.dark ? 6 : 4),
                  ),
                  if (colors.dark)
                    Shadow(
                      color: highlight.withValues(alpha: .29 * effective),
                      blurRadius: widget.spotlight ? 23 : 13,
                    ),
                ],
        ),
      );
    }

    final richText = AnimatedBuilder(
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
          final s = reduced
              ? ((i < done || i == active) ? 1.0 : 0.0)
              : _sung[i];
          if (g <= .01 && s >= .995) {
            children.add(
              TextSpan(
                text: parts[i].text,
                style: TextStyle(color: sung),
              ),
            );
          } else if (g <= .01 && s <= .005) {
            children.add(
              TextSpan(
                text: parts[i].text,
                style: TextStyle(color: upcoming),
              ),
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

    if (reduced || colors.high) return richText;

    // Strip animated color/shadows from the inherited DefaultTextStyle so
    // _KaraokeLayoutCache never tears down and re-bakes its GPU texture every
    // frame while an enclosing AnimatedDefaultTextStyle transitions on line switch.
    final inheritedStyle = DefaultTextStyle.of(context).style;
    final baseStyle = TextStyle(
      inherit: inheritedStyle.inherit,
      fontSize: inheritedStyle.fontSize,
      fontWeight: inheritedStyle.fontWeight,
      fontStyle: inheritedStyle.fontStyle,
      letterSpacing: inheritedStyle.letterSpacing,
      wordSpacing: inheritedStyle.wordSpacing,
      textBaseline: inheritedStyle.textBaseline,
      height: inheritedStyle.height,
      leadingDistribution: inheritedStyle.leadingDistribution,
      locale: inheritedStyle.locale,
      fontFamily: inheritedStyle.fontFamily,
      fontFamilyFallback: inheritedStyle.fontFamilyFallback,
      fontFeatures: inheritedStyle.fontFeatures,
      fontVariations: inheritedStyle.fontVariations,
    );
    final sweepUnsung = widget.orbit
        ? sung.withValues(alpha: colors.dark ? .44 : .40)
        : sung.withValues(alpha: colors.dark ? .36 : .34);
    final sweepLit = widget.orbit
        ? Color.lerp(sung, highlight, colors.dark ? .32 : .48)!
        : colors.dark
        ? Color.lerp(white, highlight, .24)!
        : Color.lerp(highlight, sung, .18)!;
    final sweepShadows = !glow
        ? const <Shadow>[]
        : widget.orbit
        ? [
            Shadow(
              color: Color.lerp(
                highlight,
                white,
                colors.dark ? .28 : .72,
              )!.withValues(alpha: colors.dark ? .44 : .34),
              blurRadius: 14,
            ),
          ]
        : colors.dark
        ? [
            Shadow(
              color: highlight.withValues(alpha: .52),
              blurRadius: widget.spotlight ? 14 : 8,
            ),
            Shadow(
              color: colors.accent.withValues(alpha: .28),
              blurRadius: widget.spotlight ? 26 : 16,
            ),
          ]
        : [
            Shadow(
              color: white.withValues(alpha: .65),
              blurRadius: widget.spotlight ? 10 : 6,
            ),
            Shadow(
              color: colors.accent.withValues(alpha: .16),
              blurRadius: widget.spotlight ? 7 : 5,
            ),
          ];

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Preserve exact layout bounds, semantics, and word-timed span metadata
        // while skipping its paint (opacity: 0) in favor of the smooth
        // per-pixel left-to-right karaoke gradient sweep painted above.
        FadeTransition(opacity: kAlwaysDismissedAnimation, child: richText),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: CustomPaint(
                key: const ValueKey('karaoke-sweep-paint'),
                painter: _KaraokeSweepPainter(
                  cache: _cache,
                  line: widget.line,
                  style: baseStyle,
                  align: widget.align,
                  direction: Directionality.of(context),
                  scaler: MediaQuery.textScalerOf(context),
                  pixelRatio: MediaQuery.devicePixelRatioOf(context),
                  unsungColor: sweepUnsung,
                  litColor: sweepLit,
                  litShadows: sweepShadows,
                  playMs: () => _playMs,
                  onBaked: () {
                    if (mounted) _sweepTick.value++;
                  },
                  repaint: _sweepTick,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

typedef _WordSegment = ({
  int wordIndex,
  int startMs,
  int durationMs,
  double left,
  double right,
  double top,
  double bottom,
});

typedef _SweepLineBand = ({
  double top,
  double bottom,
  double left,
  double right,
  List<_WordSegment> segments,
});

/// Caches shaped unsung & lit TextPainters, an asynchronously pre-baked GPU
/// bitmap for the glowing lit pass (zero UI-thread raster stall on line switch),
/// and per-word bounding boxes so 60/120fps karaoke sweeps run with zero
/// per-frame text shaping, zero per-frame shadow blurs, and zero saveLayer calls.
class _KaraokeLayoutCache {
  static const double pad = 44.0;
  static const double _maxTextureEdge = 1600.0;

  /// Extra layout width handed to the shaping painters. The widget's own
  /// width can come out a float hair narrower than the paragraph's intrinsic
  /// width (e.g. 426.71994 vs 426.72 for a full 7-glyph line), which made the
  /// last glyph wrap onto a second line and paint as a centred ghost over the
  /// row below. A one-pixel slack keeps single-line karaoke lyrics on one line.
  static const double _layoutSlack = 1.0;

  String? _text;
  TextStyle? _style;
  TextAlign? _align;
  TextDirection? _direction;
  TextScaler? _scaler;
  Color? _unsungColor;
  Color? _litColor;
  int _shadowHash = 0;
  double _width = -1;
  double _pixelRatio = -1;
  int _bakeGen = 0;
  bool _disposed = false;

  TextPainter? basePainter;
  TextPainter? litPainter;
  ui.Image? litImage;
  double imageScale = 1.0;
  double logicalWidth = 0;
  double logicalHeight = 0;
  List<_SweepLineBand> bands = const [];
  bool isVertical = false;
  double fontSize = 24;

  void invalidate() {
    _text = null;
  }

  void _bakeLitAsync(
    TextPainter painter,
    double width,
    double height,
    double scale,
    VoidCallback? onBaked,
  ) {
    final pxW = ((width + pad * 2) * scale).ceil();
    final pxH = ((height + pad * 2) * scale).ceil();
    if (pxW <= 0 || pxH <= 0) return;
    final gen = ++_bakeGen;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, pxW.toDouble(), pxH.toDouble()),
    );
    canvas.scale(scale, scale);
    canvas.translate(pad, pad);
    painter.paint(canvas, Offset.zero);
    final picture = recorder.endRecording();
    picture
        .toImage(pxW, pxH)
        .then(
          (image) {
            picture.dispose();
            if (_disposed || gen != _bakeGen) {
              image.dispose();
              return;
            }
            litImage?.dispose();
            litImage = image;
            onBaked?.call();
          },
          onError: (Object _, StackTrace _) {
            picture.dispose();
          },
        );
  }

  void ensure({
    required LyricLine line,
    required TextStyle style,
    required TextAlign align,
    required TextDirection direction,
    required TextScaler scaler,
    required double pixelRatio,
    required Color unsungColor,
    required Color litColor,
    required List<Shadow> litShadows,
    required double width,
    VoidCallback? onBaked,
  }) {
    final sHash = Object.hashAll(litShadows);
    final clampedDpr = pixelRatio.clamp(1.0, 2.0);
    if (_text == line.text &&
        _style == style &&
        _align == align &&
        _direction == direction &&
        _scaler == scaler &&
        _unsungColor == unsungColor &&
        _litColor == litColor &&
        _shadowHash == sHash &&
        (_width - width).abs() < .25 &&
        (_pixelRatio - clampedDpr).abs() < .05 &&
        basePainter != null &&
        litPainter != null) {
      return;
    }
    _bakeGen++;
    basePainter?.dispose();
    litPainter?.dispose();
    litImage?.dispose();
    litImage = null;

    _text = line.text;
    _style = style;
    _align = align;
    _direction = direction;
    _scaler = scaler;
    _unsungColor = unsungColor;
    _litColor = litColor;
    _shadowHash = sHash;
    _width = width;
    _pixelRatio = clampedDpr;
    fontSize = scaler.scale(style.fontSize ?? 24.0);

    final layoutWidth = width + _layoutSlack;
    final base = TextPainter(
      text: TextSpan(
        text: line.text,
        style: style.copyWith(
          color: unsungColor,
          backgroundColor: null,
          shadows: const [],
        ),
      ),
      textAlign: align,
      textDirection: direction,
      textScaler: scaler,
    )..layout(minWidth: width, maxWidth: layoutWidth);

    final lit = TextPainter(
      text: TextSpan(
        text: line.text,
        style: style.copyWith(
          color: litColor,
          backgroundColor: null,
          shadows: litShadows,
        ),
      ),
      textAlign: align,
      textDirection: direction,
      textScaler: scaler,
    )..layout(minWidth: width, maxWidth: layoutWidth);

    basePainter = base;
    litPainter = lit;
    logicalWidth = layoutWidth;
    logicalHeight = math.max(base.height, lit.height);

    final maxDim = math.max(logicalWidth + pad * 2, logicalHeight + pad * 2);
    final scale = maxDim > 0
        ? math.min(clampedDpr, _maxTextureEdge / maxDim)
        : 1.0;
    imageScale = scale > 0 ? scale : 1.0;
    _bakeLitAsync(lit, logicalWidth, logicalHeight, imageScale, onBaked);

    final metrics = base.computeLineMetrics();
    final rawLines = line.text.split('\n');
    final avgNonEmpty = rawLines.isEmpty
        ? 0.0
        : rawLines.fold<int>(0, (s, r) => s + r.trim().length) /
              rawLines.length;
    isVertical = rawLines.length >= 3 && avgNonEmpty > 0 && avgNonEmpty <= 2.2;

    final lineBands = <_SweepLineBand>[];
    for (final m in metrics) {
      final top = m.baseline - m.ascent;
      final bottom = top + m.height;
      lineBands.add((
        top: top,
        bottom: bottom,
        left: m.left,
        right: m.left + m.width,
        segments: <_WordSegment>[],
      ));
    }

    var offset = 0;
    final words = line.words;
    var aligned = true;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (!line.text.startsWith(w.text, offset)) {
        aligned = false;
        break;
      }
      final start = offset;
      final end = offset + w.text.length;
      offset = end;
      if (w.text.isEmpty) continue;
      final boxes = base.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      final dur = w.durationMs > 0 ? w.durationMs : 120;
      for (final b in boxes) {
        final rect = b.toRect();
        if (rect.width <= 0 && rect.height <= 0) continue;
        final cy = rect.center.dy;
        var bestIdx = 0;
        var bestDist = double.infinity;
        for (var li = 0; li < lineBands.length; li++) {
          final mid = (lineBands[li].top + lineBands[li].bottom) * .5;
          final d = (cy - mid).abs();
          if (d < bestDist) {
            bestDist = d;
            bestIdx = li;
          }
        }
        if (bestIdx < lineBands.length) {
          lineBands[bestIdx].segments.add((
            wordIndex: i,
            startMs: w.startMs,
            durationMs: dur,
            left: rect.left,
            right: rect.right,
            top: rect.top,
            bottom: rect.bottom,
          ));
        }
      }
    }

    // Fallback: if word texts didn't line up with line.text verbatim, divide
    // each line proportionally across words so the wipe still sweeps smoothly.
    if (!aligned && lineBands.isNotEmpty && words.isNotEmpty) {
      for (final b in lineBands) {
        b.segments.clear();
      }
      final first = words.first;
      final last = words.last;
      final totalSpan = math.max(
        120,
        last.startMs +
            (last.durationMs > 0 ? last.durationMs : 120) -
            first.startMs,
      );
      final totalW = lineBands.fold<double>(
        0,
        (sum, b) => sum + math.max(1.0, b.right - b.left),
      );
      var accW = 0.0;
      for (var li = 0; li < lineBands.length; li++) {
        final b = lineBands[li];
        final bw = math.max(1.0, b.right - b.left);
        final segStart = first.startMs + (totalSpan * (accW / totalW)).round();
        final segDur = math.max(80, (totalSpan * (bw / totalW)).round());
        accW += bw;
        b.segments.add((
          wordIndex: li,
          startMs: segStart,
          durationMs: segDur,
          left: b.left,
          right: b.right,
          top: b.top,
          bottom: b.bottom,
        ));
      }
    }

    bands = lineBands;
  }

  void dispose() {
    _disposed = true;
    _bakeGen++;
    basePainter?.dispose();
    litPainter?.dispose();
    litImage?.dispose();
    basePainter = null;
    litPainter = null;
    litImage = null;
  }
}

class _KaraokeSweepPainter extends CustomPainter {
  _KaraokeSweepPainter({
    required this.cache,
    required this.line,
    required this.style,
    required this.align,
    required this.direction,
    required this.scaler,
    required this.pixelRatio,
    required this.unsungColor,
    required this.litColor,
    required this.litShadows,
    required this.playMs,
    this.onBaked,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const int _featherSteps = 8;
  static final _imgPaint = Paint()..filterQuality = FilterQuality.low;
  // Pre-allocated cosine-eased alpha strip paints avoid canvas.saveLayer and
  // per-frame Gradient allocations across the narrow moving feather edge.
  static final List<Paint> _featherPaints = List<Paint>.generate(
    _featherSteps,
    (k) {
      final t = (k + .5) / _featherSteps;
      final a = (.5 + .5 * math.cos(math.pi * t)).clamp(0.0, 1.0);
      return Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(255, 255, 255, a);
    },
  );

  final _KaraokeLayoutCache cache;
  final LyricLine line;
  final TextStyle style;
  final TextAlign align;
  final TextDirection direction;
  final TextScaler scaler;
  final double pixelRatio;
  final Color unsungColor;
  final Color litColor;
  final List<Shadow> litShadows;
  final double Function() playMs;
  final VoidCallback? onBaked;

  Rect lineClipRect(int bandIndex, Size size) {
    final bands = cache.bands;
    final band = bands[bandIndex];
    final vPad = math.min(
      _KaraokeLayoutCache.pad,
      (band.bottom - band.top) * .45,
    );
    final laneTop = bandIndex == 0
        ? -_KaraokeLayoutCache.pad
        : (bands[bandIndex - 1].bottom + band.top) * .5;
    final laneBottom = bandIndex == bands.length - 1
        ? size.height + _KaraokeLayoutCache.pad
        : (band.bottom + bands[bandIndex + 1].top) * .5;
    return Rect.fromLTRB(
      -_KaraokeLayoutCache.pad,
      math.max(band.top - vPad, laneTop),
      size.width + _KaraokeLayoutCache.pad,
      math.min(band.bottom + vPad, laneBottom),
    );
  }

  void _drawTextureSlice(
    Canvas canvas,
    ui.Image image,
    Rect dst, [
    Paint? paint,
  ]) {
    if (dst.width <= .1 || dst.height <= .1) return;
    final pad = _KaraokeLayoutCache.pad;
    final scale = cache.imageScale;
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final srcL = ((dst.left + pad) * scale).clamp(0.0, imgW);
    final srcT = ((dst.top + pad) * scale).clamp(0.0, imgH);
    final srcR = ((dst.right + pad) * scale).clamp(0.0, imgW);
    final srcB = ((dst.bottom + pad) * scale).clamp(0.0, imgH);
    if (srcR <= srcL + .1 || srcB <= srcT + .1) return;
    final clampedDst = Rect.fromLTRB(
      srcL / scale - pad,
      srcT / scale - pad,
      srcR / scale - pad,
      srcB / scale - pad,
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTRB(srcL, srcT, srcR, srcB),
      clampedDst,
      paint ?? _imgPaint,
    );
  }

  void _drawFeatheredHorizontal(
    Canvas canvas,
    ui.Image image,
    double top,
    double bottom,
    double fadeStart,
    double fadeEnd,
    double clipLeft,
    double clipRight,
  ) {
    final span = fadeEnd - fadeStart;
    if (span <= .25) return;
    final step = span / _featherSteps;
    for (var k = 0; k < _featherSteps; k++) {
      final l = (fadeStart + step * k).clamp(clipLeft, clipRight);
      final r = (fadeStart + step * (k + 1)).clamp(clipLeft, clipRight);
      if (r <= l + .1) continue;
      _drawTextureSlice(
        canvas,
        image,
        Rect.fromLTRB(l, top, r, bottom),
        _featherPaints[k],
      );
    }
  }

  void _drawFeatheredVertical(
    Canvas canvas,
    ui.Image image,
    double left,
    double right,
    double fadeStart,
    double fadeEnd,
    double clipTop,
    double clipBottom,
  ) {
    final span = fadeEnd - fadeStart;
    if (span <= .25) return;
    final step = span / _featherSteps;
    for (var k = 0; k < _featherSteps; k++) {
      final t = (fadeStart + step * k).clamp(clipTop, clipBottom);
      final b = (fadeStart + step * (k + 1)).clamp(clipTop, clipBottom);
      if (b <= t + .1) continue;
      _drawTextureSlice(
        canvas,
        image,
        Rect.fromLTRB(left, t, right, b),
        _featherPaints[k],
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    cache.ensure(
      line: line,
      style: style,
      align: align,
      direction: direction,
      scaler: scaler,
      pixelRatio: pixelRatio,
      unsungColor: unsungColor,
      litColor: litColor,
      litShadows: litShadows,
      width: size.width,
      onBaked: onBaked,
    );
    final base = cache.basePainter;
    final lit = cache.litPainter;
    if (base == null || lit == null) return;
    final litImg = cache.litImage;
    const glowPad = _KaraokeLayoutCache.pad;
    final fullBounds = Rect.fromLTRB(
      -glowPad,
      -glowPad,
      size.width + glowPad,
      size.height + glowPad,
    );

    // 1. Paint crisp unsung base directly through the native glyph atlas
    // (zero shadows -> zero offscreen bitmap or toImageSync stall).
    base.paint(canvas, Offset.zero);

    final now = playMs();
    final bands = cache.bands;
    if (bands.isEmpty) return;

    final feather = (cache.fontSize * .56).clamp(16.0, 44.0);

    if (cache.isVertical) {
      // Top-to-bottom continuous sweep for vertical Orbit lyric columns.
      double? sweepY;
      var allDone = true;
      var anyStarted = false;
      var lastEndMs = 0.0;
      for (final band in bands) {
        for (final seg in band.segments) {
          final end = (seg.startMs + seg.durationMs).toDouble();
          if (end > lastEndMs) lastEndMs = end;
          if (now <= seg.startMs) {
            allDone = false;
          } else if (now >= end) {
            anyStarted = true;
            sweepY = sweepY == null ? seg.bottom : math.max(sweepY, seg.bottom);
          } else {
            anyStarted = true;
            allDone = false;
            final p = ((now - seg.startMs) / seg.durationMs).clamp(0.0, 1.0);
            final y = seg.top + (seg.bottom - seg.top) * p;
            sweepY = sweepY == null ? y : math.max(sweepY, y);
          }
        }
      }
      if (!anyStarted) return;
      if (allDone && now >= lastEndMs + 110) {
        if (litImg != null) {
          _drawTextureSlice(canvas, litImg, fullBounds);
        } else {
          lit.paint(canvas, Offset.zero);
        }
        return;
      }
      final tail = allDone
          ? ((now - lastEndMs) / 110.0).clamp(0.0, 1.0) * feather * .65
          : 0.0;
      final front = (sweepY ?? 0.0) + tail;
      final fadeStart = front - feather * .55;
      final fadeEnd = math.max(fadeStart + .5, front + feather * .45);
      if (litImg != null) {
        final solidBottom = fadeStart.clamp(fullBounds.top, fullBounds.bottom);
        if (solidBottom > fullBounds.top + .25) {
          _drawTextureSlice(
            canvas,
            litImg,
            Rect.fromLTRB(
              fullBounds.left,
              fullBounds.top,
              fullBounds.right,
              solidBottom,
            ),
          );
        }
        _drawFeatheredVertical(
          canvas,
          litImg,
          fullBounds.left,
          fullBounds.right,
          fadeStart,
          fadeEnd,
          fullBounds.top,
          fullBounds.bottom,
        );
        return;
      }
      // First-frame fallback while async litImage finishes baking: zero saveLayer.
      final clipBottom = front.clamp(fullBounds.top, fullBounds.bottom);
      if (clipBottom > fullBounds.top + .25) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(
            fullBounds.left,
            fullBounds.top,
            fullBounds.right,
            clipBottom,
          ),
        );
        lit.paint(canvas, Offset.zero);
        canvas.restore();
      }
      return;
    }

    // 2. Paint each visual line left-to-right: direct GPU texture blit for the
    // already-lit span + zero-saveLayer cosine-eased alpha strips at the edge.
    for (var bandIndex = 0; bandIndex < bands.length; bandIndex++) {
      final band = bands[bandIndex];
      final segs = band.segments;
      if (segs.isEmpty) continue;
      double? sweepX;
      var allDone = true;
      var anyStarted = false;
      var firstStartMs = double.infinity;
      var lastEndMs = 0.0;

      for (final seg in segs) {
        final start = seg.startMs.toDouble();
        final end = (seg.startMs + seg.durationMs).toDouble();
        if (start < firstStartMs) firstStartMs = start;
        if (end > lastEndMs) lastEndMs = end;
        if (now <= start) {
          allDone = false;
        } else if (now >= end) {
          anyStarted = true;
          sweepX = sweepX == null ? seg.right : math.max(sweepX, seg.right);
        } else {
          anyStarted = true;
          allDone = false;
          final p = ((now - start) / seg.durationMs).clamp(0.0, 1.0);
          final x = seg.left + (seg.right - seg.left) * p;
          sweepX = sweepX == null ? x : math.max(sweepX, x);
        }
      }

      if (!anyStarted) continue;
      final bandRect = lineClipRect(bandIndex, size);

      if (allDone && now >= lastEndMs + 100) {
        if (litImg != null) {
          _drawTextureSlice(canvas, litImg, bandRect);
        } else {
          canvas.save();
          canvas.clipRect(bandRect);
          lit.paint(canvas, Offset.zero);
          canvas.restore();
        }
        continue;
      }

      // Smoothly finish clearing the final character's right edge after endMs.
      final tail = allDone
          ? ((now - lastEndMs) / 100.0).clamp(0.0, 1.0) * feather * .65
          : 0.0;
      final ramp = ((now - firstStartMs) / 80.0).clamp(0.0, 1.0);
      final front = (sweepX ?? band.left) + tail;
      final fadeStart = front - feather * .58;
      final fadeEnd = math.max(fadeStart + .5, front + feather * .42 * ramp);

      if (litImg != null) {
        final solidRight = fadeStart.clamp(bandRect.left, bandRect.right);
        if (solidRight > bandRect.left + .25) {
          _drawTextureSlice(
            canvas,
            litImg,
            Rect.fromLTRB(
              bandRect.left,
              bandRect.top,
              solidRight,
              bandRect.bottom,
            ),
          );
        }
        _drawFeatheredHorizontal(
          canvas,
          litImg,
          bandRect.top,
          bandRect.bottom,
          fadeStart,
          fadeEnd,
          bandRect.left,
          bandRect.right,
        );
        continue;
      }

      // First-frame fallback while async litImage finishes baking: zero saveLayer.
      final clipRight = front.clamp(bandRect.left, bandRect.right);
      if (clipRight > bandRect.left + .25) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(
            bandRect.left,
            bandRect.top,
            clipRight,
            bandRect.bottom,
          ),
        );
        lit.paint(canvas, Offset.zero);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_KaraokeSweepPainter old) =>
      old.line != line ||
      old.style != style ||
      old.align != align ||
      old.pixelRatio != pixelRatio ||
      old.unsungColor != unsungColor ||
      old.litColor != litColor ||
      !listEquals(old.litShadows, litShadows) ||
      old.direction != direction ||
      old.scaler != scaler;
}

class _FocusLyrics extends StatelessWidget {
  const _FocusLyrics({
    required this.lines,
    required this.index,
    required this.studio,
    required this.showTranslation,
  });

  final List<LyricLine> lines;
  final int index;
  final StudioController studio;
  final bool showTranslation;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final line = lines[index];
    final upcoming = index + 1 < lines.length ? lines[index + 1] : null;
    final translation = showTranslation ? line.translation : null;
    final nextTranslation = showTranslation ? upcoming?.translation : null;
    final reduced = colors.high || quiet(context);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 680;
        final compact = box.maxHeight < 340;
        final ideal = math
            .min(box.maxWidth / (wide ? 16.5 : 13.5), box.maxHeight / 5.4)
            .clamp(24.0, 62.0);
        // Give medium-length lines a little room before falling back to
        // wrapping. Keep enlarged accessibility text at its requested scale.
        final scaler = MediaQuery.textScalerOf(context);
        var size = ideal;
        if (ideal >= 30 && scaler.scale(ideal) <= ideal) {
          final probe = TextPainter(
            text: TextSpan(
              text: line.text,
              style: type(
                ideal,
                weight: FontWeight.w700,
              ).copyWith(letterSpacing: ideal * .016),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          final fit = (box.maxWidth * .94) / math.max(1, probe.width);
          if (fit < 1 && fit > .72) size = ideal * fit * .985;
          probe.dispose();
        }
        final style =
            type(
              size,
              weight: FontWeight.w700,
              color: colors.ink,
              height: 1.28,
            ).copyWith(
              letterSpacing: size * .016,
              shadows: colors.high
                  ? null
                  : colors.dark
                  ? [
                      Shadow(
                        color: colors.accent.withValues(alpha: .44),
                        blurRadius: 20,
                      ),
                      if (line.words.isEmpty)
                        Shadow(
                          color: Color.lerp(
                            colors.accent,
                            const Color(0xffffe2a8),
                            .45,
                          )!.withValues(alpha: .30),
                          blurRadius: 28,
                        ),
                    ]
                  : [
                      Shadow(
                        color: white.withValues(alpha: .72),
                        blurRadius: 12,
                      ),
                      Shadow(
                        color: colors.accent.withValues(alpha: .14),
                        blurRadius: 6,
                      ),
                    ],
            );
        final nextSize = (size * .56).clamp(17.0, 34.0);
        final nextStyle = type(
          nextSize,
          weight: FontWeight.w500,
          color: colors.high
              ? colors.muted
              : colors.ink.withValues(alpha: colors.dark ? .46 : .42),
          height: 1.38,
        ).copyWith(letterSpacing: nextSize * .012);
        final span = line.words.isNotEmpty
            ? line.words.last.startMs +
                  line.words.last.durationMs -
                  line.words.first.startMs
            : (upcoming?.time != null && line.time != null
                  ? (upcoming!.time! - line.time!).inMilliseconds
                  : 3600);
        final duration = motionTime(
          context,
          (span * .40).round().clamp(210, 560),
        );
        final caption = translation != null && translation.isNotEmpty
            ? Padding(
                padding: EdgeInsets.only(top: (size * .26).clamp(8.0, 18.0)),
                child: Text(
                  translation,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type(
                    (size * .37).clamp(14.5, 24.0),
                    weight: FontWeight.w500,
                    height: 1.44,
                    color: colors.high
                        ? colors.ink
                        : colors.ink.withValues(alpha: colors.dark ? .78 : .74),
                  ),
                ),
              )
            : null;
        Widget primaryWords = DefaultTextStyle(
          style: style,
          textAlign: TextAlign.center,
          child: _TimedWords(
            line: line,
            studio: studio,
            align: TextAlign.center,
            spotlight: true,
          ),
        );
        if (line.words.isEmpty && !reduced && line.time != null) {
          primaryWords = _LineSheen(
            clock: studio.lyricTimeline,
            start: line.time!.inMilliseconds,
            span: span.clamp(700, 7500),
            child: primaryWords,
          );
        }
        final dividerGap = (size * .34).clamp(12.0, 26.0);
        final upcomingWidget = upcoming == null
            ? null
            : SpringTap(
                key: ValueKey(('focus-next-line', index + 1)),
                label: '跳转到下一句：${upcoming.text}',
                hint: false,
                hoverTint: false,
                radius: 16,
                onTap: upcoming.time == null
                    ? null
                    : () => studio.seekLyric(upcoming.time!),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        upcoming.text,
                        textAlign: TextAlign.center,
                        maxLines: compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: nextStyle,
                      ),
                      if (!compact &&
                          nextTranslation != null &&
                          nextTranslation.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          nextTranslation,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            (nextSize * .62).clamp(12.0, 16.5),
                            color: colors.high
                                ? colors.muted
                                : colors.ink.withValues(
                                    alpha: colors.dark ? .34 : .32,
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
        final phrase = SingleChildScrollView(
          key: ValueKey(('focus-line', index)),
          primary: false,
          clipBehavior: reduced ? Clip.hardEdge : Clip.none,
          padding: reduced
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          physics: const ClampingScrollPhysics(),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                primaryWords,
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
                              offset: Offset(0, (1 - t) * size * .22),
                              child: child,
                            ),
                          ),
                        ),
                ),
                if (upcomingWidget != null) ...[
                  SizedBox(height: dividerGap),
                  // Slender luminous editorial divider separating the active
                  // line from the upcoming companion line.
                  if (reduced)
                    Container(width: 64, height: 1.5, color: colors.rule)
                  else
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: duration,
                      curve: const Interval(
                        .14,
                        .92,
                        curve: Curves.easeOutCubic,
                      ),
                      builder: (_, t, _) => Transform.scale(
                        scaleX: .35 + .65 * t,
                        child: Container(
                          width: wide ? 92 : 68,
                          height: 2,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: [
                                clear,
                                colors.accent.withValues(
                                  alpha:
                                      (colors.dark ? .62 : .48) *
                                      (.25 + .65 * t),
                                ),
                                clear,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  SizedBox(height: dividerGap * .85),
                  if (reduced)
                    upcomingWidget
                  else
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: duration,
                      curve: const Interval(.22, 1, curve: Curves.easeOutCubic),
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: .45,
                          sigmaY: .45,
                          tileMode: TileMode.decal,
                        ),
                        child: upcomingWidget,
                      ),
                      builder: (_, t, child) => FadeTransition(
                        opacity: AlwaysStoppedAnimation<double>(t),
                        child: Transform.translate(
                          offset: Offset(0, (1 - t) * nextSize * .48),
                          child: child,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
        final stage = reduced
            ? Center(child: phrase)
            : Center(
                child: AnimatedSwitcher(
                  duration: duration,
                  reverseDuration: Duration(
                    milliseconds: math.min(260, duration.inMilliseconds ~/ 2),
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
        return stage;
      },
    );
  }
}

/// A fluid upward exit clears the baseline while the incoming pair ascends
/// from the companion slot into radiant focus. On interruption
/// DualTransitionBuilder retraces the active arc cleanly.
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
                      .08,
                      1,
                      curve: Cubic(.19, .68, .20, 1),
                    ).transform(t)
              : Curves.easeOutSine.transform(t);
          final opacity = entering
              ? const Interval(0, .52, curve: Curves.easeOutCubic).transform(t)
              : 1 - const Interval(0, .92, curve: stateEase).transform(t);
          final amount = entering ? distance : -distance;
          final zoom = 1 - distance * (entering ? .075 : .052);
          final sigma = distance * (entering ? 4.8 : 5.4);
          return Opacity(
            opacity: opacity,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .001)
                ..translateByDouble(
                  0,
                  amount * size * (entering ? .88 : 1.04),
                  0,
                  1,
                )
                ..rotateX(-.18 * amount)
                ..scaleByDouble(zoom, zoom, 1, 1),
              child: ImageFiltered(
                enabled: sigma > .12,
                imageFilter: ImageFilter.blur(
                  sigmaX: sigma,
                  sigmaY: sigma,
                  tileMode: TileMode.decal,
                ),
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
