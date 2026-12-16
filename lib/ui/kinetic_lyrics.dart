part of 'lyric_view.dart';

class _KineticLyrics extends StatelessWidget {
  const _KineticLyrics({
    required this.studio,
    required this.lines,
    required this.index,
    required this.chat,
    required this.showTranslation,
    required this.intro,
    this.chromeVisible = true,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool chat, showTranslation, intro, chromeVisible;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final calm = colors.high || quiet(context);
    final line = lines[index];
    final translation = showTranslation && !intro ? line.translation : null;
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final tiny = h < 460;
        final chatBottom = tiny ? 78.0 : math.max(114.0, h * .14);
        final subtitleBottom = chromeVisible
            ? (mobile
                  ? (tiny ? 64.0 : 84.0)
                  : (tiny ? 76.0 : math.max(106.0, h * .135)))
            : (mobile ? (tiny ? 16.0 : 30.0) : (tiny ? 24.0 : 34.0));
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
                bottom:
                    chatBottom + (translation == null ? (tiny ? 4 : 20) : 44),
                child: _DialogueCamera(
                  playing: studio.playing,
                  calm: calm,
                  intro: intro,
                  index: index,
                  stageWidth: w,
                  stageHeight: h,
                  builder: (phase) => _Dialogue(
                    studio: studio,
                    lines: lines,
                    index: index,
                    calm: calm,
                    phase: phase,
                    intro: intro,
                  ),
                ),
              )
            else
              Positioned.fill(
                child: _FlyingLine(
                  studio: studio,
                  lines: lines,
                  index: index,
                  calm: calm,
                  intro: intro,
                ),
              ),
            if (translation != null)
              AnimatedPositioned(
                key: const ValueKey('kinetic-translation'),
                duration: motionTime(context, chromeVisible ? 260 : 480),
                curve: Curves.easeInOutCubic,
                left: w * .09,
                right: w * .09,
                bottom: subtitleBottom,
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
    required this.calm,
    required this.intro,
  });
  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool calm, intro;

  @override
  State<_FlyingLine> createState() => _FlyingLineState();
}

class _FlyingLineState extends State<_FlyingLine>
    with TickerProviderStateMixin {
  late _OrbitRoute route = _OrbitRoute(widget.lines);
  late int goal;
  _OrbitStop get stop => route.stops[goal];
  late bool playing;
  late final Ticker _ticker = createTicker(_onTick);
  late final AnimationController _idleBlend = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    reverseDuration: const Duration(milliseconds: 420),
  );
  final _frameTick = ValueNotifier<int>(0);
  ValueListenable<double>? _attachedPhase;
  double _phaseOrigin = 0;
  double _lastPhase = 0;
  Duration _lastFrame = Duration.zero;
  double _dist = 0, _distVel = 0;
  double _panX = 0, _panXVel = 0;
  double _panY = 0, _panYVel = 0;
  double _gaze = 0, _gazeVel = 0;
  int? _lastPosMs;
  bool _reanchoredBySeek = false;
  Size _stageSize = const Size(1280, 720);
  bool _hasStageSize = false;
  final _glowAlpha = <int, ValueNotifier<double>>{};
  final _planeAlpha = <int, _OrbitAlphaRef>{};
  static final _blurFilters = <int, ImageFilter>{};

  _OrbitAlphaRef _planeAlphaFor(int stopIndex) =>
      _planeAlpha.putIfAbsent(stopIndex, _OrbitAlphaRef.new);

  static ImageFilter _cachedBlur(double sigma) {
    final bucket = (sigma / .32).round().clamp(1, 16);
    return _blurFilters.putIfAbsent(bucket, () {
      final s = bucket * .32;
      return ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.decal);
    });
  }

  double _glowValueFor(int stopIndex) {
    final depth = stopIndex - distance;
    final enter = Curves.easeInOutSine.transform(
      ((1.12 - depth) / .73).clamp(0.0, 1.0),
    );
    final leave = Curves.easeInOutSine.transform(
      ((depth + _OrbitFrame.fadeEnd) / .16).clamp(0.0, 1.0),
    );
    return enter * leave;
  }

  ValueNotifier<double> _glowNotifierFor(int stopIndex) => _glowAlpha
      .putIfAbsent(stopIndex, () => ValueNotifier<double>(_glowValueFor(stopIndex)));

  void _syncGlowNotifiers() {
    for (final entry in _glowAlpha.entries) {
      final next = _glowValueFor(entry.key);
      final cur = entry.value.value;
      if ((next == 0.0 && cur != 0.0) ||
          (next == 1.0 && cur != 1.0) ||
          (next - cur).abs() >= .004) {
        entry.value.value = next;
      }
    }
  }

  void _pruneGlowNotifiers() {
    final minKeep = math.max(0, goal - 2);
    final maxKeep = goal + 4;
    final stale = [
      for (final key in _glowAlpha.keys)
        if (key < minKeep || key > maxKeep) key,
    ];
    for (final key in stale) {
      _glowAlpha.remove(key)?.dispose();
      _planeAlpha.remove(key);
    }
  }

  double get distance => _dist;

  static const _cruise = .200;
  static const _lead = .048;
  static const _tail = .28;

  static (double, double) _stepSpring(
    double x,
    double v,
    double target,
    double omega,
    double dt,
  ) {
    final diff = x - target;
    final exp = math.exp(-omega * dt);
    final nextX = target + (diff + (v + omega * diff) * dt) * exp;
    final nextV = (v - omega * (v + omega * diff) * dt) * exp;
    return (nextX, nextV);
  }

  double _approachFor(int stopIndex, int nowMs) {
    final s = route.stops[stopIndex];
    final t = ((nowMs - s.startMs) / math.max(1, s.span)).clamp(0.0, 1.0);
    // Keep advancing steadily through the entire phrase and ease into the
    // upcoming turn during the final 28% so velocity never stalls.
    final lead = ((t - (1 - _tail)) / _tail).clamp(0.0, 1.0);
    return -.145 + _cruise * t + _lead * lead * lead;
  }

  double _readProgressFor(int nowMs) {
    if (widget.intro) return 0;
    final row = widget.lines[widget.index];
    if (stop.first == stop.last && row.words.isNotEmpty) {
      final words = row.words;
      if (nowMs <= words.first.startMs) return 0;
      var total = 0.0;
      var covered = 0.0;
      for (final word in words) {
        var weight = 0.0;
        for (final rune in word.text.runes) {
          weight += rune > 0x7f ? 1.0 : .56;
        }
        weight = math.max(.25, weight);
        total += weight;
        final dur = word.durationMs > 0 ? word.durationMs : 120;
        if (nowMs >= word.startMs + dur) {
          covered += weight;
        } else if (nowMs > word.startMs) {
          covered += weight * ((nowMs - word.startMs) / dur).clamp(0.0, 1.0);
        }
      }
      return total <= 0 ? 0 : (covered / total).clamp(0.0, 1.0);
    }
    final u = ((nowMs - stop.startMs) / math.max(1, stop.span * .90)).clamp(
      0.0,
      1.0,
    );
    return .5 - .5 * math.cos(math.pi * u);
  }

  ({double x, double y}) _panTargetFor(int nowMs) {
    final p = _readProgressFor(nowMs);
    final range = stop.panRangeFor(_stageSize);
    return (
      x: range.startX + (range.endX - range.startX) * p,
      y: range.startY + (range.endY - range.startY) * p,
    );
  }

  double _gazeTargetFor(int nowMs) {
    final p = _readProgressFor(nowMs);
    return stop.gazeSweep * (-.55 + 1.55 * p);
  }

  bool _isInterlude(int nowMs) {
    if (widget.intro) return true;
    final row = widget.lines[widget.index];
    if (stop.first == stop.last && row.words.isNotEmpty) {
      final firstStart = row.words.first.startMs;
      if (nowMs + 420 < firstStart) return true;
      final lastWord = row.words.last;
      final lastEnd =
          lastWord.startMs +
          (lastWord.durationMs > 0 ? lastWord.durationMs : 120);
      return nowMs >= lastEnd + 420;
    }
    return stop.span >= 6000 && nowMs >= stop.startMs + 4200;
  }

  void _attachPhase(ValueListenable<double> phase) {
    if (identical(_attachedPhase, phase)) return;
    _attachedPhase?.removeListener(_onPhaseTick);
    _attachedPhase = phase;
    phase.addListener(_onPhaseTick);
  }

  void _onPhaseTick() {
    if (_idleBlend.value > 0 && !widget.calm) {
      _frameTick.value++;
    }
  }

  void _syncIdleSway({bool snapZero = false}) {
    if (snapZero || widget.calm) {
      _idleBlend.stop();
      _idleBlend.value = 0;
      _phaseOrigin = _lastPhase;
      return;
    }
    final nowMs = widget.studio.lyricTimeline.value.position.inMilliseconds;
    final hasTrack = widget.studio.current != null;
    final shouldIdle =
        hasTrack &&
        ((!playing && !_ticker.isActive) ||
            widget.intro ||
            _isInterlude(nowMs));
    if (shouldIdle) {
      if (_idleBlend.value == 0 && _idleBlend.status != AnimationStatus.forward) {
        _phaseOrigin = _lastPhase;
      }
      if (_idleBlend.status != AnimationStatus.forward && _idleBlend.value < 1) {
        _idleBlend.forward();
      }
    } else if (_idleBlend.value > 0 &&
        _idleBlend.status != AnimationStatus.reverse) {
      _idleBlend.reverse();
    }
  }

  ({double x, double y, double yaw}) _idleSway(double phaseValue) {
    _lastPhase = phaseValue;
    final raw = _idleBlend.value;
    if (raw <= 0 || widget.calm) return (x: 0, y: 0, yaw: 0);
    final b = const Interval(.22, 1.0, curve: Curves.easeInOutSine).transform(raw);
    if (b <= 0) return (x: 0, y: 0, yaw: 0);
    final a = (phaseValue - _phaseOrigin) * math.pi * 2;
    return (
      x: b * (.018 * math.sin(a * 2) + .007 * math.sin(a * 3)),
      y: b * (.010 * math.sin(a * 2 + .8)),
      yaw: b * (.016 * math.sin(a * 2)),
    );
  }

  void _reanchor(int nowMs) {
    _ticker.stop();
    _lastFrame = Duration.zero;
    _dist = goal + _approachFor(goal, nowMs);
    final panGoal = _panTargetFor(nowMs);
    _panX = panGoal.x;
    _panY = panGoal.y;
    _gaze = _gazeTargetFor(nowMs);
    _distVel = _panXVel = _panYVel = _gazeVel = 0;
    _lastPosMs = nowMs;
    _syncGlowNotifiers();
    _syncIdleSway(snapZero: true);
    _syncIdleSway();
  }

  void _ensureTicking() {
    if (widget.calm || _ticker.isActive) return;
    _lastFrame = Duration.zero;
    _ticker.start();
    _syncIdleSway();
  }

  bool _needsMotion(int nowMs) {
    final distGoal = goal + _approachFor(goal, nowMs);
    final panGoal = _panTargetFor(nowMs);
    final gazeGoal = _gazeTargetFor(nowMs);
    return (distGoal - _dist) > 6e-3 ||
        _distVel.abs() > 2.5e-2 ||
        (panGoal.x - _panX).abs() > 2.5e-3 ||
        _panXVel.abs() > 1e-2 ||
        (panGoal.y - _panY).abs() > 2.5e-3 ||
        _panYVel.abs() > 1e-2 ||
        (gazeGoal - _gaze).abs() > 1.8e-3 ||
        _gazeVel.abs() > 8e-3;
  }

  void _onClock() {
    final nowMs = widget.studio.lyricTimeline.value.position.inMilliseconds;
    final prevMs = _lastPosMs;
    _lastPosMs = nowMs;
    if (widget.calm) return;
    if (prevMs != null && (nowMs < prevMs - 120 || nowMs - prevMs > 3200)) {
      _reanchoredBySeek = true;
      _reanchor(nowMs);
      _frameTick.value++;
      return;
    }
    _reanchoredBySeek = false;
    if (!widget.studio.playing) return;
    _syncIdleSway();
    if (_needsMotion(nowMs)) _ensureTicking();
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastFrame).inMicroseconds / 1e6).clamp(0.0, .5);
    _lastFrame = elapsed;
    if (dt <= 0) return;

    final nowMs = widget.studio.lyricTimeline.value.position.inMilliseconds;
    final distGoal = goal + _approachFor(goal, nowMs);
    final panGoal = _panTargetFor(nowMs);
    final gazeGoal = _gazeTargetFor(nowMs);
    final speed = widget.studio.effectiveSpeed;
    final sec = (stop.span / 1000.0 / speed).clamp(.55, 4.2);

    // Slower, weightier critically damped glide during playback; prompt settle
    // when scrubbing between stops while paused.
    final omegaDist = playing
        ? (4.75 / math.pow(sec, .32)).clamp(3.55, 5.8) * speed
        : 7.8;
    final omegaPan = playing
        ? (4.05 / math.pow(sec, .26)).clamp(3.25, 5.0) * speed
        : 7.2;

    if (distGoal > _dist) {
      final gap = distGoal - _dist;
      // Raising omega to at least v/gap guarantees zero overshoot and strictly
      // monotonic forward approach across abrupt tempo changes.
      final wEff = math.max(omegaDist, _distVel / math.max(1e-4, gap));
      final (nextDist, nextVel) = _stepSpring(
        _dist,
        _distVel,
        distGoal,
        wEff,
        dt,
      );
      _dist = math.min(distGoal, math.max(_dist, nextDist));
      _distVel = nextVel < 0 ? 0 : nextVel;
    } else {
      _distVel = 0;
    }

    final (nextPanX, nextPanXVel) = _stepSpring(
      _panX,
      _panXVel,
      panGoal.x,
      omegaPan,
      dt,
    );
    _panX = nextPanX;
    _panXVel = nextPanXVel;

    final (nextPanY, nextPanYVel) = _stepSpring(
      _panY,
      _panYVel,
      panGoal.y,
      omegaPan,
      dt,
    );
    _panY = nextPanY;
    _panYVel = nextPanYVel;

    final (nextGaze, nextGazeVel) = _stepSpring(
      _gaze,
      _gazeVel,
      gazeGoal,
      omegaPan,
      dt,
    );
    _gaze = nextGaze;
    _gazeVel = nextGazeVel;

    final distSettled =
        (distGoal - _dist) <= 6e-3 && _distVel.abs() <= 2.5e-2;
    final panXSettled =
        (panGoal.x - _panX).abs() <= 2.5e-3 && _panXVel.abs() <= 1e-2;
    final panYSettled =
        (panGoal.y - _panY).abs() <= 2.5e-3 && _panYVel.abs() <= 1e-2;
    final gazeSettled =
        (gazeGoal - _gaze).abs() <= 1.8e-3 && _gazeVel.abs() <= 8e-3;

    if (distSettled && panXSettled && panYSettled && gazeSettled) {
      if (distGoal > _dist) _dist = distGoal;
      _panX = panGoal.x;
      _panY = panGoal.y;
      _gaze = gazeGoal;
      _distVel = _panXVel = _panYVel = _gazeVel = 0;
      _ticker.stop();
      _syncIdleSway();
    }
    _syncGlowNotifiers();
    _frameTick.value++;
  }

  @override
  void initState() {
    super.initState();
    playing = widget.studio.playing;
    goal = route.stopFor[widget.index];
    _reanchor(widget.studio.lyricTimeline.value.position.inMilliseconds);
    widget.studio.lyricTimeline.addListener(_onClock);
  }

  @override
  void didUpdateWidget(_FlyingLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedStudio = widget.studio != oldWidget.studio;
    if (changedStudio) {
      oldWidget.studio.lyricTimeline.removeListener(_onClock);
      widget.studio.lyricTimeline.addListener(_onClock);
    }
    final wasPlaying = playing;
    playing = widget.studio.playing;
    final changedLines = oldWidget.lines != widget.lines;
    if (changedLines) route = _OrbitRoute(widget.lines);
    final next = route.stopFor[widget.index];
    final nowMs = widget.studio.lyricTimeline.value.position.inMilliseconds;
    final prevMs = _lastPosMs;
    _lastPosMs = nowMs;

    // The word clock can cross any number of cues inside one stop.
    // Do not interrupt the camera spring at these boundaries.
    if (!changedStudio &&
        !changedLines &&
        goal == next &&
        oldWidget.calm == widget.calm) {
      if (wasPlaying && !playing) {
        _ticker.stop();
        _syncIdleSway();
      } else if (!wasPlaying && playing) {
        _syncIdleSway();
        if (_needsMotion(nowMs)) _ensureTicking();
      } else if (oldWidget.intro != widget.intro) {
        _syncIdleSway();
        if (playing && _needsMotion(nowMs)) _ensureTicking();
      }
      return;
    }
    final previousGoal = goal;
    goal = next;
    _pruneGlowNotifiers();
    final wasSeek = _reanchoredBySeek;
    _reanchoredBySeek = false;
    final jumped =
        wasSeek ||
        (prevMs != null && (nowMs < prevMs - 120 || nowMs - prevMs > 3200));
    if (changedStudio ||
        changedLines ||
        widget.calm ||
        oldWidget.calm ||
        jumped ||
        goal != previousGoal + 1 ||
        goal - _dist > 1.9) {
      // Re-anchor seeks, including a one-line rewind, without flying backwards.
      _reanchor(nowMs);
      return;
    }
    // Preserve exact world position and velocity across normal forward steps.
    _ensureTicking();
  }

  @override
  void dispose() {
    widget.studio.lyricTimeline.removeListener(_onClock);
    _attachedPhase?.removeListener(_onPhaseTick);
    _attachedPhase = null;
    _ticker.dispose();
    _idleBlend.dispose();
    _frameTick.dispose();
    for (final notifier in _glowAlpha.values) {
      notifier.dispose();
    }
    _glowAlpha.clear();
    _planeAlpha.clear();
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
          fontFamily: Appearance.activeFont ?? systemFace,
          fontFamilyFallback: [systemFace, ...systemFallback],
        );
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        if (!_hasStageSize) {
          _stageSize = size;
          _hasStageSize = true;
          final nowMs =
              widget.studio.lyricTimeline.value.position.inMilliseconds;
          final panGoal = _panTargetFor(nowMs);
          _panX = panGoal.x;
          _panY = panGoal.y;
          _gaze = _gazeTargetFor(nowMs);
        } else if (_stageSize != size) {
          _stageSize = size;
        }
        final w = size.width;
        final index = widget.index;
        final labelSize = _OrbitFrame.labelBounds(size);
        Widget phrase(
          int i, {
          bool cue = false,
          bool run = false,
          bool emissive = false,
        }) {
          final current = i == index;
          final live = current && !widget.intro;
          final row = widget.lines[i];
          if (emissive) {
            if (!glow || cue || widget.intro) {
              return ExcludeSemantics(
                child: RichText(
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.center,
                  textScaler: MediaQuery.textScalerOf(context),
                  text: TextSpan(
                    text: row.text,
                    style: font.copyWith(color: clear),
                  ),
                ),
              );
            }
            final stopIdx = route.stopFor[i];
            return _OrbitLight(
              row.text,
              font,
              opacity: _glowNotifierFor(stopIdx),
              planeAlpha: _planeAlphaFor(stopIdx),
              tick: _frameTick,
            );
          }
          final base = font.copyWith(
            color: cue
                ? c.lyricInk.withValues(alpha: .84)
                : (run && i > index) || (current && widget.intro)
                ? c.ink.withValues(alpha: .62)
                : c.ink,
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
              !cue &&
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
              span: span.clamp(run ? 100 : 500, 7500),
              child: text,
            );
          }
          // A short preceding line occupies the space above this lyric.
          // Leave it clear of flying echoes while retaining the timed accent.
          if (live &&
              !cue &&
              stop.first == stop.last &&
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
          return ExcludeSemantics(
            excluding: !current,
            child: DefaultTextStyle(style: base, child: text),
          );
        }

        Widget fitted(Widget child) =>
            FittedBox(fit: BoxFit.contain, child: child);
        ({Widget text, Widget? glow, List<Widget> glowMarkers}) caption(
          int position,
        ) {
          final group = route.stops[position];
          final first = group.first, last = group.last;
          final single = first == last;
          // Keep singer cues in the shot even if no sample lands on the
          // cue. For rapid sung exchanges give both rows equal weight.
          final cue =
              last == first + 1 &&
              (widget.lines[last].time! - widget.lines[first].time!)
                      .inMilliseconds <=
                  340 &&
              group.span >= 1100 &&
              widget.lines[first].text.characters.length <= 12;
          final glowMarkers = <Widget>[
            if (glow && !widget.intro)
              for (var i = first; i <= last; i++)
                if (!(cue && i == first))
                  ValueListenableBuilder<double>(
                    valueListenable: _glowNotifierFor(position),
                    builder: (_, opacity, _) => Opacity(
                      key: ValueKey(('orbit-glow', i)),
                      opacity: opacity,
                      child: const SizedBox.shrink(),
                    ),
                  ),
          ];
          final split = (first + last + 1) ~/ 2;
          Widget row(int begin, int end, {required bool emissive}) => fitted(
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 36,
              children: [
                for (var i = begin; i < end; i++)
                  phrase(
                    i,
                    cue: cue && i == first,
                    run: !cue,
                    emissive: emissive,
                  ),
              ],
            ),
          );
          final stopBox = group.boxSize(size);
          ({Widget text, Widget? glow}) styledSingle() {
            if (group.layout == _OrbitLayout.singleWide ||
                group.parts.isEmpty) {
              return (
                text: fitted(phrase(last)),
                glow: glow && !widget.intro
                    ? fitted(phrase(last, emissive: true))
                    : null,
              );
            }
            final current = last == index;
            final live = current && !widget.intro;
            final row = widget.lines[last];
            final baseColor = (current && widget.intro)
                ? c.ink.withValues(alpha: .62)
                : c.ink;
            final baseStyle = font.copyWith(color: baseColor);
            final verticalFont = baseStyle.copyWith(height: 1.08);
            final heroFont = baseStyle.copyWith(fontWeight: FontWeight.w700);
            final companionFont = baseStyle.copyWith(
              color: baseColor.withValues(alpha: .84),
            );
            final parts = group.parts;

            Widget renderPart(
              LyricLine part, {
              required bool emissive,
              required TextAlign align,
              TextStyle? styleOverride,
            }) {
              final partStyle = styleOverride ?? baseStyle;
              if (emissive) {
                return _OrbitLight(
                  part.text,
                  partStyle,
                  align: align,
                  opacity: _glowNotifierFor(position),
                  planeAlpha: _planeAlphaFor(position),
                  tick: _frameTick,
                );
              }
              final Widget content = live
                  ? _TimedWords(
                      line: part,
                      studio: widget.studio,
                      align: align,
                      spotlight: true,
                      orbit: true,
                    )
                  : Text(part.text, textAlign: align);
              return DefaultTextStyle(style: partStyle, child: content);
            }

            Widget layoutBody({required bool emissive}) {
              switch (group.layout) {
                case _OrbitLayout.singleWide:
                  return fitted(
                    renderPart(
                      parts.first,
                      emissive: emissive,
                      align: TextAlign.center,
                    ),
                  );
                case _OrbitLayout.stackedTwo:
                  final inset = stopBox.width * (.08 + .05 * group.variation);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 47,
                        child: Padding(
                          padding: EdgeInsets.only(right: inset),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: fitted(
                              renderPart(
                                parts[0],
                                emissive: emissive,
                                align: TextAlign.left,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(flex: 6),
                      Expanded(
                        flex: 47,
                        child: Padding(
                          padding: EdgeInsets.only(left: inset),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: fitted(
                              renderPart(
                                parts[1],
                                emissive: emissive,
                                align: TextAlign.right,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                case _OrbitLayout.contrastDuo:
                  final heroBottom = group.heroBottom;
                  final inset = stopBox.width * .07;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: heroBottom ? 36 : 59,
                        child: Padding(
                          padding: EdgeInsets.only(right: inset),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: fitted(
                              renderPart(
                                parts[0],
                                emissive: emissive,
                                align: TextAlign.left,
                                styleOverride: heroBottom
                                    ? companionFont
                                    : heroFont,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(flex: 5),
                      Expanded(
                        flex: heroBottom ? 59 : 36,
                        child: Padding(
                          padding: EdgeInsets.only(left: inset),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: fitted(
                              renderPart(
                                parts[1],
                                emissive: emissive,
                                align: TextAlign.right,
                                styleOverride: heroBottom
                                    ? heroFont
                                    : companionFont,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                case _OrbitLayout.steppedCascade:
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 31,
                        child: Padding(
                          padding: EdgeInsets.only(right: stopBox.width * .19),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: fitted(
                              renderPart(
                                parts[0],
                                emissive: emissive,
                                align: TextAlign.left,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(flex: 4),
                      Expanded(
                        flex: 30,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: stopBox.width * .09,
                          ),
                          child: Align(
                            alignment: Alignment.center,
                            child: fitted(
                              renderPart(
                                parts[1],
                                emissive: emissive,
                                align: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(flex: 4),
                      Expanded(
                        flex: 31,
                        child: Padding(
                          padding: EdgeInsets.only(left: stopBox.width * .19),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: fitted(
                              renderPart(
                                parts[2],
                                emissive: emissive,
                                align: TextAlign.right,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                case _OrbitLayout.verticalFlow:
                  if (parts.length == 1) {
                    return Center(
                      child: fitted(
                        renderPart(
                          parts[0],
                          emissive: emissive,
                          align: TextAlign.center,
                          styleOverride: verticalFont,
                        ),
                      ),
                    );
                  }
                  final stagger = stopBox.height * .12;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 45,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: stagger),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: fitted(
                              renderPart(
                                parts[0],
                                emissive: emissive,
                                align: TextAlign.center,
                                styleOverride: verticalFont,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: stopBox.width * .10,
                        child: emissive
                            ? null
                            : Center(
                                child: Container(
                                  width: 1.5,
                                  height: stopBox.height * .34,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(1),
                                    color: c.ink.withValues(alpha: .18),
                                  ),
                                ),
                              ),
                      ),
                      Expanded(
                        flex: 45,
                        child: Padding(
                          padding: EdgeInsets.only(top: stagger),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: fitted(
                              renderPart(
                                parts[1],
                                emissive: emissive,
                                align: TextAlign.center,
                                styleOverride: verticalFont,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
              }
            }

            Widget body = layoutBody(emissive: false);
            if (live &&
                row.words.isEmpty &&
                !widget.calm &&
                (settings?.orbitSweep ?? true)) {
              final span = last + 1 < widget.lines.length
                  ? (widget.lines[last + 1].time! - row.time!).inMilliseconds
                  : 4200;
              body = _LineSheen(
                clock: widget.studio.lyricTimeline,
                start: row.time!.inMilliseconds,
                span: span.clamp(500, 7500),
                vertical: group.isVertical,
                diagonal: !group.isVertical,
                child: body,
              );
            }
            final Widget? glowBody = glow && !widget.intro
                ? layoutBody(emissive: true)
                : null;
            return (
              text: ExcludeSemantics(
                excluding: !current,
                child: DefaultTextStyle(style: baseStyle, child: body),
              ),
              glow: glowBody,
            );
          }

          Widget wrapBox(Widget child, {Key? boxKey}) => SizedBox(
            width: math.min(size.width, stopBox.width),
            height: math.min(size.height, stopBox.height),
            child: OverflowBox(
              minWidth: stopBox.width,
              maxWidth: stopBox.width,
              minHeight: stopBox.height,
              maxHeight: stopBox.height,
              child: SizedBox.fromSize(
                key: boxKey,
                size: stopBox,
                child: child,
              ),
            ),
          );

          if (single) {
            final built = styledSingle();
            return (
              text: wrapBox(built.text, boxKey: ValueKey(('orbit-box', last))),
              glow: built.glow == null ? null : wrapBox(built.glow!),
              glowMarkers: glowMarkers,
            );
          }

          Widget multiColumn({required bool emissive}) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: cue ? 30 : 48,
                child: row(first, split, emissive: emissive),
              ),
              const Spacer(flex: 4),
              Expanded(
                flex: cue ? 66 : 48,
                child: row(split, last + 1, emissive: emissive),
              ),
            ],
          );

          return (
            text: wrapBox(
              multiColumn(emissive: false),
              boxKey: ValueKey(('orbit-box', last)),
            ),
            glow: glow && !widget.intro
                ? wrapBox(multiColumn(emissive: true))
                : null,
            glowMarkers: glowMarkers,
          );
        }

        if (widget.calm) {
          return Center(
            child: SizedBox.fromSize(
              size: labelSize,
              child: fitted(phrase(index)),
            ),
          );
        }
        final first = math.max(0, _dist.floor());
        final last = math.min(route.stops.length - 1, goal + 3);
        final captions = {for (int i = last; i >= first; i--) i: caption(i)};
        return IgnorePointer(
          child: AmbientMotion(
            enabled: !widget.calm,
            period: const Duration(seconds: 26),
            builder: (_, phase) {
              _attachPhase(phase);
              final planeListenable = Listenable.merge([
                _frameTick,
                _idleBlend,
              ]);
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Keep the 3D starfield and floating point clouds in their
                  // own RepaintBoundary driven directly by CustomPainter.repaint
                  // so ambient phase ticks keep background motion alive even
                  // while paused without rebuilding lyric plane widgets during
                  // active playback.
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('orbit-mesh'),
                        painter: _OrbitMesh(
                          dark: c.dark,
                          tint: c.lyricInk,
                          repaint: Listenable.merge([
                            _frameTick,
                            _idleBlend,
                            phase,
                          ]),
                          frameBuilder: (paintSize) {
                            final sway = _idleSway(phase.value);
                            return _OrbitFrame(
                              route,
                              paintSize,
                              distance,
                              phase.value * math.pi * 2,
                              panX: _panX + sway.x,
                              panY: _panY + sway.y,
                              gaze: _gaze + sway.yaw,
                            );
                          },
                        ),
                        willChange: true,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: planeListenable,
                      builder: (_, _) {
                        final sway = _idleSway(phase.value);
                        final frame = _OrbitFrame(
                          route,
                          size,
                          distance,
                          0,
                          panX: _panX + sway.x,
                          panY: _panY + sway.y,
                          gaze: _gaze + sway.yaw,
                        );
                        final planes = <Widget>[];
                        for (final entry in captions.entries) {
                          final i = entry.key;
                          final line = route.stops[i].last;
                          final (matrix, alpha) = frame.plane(i);
                          if (alpha < .005) continue;
                          final depth = i - distance;
                          final sigma =
                              ((depth - .14) * 1.14).clamp(0.0, 3.2) *
                              (w / 1240).clamp(.42, 1.6);
                          final blurActive = sigma > .055;
                          final clampedAlpha = alpha >= .995 ? 1.0 : alpha;
                          // Keep a permanent RepaintBoundary around each plane's
                          // text + ImageFiltered layer (never toggling it on goal
                          // transitions) and mount the animated glow halo as an
                          // external sibling so 60/120fps glow alpha fades NEVER
                          // invalidate distant Gaussian blur caches.
                          final Widget textPlane = RepaintBoundary(
                            key: ValueKey(('orbit-blur-cache', line)),
                            child: !blur
                                ? entry.value.text
                                : ImageFiltered(
                                    key: ValueKey(('orbit-blur', line)),
                                    enabled: blurActive,
                                    imageFilter: blurActive
                                        ? _cachedBlur(sigma)
                                        : _cachedBlur(.32),
                                    child: entry.value.text,
                                  ),
                          );
                          planes.addAll(entry.value.glowMarkers);
                          final glowPlane = entry.value.glow;
                          final glowVal = glowPlane == null
                              ? 0.0
                              : _glowValueFor(i);
                          _planeAlphaFor(i).value = clampedAlpha;
                          // Render the pre-baked emissive bloom as a separate
                          // sibling Transform ONLY while glowing (>0.004) so
                          // Opacity(clampedAlpha) wraps a single RepaintBoundary
                          // child and never allocates a full-plane Stack FBO.
                          if (glowPlane != null && glowVal > .004) {
                            planes.add(
                              Transform(
                                key: ValueKey(('orbit-glow-plane', line)),
                                alignment: Alignment.center,
                                transform: matrix,
                                child: glowPlane,
                              ),
                            );
                          }
                          planes.add(
                            Transform(
                              key: ValueKey(('orbit-plane', line)),
                              alignment: Alignment.center,
                              transform: matrix,
                              child: Opacity(
                                opacity: clampedAlpha,
                                child: textPlane,
                              ),
                            ),
                          );
                        }
                        return Stack(
                          alignment: Alignment.center,
                          children: planes,
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _OrbitAlphaRef {
  double value = 1.0;
}

/// Asynchronously pre-bake the soft 3-layer emissive bloom into a compact GPU
/// texture once per lyric line (zero UI-thread stall on line switch).
/// _OrbitLightPainter applies opacity directly through Paint.color so bloom
/// handoffs composite as a single textured quad with zero OpacityLayer FBOs.
class _OrbitLight extends StatefulWidget {
  const _OrbitLight(
    this.text,
    this.font, {
    this.align = TextAlign.center,
    required this.opacity,
    required this.planeAlpha,
    required this.tick,
  });
  final String text;
  final TextStyle font;
  final TextAlign align;
  final ValueListenable<double> opacity;
  final _OrbitAlphaRef planeAlpha;
  final Listenable tick;

  @override
  State<_OrbitLight> createState() => _OrbitLightState();
}

class _OrbitLightState extends State<_OrbitLight> {
  // >= 3.9x blur sigma (blurRadius 42 -> sigma ~24.75) so the Gaussian tail
  // decays strictly below 1/255 before reaching the texture border.
  static const double _pad = 96.0;
  static const double _maxEdge = 512.0;

  ui.Image? _baked;
  Size _logicalSize = Size.zero;
  double _scale = .42;
  int _bakeGen = 0;
  bool _disposed = false;
  final _imageReady = ValueNotifier<int>(0);
  late Listenable _repaint = Listenable.merge([
    widget.opacity,
    _imageReady,
    widget.tick,
  ]);
  String? _keyText;
  TextStyle? _keyFont;
  TextAlign? _keyAlign;
  TextDirection? _keyDir;
  TextScaler? _keyScaler;
  Color? _keyBloom;
  Color? _keyCore;
  bool? _keyDark;

  @override
  void didUpdateWidget(_OrbitLight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.opacity != widget.opacity || oldWidget.tick != widget.tick) {
      _repaint = Listenable.merge([widget.opacity, _imageReady, widget.tick]);
    }
  }

  void _bake(
    BuildContext context,
    Color bloom,
    Color core,
    bool dark,
  ) {
    final dir = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    if (_keyText == widget.text &&
        _keyFont == widget.font &&
        _keyAlign == widget.align &&
        _keyDir == dir &&
        _keyScaler == scaler &&
        _keyBloom == bloom &&
        _keyCore == core &&
        _keyDark == dark) {
      return;
    }
    final gen = ++_bakeGen;
    _baked?.dispose();
    _baked = null;
    _keyText = widget.text;
    _keyFont = widget.font;
    _keyAlign = widget.align;
    _keyDir = dir;
    _keyScaler = scaler;
    _keyBloom = bloom;
    _keyCore = core;
    _keyDark = dark;

    final painter = TextPainter(
      text: TextSpan(
        text: widget.text,
        style: widget.font.copyWith(
          color: clear,
          shadows: [
            Shadow(
              color: bloom.withValues(alpha: dark ? .36 : .21),
              blurRadius: 42,
            ),
            Shadow(
              color: core.withValues(alpha: dark ? .22 : .48),
              blurRadius: 16,
            ),
            Shadow(
              color: core.withValues(alpha: dark ? .28 : .67),
              blurRadius: 5,
            ),
          ],
        ),
      ),
      textAlign: widget.align,
      textDirection: dir,
      textScaler: scaler,
    )..layout();

    _logicalSize = painter.size;
    final totalW = _logicalSize.width + _pad * 2;
    final totalH = _logicalSize.height + _pad * 2;
    final maxDim = math.max(totalW, totalH);
    // Low-frequency Gaussian bloom halo looks indistinguishable at <= 0.42x
    // (<= 512px) with hardware bilinear filtering while cutting bake & blend
    // bandwidth by >3x.
    _scale = maxDim > 0 ? math.min(.42, _maxEdge / maxDim) : .42;
    final pxW = (totalW * _scale).ceil().clamp(1, _maxEdge.toInt());
    final pxH = (totalH * _scale).ceil().clamp(1, _maxEdge.toInt());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, pxW.toDouble(), pxH.toDouble()),
    );
    canvas.scale(_scale, _scale);
    canvas.translate(_pad, _pad);
    painter.paint(canvas, Offset.zero);
    final picture = recorder.endRecording();
    painter.dispose();
    picture.toImage(pxW, pxH).then((image) {
      picture.dispose();
      if (_disposed || gen != _bakeGen) {
        image.dispose();
        return;
      }
      _baked?.dispose();
      _baked = image;
      _imageReady.value++;
    }, onError: (Object _, StackTrace _) {
      picture.dispose();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _bakeGen++;
    _baked?.dispose();
    _baked = null;
    _imageReady.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final core = Color.lerp(white, c.accent, c.dark ? .16 : .04)!;
    final bloom = Color.lerp(c.accent, white, c.dark ? .32 : .56)!;
    _bake(context, bloom, core, c.dark);
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: _logicalSize,
        child: CustomPaint(
          painter: _OrbitLightPainter(
            image: () => _baked,
            pad: _pad,
            scale: _scale,
            opacity: widget.opacity,
            planeAlpha: widget.planeAlpha,
            repaint: _repaint,
          ),
        ),
      ),
    );
  }
}

class _OrbitLightPainter extends CustomPainter {
  const _OrbitLightPainter({
    required this.image,
    required this.pad,
    required this.scale,
    required this.opacity,
    required this.planeAlpha,
    required Listenable repaint,
  }) : super(repaint: repaint);
  static final _paint = Paint()..filterQuality = FilterQuality.low;

  final ui.Image? Function() image;
  final double pad;
  final double scale;
  final ValueListenable<double> opacity;
  final _OrbitAlphaRef planeAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final img = image();
    if (img == null || size.isEmpty) return;
    final a = (opacity.value * planeAlpha.value).clamp(0.0, 1.0);
    if (a <= .004) return;
    _paint.color = Color.fromRGBO(255, 255, 255, a);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(
        -pad,
        -pad,
        img.width / scale,
        img.height / scale,
      ),
      _paint,
    );
  }

  @override
  bool shouldRepaint(_OrbitLightPainter old) =>
      old.scale != scale ||
      old.pad != pad ||
      old.opacity != opacity ||
      old.planeAlpha != planeAlpha;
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
  static final _latinWord = RegExp(r"[A-Za-z0-9]+(?:['’\-][A-Za-z0-9]+)*");

  @override
  Widget build(BuildContext context) {
    final seed = _phraseSeed(line);
    // On English/Latin-dominant lines, echo the complete timed word instead of
    // popping only its initial letter; keep single-grapheme echoes for CJK and
    // mixed-script phrases so characters burst cleanly per syllable.
    final wholeWordEcho = _cjkRatioOf(line.text) < .25;
    final candidates = <({int offset, String glyph, int onset})>[];
    var offset = 0;
    for (final word in line.words) {
      if (!line.text.startsWith(word.text, offset)) return child;
      // Several code points (or even multiple words) can share one onset.
      // Keep a single complete grapheme (or full English word) at its original
      // UTF-16 position.
      if ((candidates.isEmpty || candidates.last.onset != word.startMs) &&
          (endMs == null || endMs! - word.startMs >= 140)) {
        final latin = wholeWordEcho ? _latinWord.firstMatch(word.text) : null;
        if (latin != null) {
          candidates.add((
            offset: offset + latin.start,
            glyph: latin[0]!,
            onset: word.startMs,
          ));
        } else {
          var at = offset;
          for (final glyph in word.text.characters) {
            if (_letter.hasMatch(glyph)) {
              candidates.add((offset: at, glyph: glyph, onset: word.startMs));
              break;
            }
            at += glyph.length;
          }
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
      var rect = boxes.first.toRect();
      for (var b = 1; b < boxes.length; b++) {
        rect = rect.expandToInclude(boxes[b].toRect());
      }
      final spanFactor = (height / math.max(height, rect.width * .65)).clamp(
        .48,
        1.0,
      );
      final twist =
          ((seed + j).isOdd ? -1 : 1) *
          (.134 + ((seed >> 5) + 37 * j) % 91 * .0028) *
          spanFactor;
      final driftSpan = math.min(rect.width, height * 1.45);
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
                final baseColor = style.color ?? white;
                final alpha = (baseColor.a * .68 * attack * fade).clamp(
                  0.0,
                  1.0,
                );
                return Transform.translate(
                  offset: Offset(
                    driftSpan * twist * rise * .53,
                    -height * lift * rise,
                  ),
                  child: Transform.rotate(
                    key: ValueKey(('echo-glyph', hit.offset)),
                    angle: twist * (rise + .18 * math.sin(math.pi * t)),
                    child: Transform.scale(
                      scale: 1 + .13 * math.sin(math.pi * rise) - .23 * rise,
                      child: OverflowBox(
                        maxWidth: double.infinity,
                        child: Text(
                          hit.glyph,
                          style: style.copyWith(
                            color: baseColor.withValues(alpha: alpha),
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const SizedBox.shrink(),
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
    this.vertical = false,
    this.diagonal = false,
  });
  final ValueListenable<Timeline> clock;
  final int start, span;
  final Widget child;
  final bool vertical, diagonal;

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
        final s = -1.16 + t * 2.32;
        final begin = vertical
            ? Alignment(0, s - .68)
            : diagonal
            ? Alignment(s - .62, s * .65 - .52)
            : Alignment(s - .68, 0);
        final end = vertical
            ? Alignment(0, s + .68)
            : diagonal
            ? Alignment(s + .62, s * .65 + .52)
            : Alignment(s + .68, 0);
        return ShaderMask(
          key: const ValueKey('orbit-line-sheen'),
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            begin: begin,
            end: end,
            colors: [c.ink, c.lyricInk, c.ink],
            stops: const [0, .5, 1],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

bool _chatMessageRight(int i) => i % 5 == 1 || i % 5 == 2 || i % 5 == 4;

/// Smoothly dollies and zooms the dialogue camera partway toward the active
/// lyric bubble so the currently playing line fills a noticeably larger area
/// of the screen—without heavy 3D skew or hiding surrounding conversation
/// context. Keeps gentle ambient breathing alive even when paused.
class _DialogueCamera extends StatefulWidget {
  const _DialogueCamera({
    required this.playing,
    required this.calm,
    required this.intro,
    required this.index,
    required this.stageWidth,
    required this.stageHeight,
    required this.builder,
  });
  final bool playing, calm, intro;
  final int index;
  final double stageWidth, stageHeight;
  final Widget Function(ValueListenable<double> phase) builder;

  @override
  State<_DialogueCamera> createState() => _DialogueCameraState();
}

class _DialogueCameraState extends State<_DialogueCamera>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _tick = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  double _x = 0, _vx = 0;
  double _y = 0, _vy = 0;
  double _scale = 1, _vScale = 0;

  ({double x, double y, double scale}) _target() {
    if (widget.calm || widget.intro) {
      return (x: 0, y: 0, scale: 1);
    }
    final right = _chatMessageRight(widget.index);
    final dir = right ? -1.0 : 1.0;
    final narrow = widget.stageWidth < 580;
    // Push in cleanly (scale ~1.16x desktop / ~1.09x mobile) and glide the
    // lens toward the active speaker so the sung lyric occupies a clearly
    // larger portion of the screen while keeping older bubbles visible.
    final shiftX = narrow
        ? math.min(26.0, widget.stageWidth * .068)
        : math.min(130.0, widget.stageWidth * .102);
    final liftY = narrow
        ? math.min(34.0, widget.stageHeight * .055)
        : math.min(58.0, widget.stageHeight * .085);
    final cadence = (widget.index.isOdd ? 1.0 : -1.0) * (narrow ? 3.0 : 5.0);
    return (
      x: dir * shiftX,
      y: -liftY + cadence,
      scale: narrow ? 1.095 : 1.16,
    );
  }

  void _snap() {
    _ticker.stop();
    _last = Duration.zero;
    final t = _target();
    _x = t.x;
    _y = t.y;
    _scale = t.scale;
    _vx = _vy = _vScale = 0;
  }

  void _ensureTicking() {
    if (widget.calm || _ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, .25);
    _last = elapsed;
    if (dt <= 0) return;
    final t = _target();
    const omega = 4.2;
    final (nx, nvx) = _FlyingLineState._stepSpring(_x, _vx, t.x, omega, dt);
    final (ny, nvy) = _FlyingLineState._stepSpring(_y, _vy, t.y, omega, dt);
    final (ns, nvs) = _FlyingLineState._stepSpring(
      _scale,
      _vScale,
      t.scale,
      omega,
      dt,
    );
    _x = nx;
    _vx = nvx;
    _y = ny;
    _vy = nvy;
    _scale = ns;
    _vScale = nvs;
    final settled =
        (_x - t.x).abs() <= .2 &&
        _vx.abs() <= 1.0 &&
        (_y - t.y).abs() <= .2 &&
        _vy.abs() <= 1.0 &&
        (_scale - t.scale).abs() <= 5e-4 &&
        _vScale.abs() <= 2e-3;
    if (settled) {
      _x = t.x;
      _y = t.y;
      _scale = t.scale;
      _vx = _vy = _vScale = 0;
      _ticker.stop();
    }
    _tick.value++;
  }

  @override
  void initState() {
    super.initState();
    _snap();
  }

  @override
  void didUpdateWidget(_DialogueCamera oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.calm ||
        oldWidget.calm ||
        (widget.index - oldWidget.index).abs() > 2) {
      _snap();
      return;
    }
    if (widget.index != oldWidget.index || widget.intro != oldWidget.intro) {
      // Gentle forward-zoom impulse on arrival so each new line pulls focus
      // cleanly without tilting or skewing the conversation.
      _vScale += .12;
      _vy -= 22;
      _ensureTicking();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.stageWidth, h = widget.stageHeight;
    final calm = widget.calm;
    return AmbientMotion(
      enabled: !calm,
      period: const Duration(seconds: 10),
      builder: (_, phase) {
        final dialogue = widget.builder(phase);
        return AnimatedBuilder(
          animation: Listenable.merge([phase, _tick]),
          child: dialogue,
          builder: (_, child) {
            if (calm) {
              return KeyedSubtree(
                key: const ValueKey('chat-camera'),
                child: child!,
              );
            }
            final a = phase.value * math.pi * 2;
            final ax = math.sin(a) * math.min(10.0, w * .011);
            final ay = math.sin(2 * a + .42) * math.min(8.0, h * .010);
            final aTilt = math.sin(a) * (w < 580 ? .0045 : .007);
            final matrix = Matrix4.identity()
              ..translateByDouble(_x + ax, _y + ay, 0, 1)
              ..rotateZ(aTilt)
              ..scaleByDouble(_scale, _scale, 1, 1);
            return Transform(
              key: const ValueKey('chat-camera'),
              alignment: Alignment.center,
              transform: matrix,
              child: child,
            );
          },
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
          final right = _chatMessageRight(i);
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
                      : (.82 - (age - 1) * .085).clamp(.45, .82),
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
