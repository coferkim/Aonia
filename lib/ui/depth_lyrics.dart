part of 'lyric_view.dart';

/// Orientation of the depth lyric plane shared by the depth scenes.
///
/// 「纸面歌词」 is the plain front-facing sheet whose top folds away from the
/// lens. 「3D歌词·右倾」 borrows only the **angle** of a book opened to a wide
/// V: the stage is split down the middle, and each half hinges on that centre
/// line, swinging its outer flank far toward the viewer while its inner flank
/// folds away. Nothing is drawn as a book — no page sheets, no crease, no
/// outline — only the tilted geometry, with the song-info flank on the left
/// and the lyric flank on the right.
enum _DepthPose {
  /// 「纸面歌词」— the plain, front-facing depth plane.
  paper(yaw: 0, tilt: -.60),

  /// 「3D歌词·右倾」— lyrics on the right flank, sleeve on the left flank.
  right(yaw: .62, tilt: 0);

  const _DepthPose({required this.yaw, required this.tilt});
  final double yaw, tilt;

  bool get tilted => yaw != 0;
}

/// 「纸面歌词 / 3D歌词·右倾」——沿纵深轴排布的多行歌词。
///
/// The column of lyric lines lies on a perspective-tilted plane: upcoming
/// lines sit near the lens (large, soft, dim), glide upward into focus while
/// they are sung, then recede toward the far edge while shrinking, blurring
/// and fading away. A very slow sway of the plane and a soft accent pool
/// beneath the focused line keep the type feeling suspended in space. The
/// leaning scenes split the stage into two flanks that meet at the centre
/// fold and each turn a wide angle about it (outer edge close and large,
/// centre edge deep and soft), with the lyrics on one flank and the sleeve /
/// title / artist / album on the other — the angle of an open book, with no
/// book drawn.
class _DepthLyrics extends StatefulWidget {
  const _DepthLyrics({
    required this.studio,
    required this.lines,
    required this.index,
    required this.intro,
    required this.showTranslation,
    this.chromeVisible = true,
    this.pose = _DepthPose.paper,
  });

  final StudioController studio;
  final List<LyricLine> lines;
  final int index;
  final bool intro, showTranslation, chromeVisible;
  final _DepthPose pose;

  @override
  State<_DepthLyrics> createState() => _DepthLyricsState();
}

class _DepthLyricsState extends State<_DepthLyrics>
    with SingleTickerProviderStateMixin {
  /// One upward glide per sung line, in milliseconds.
  static const _glideMillis = 560;

  /// How many line slots stay visible on either side of the focus line on
  /// the plain paper sheet. The leaning flanks compute their own window from
  /// the half stage height.
  static const _window = 5.3;

  /// Peak focus emphasis of the sung line (shared with the slot fit below).
  static const _emphasis = 1.09;

  /// How deep the fold plunges: persp · flankWidth · sin(yaw) equals this,
  /// so the outer flank edge is 1/(1-depth) times closer than the centre.
  static const _bookDepth = .26;

  /// Padded lyric slot centre, in flank widths away from the hinge
  /// ((1 − .10 outer pad − .13 fold pad) / 2 + .13 fold pad = .515).
  static const _slotFromHinge = .515;

  /// Perspective magnification at the lyric slot centre — the optical scale
  /// the flank lyrics are quoted at, so the focused line reads at true size.
  static const _centreMag = 1 / (1 - _bookDepth * _slotFromHinge);

  /// Optical size, line height and row padding of the 「逐行」 scene's rows at
  /// this stage size, mirroring the player's density picks (spacious on wide
  /// landscape screens, landscape on short ones, standard otherwise). The
  /// leaning flanks borrow that same type scale and baseline pitch.
  static (double, double, double) _rowMetrics(double w, double h) {
    final wide = w > h && w >= 650;
    if (wide && h < 410) return (26, 1.3, 10.5);
    if (wide) return (36, 1.36, 16);
    return (28, 1.4, 10);
  }

  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _glideMillis),
    value: 1,
  );
  double _from = 0, _to = 0;

  double get _scroll {
    final t = Curves.easeOutCubic.transform(_glide.value);
    return _from + (_to - _from) * t;
  }

  @override
  void initState() {
    super.initState();
    _from = _to = widget.index.toDouble();
  }

  @override
  void didUpdateWidget(_DepthLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      final target = widget.index.toDouble();
      final jump = (target - _to).abs();
      if (quiet(context) || jump > 2.5) {
        _glide.value = 1;
        _from = _to = target;
      } else {
        _from = _scroll;
        _to = target;
        _glide.duration = motionTime(context, _glideMillis);
        if (_glide.duration == Duration.zero) {
          _glide.value = 1;
          _from = _to = target;
        } else {
          _glide.forward(from: 0);
        }
      }
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  /// Slow, playback-timed hover of the lyric plane. Derived from the lyric
  /// clock so it freezes with the song instead of running its own loop.
  (double, double) _sway(bool calm) {
    if (calm) return (0, 0);
    final t = widget.studio.lyricTimeline.value.position.inMilliseconds / 1000;
    return (
      math.sin(t * .62) * .034,
      math.sin(t * .43 + 1.15) * .011,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final calm = colors.high || quiet(context);
    final pose = widget.pose;
    final tilted = pose.tilted;
    final line = widget.lines[widget.index];
    final translation = widget.showTranslation && !widget.intro
        ? line.translation
        : null;
    final hasTranslation =
        translation != null && translation.trim().isNotEmpty;
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        if (w <= 0 || h <= 0) return const SizedBox.shrink();
        // The leaning scenes split the stage into two equal flanks meeting at
        // the centre fold; the paper sheet keeps the whole stage.
        final lw = tilted ? w * .5 : w;
        final tiny = h < 460;
        final subtitleBottom = widget.chromeVisible
            ? (mobile
                  ? (tiny ? 64.0 : 84.0)
                  : (tiny ? 76.0 : math.max(106.0, h * .135)))
            : (mobile ? (tiny ? 16.0 : 30.0) : (tiny ? 24.0 : 34.0));
        // Optical size of the focused line; the plane projection supplies the
        // near/far scaling around it. The leaning flanks quote the 「逐行」
        // row size and pitch at their slot centre (where perspective scale is
        // _centreMag) so lyrics read at the same size and rhythm as 逐行.
        final (rowSize, rowLead, rowPad) = _rowMetrics(w, h);
        final base = tilted
            ? rowSize / _centreMag
            : (math.min(lw * .085, h * .094)).clamp(26.0, 60.0);
        final lead = tilted ? rowLead : 1.28;
        final step = tilted
            ? (rowSize * rowLead + 2 * rowPad) / _centreMag
            : base * 1.62;
        // Balanced top and bottom vertical stage margins so the top lyric rows
        // never hug the upper screen edge while the lower rows clear the dock.
        final topMargin = tilted ? (tiny ? 58.0 : 88.0) : 0.0;
        final bottomMargin = tilted ? (tiny ? 64.0 : 96.0) : 0.0;
        final usableH = math.max(120.0, h - topMargin - bottomMargin);
        final cy = tilted ? topMargin + usableH * .5 : h * .5;
        // Paper keeps its fixed lens; the leaning flank derives the lens from
        // the fold depth so the near/far spread is identical at any resolution.
        final persp = tilted
            ? _bookDepth / (lw * math.sin(pose.yaw.abs()))
            : 1.32 / h.clamp(420.0, 1000.0);
        // How many lines fit symmetrically above/below the focus inside the
        // padded stage window so top and bottom breathing room stay balanced.
        final window = tilted
            ? ((usableH / 2) / (step * _centreMag) - .15).clamp(2.4, 4.4)
            : _window;
        final highest = window;
        final lowest = window;
        final poolShift = tilted
            ? (pose.yaw > 0 ? lw * .06 : -lw * .06)
            : 0.0;
        final captionSize = (lw * (tilted ? .032 : .018)).clamp(14.0, 23.0);
        // Book pages keep a wider margin on the fold flank so the type never
        // runs into the centre where the flank turns away and fades.
        final outerPad = lw * (tilted ? .08 : .07);
        final spinePad = lw * (tilted ? .10 : .07);
        final leftPad = tilted ? spinePad : outerPad;
        final rightPad = outerPad;
        final slotW = lw - leftPad - rightPad;

        Widget slot(int i, double scroll) {
          final row = widget.lines[i];
          final d = i - scroll;
          final ad = d.abs();
          final current = i == widget.index;
          final live = current && !widget.intro;

          // Near/far depth-of-field: both directions soften and fade with
          // distance from the focal line; the far rim dissolves completely.
          final emphasis = 1 + (_emphasis - 1) * math.exp(-ad * ad * 2.6);
          // Blur radius follows the optical size so narrow screens keep the
          // same relative depth of field instead of dissolving into mush.
          final sigma = calm
              ? 0.0
              : ((ad - .58) * base * (tilted ? .03 : .024)).clamp(0.0, 6.0);
          final reach = d < 0 ? highest : lowest;
          final falloff = ((ad - .38) / (reach - .38)).clamp(0.0, 1.0);
          final rim = ((reach - ad) / .85).clamp(0.0, 1.0);
          final alpha =
              (1 - .87 * math.pow(falloff, 1.3).toDouble()) * rim;

          TextStyle style;
          Widget text;
          if (live) {
            final glow = colors.high
                ? const <Shadow>[]
                : colors.dark
                ? [
                    Shadow(
                      color: colors.accent.withValues(alpha: .42),
                      blurRadius: 22,
                    ),
                    Shadow(
                      color: colors.lyricInk.withValues(alpha: .24),
                      blurRadius: 34,
                    ),
                  ]
                : [
                    Shadow(
                      color: white.withValues(alpha: .72),
                      blurRadius: 12,
                    ),
                  ];
            style = type(
              base,
              weight: FontWeight.w700,
              color: colors.ink,
              height: lead,
            ).copyWith(letterSpacing: base * .016);
            final words = _TimedWords(
              line: row,
              studio: widget.studio,
              align: TextAlign.center,
              spotlight: true,
              orbit: false,
            );
            if (row.words.isEmpty && !calm && row.time != null) {
              final next = i + 1 < widget.lines.length
                  ? widget.lines[i + 1].time
                  : null;
              final span = next != null
                  ? (next - row.time!).inMilliseconds
                  : 4200;
              // The halo lives in its own layer behind the glyphs: the sheen's
              // srcIn mask must only see the text, otherwise the blurred
              // shadow would fill the whole line box with the gradient.
              text = Stack(
                alignment: Alignment.center,
                children: [
                  if (glow.isNotEmpty)
                    ExcludeSemantics(
                      child: Text(
                        row.text,
                        maxLines: 1,
                        softWrap: false,
                        style: style.copyWith(
                          color: const Color(0x00000000),
                          shadows: glow,
                        ),
                      ),
                    ),
                  _LineSheen(
                    clock: widget.studio.lyricTimeline,
                    start: row.time!.inMilliseconds,
                    span: span.clamp(700, 7500),
                    child: words,
                  ),
                ],
              );
            } else {
              text = words;
              if (glow.isNotEmpty) style = style.copyWith(shadows: glow);
            }
          } else {
            style = type(
              base,
              weight: FontWeight.w600,
              color: colors.ink,
              height: lead,
            ).copyWith(letterSpacing: base * .014);
            text = Text(
              row.text,
              maxLines: tilted ? 2 : 1,
              softWrap: tilted,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            );
          }

          final boxHeight = tilted ? step * 1.15 : step;
          return Positioned(
            key: ValueKey(('depth-slot', i)),
            left: leftPad,
            right: rightPad,
            top: cy + d * step - boxHeight / 2,
            height: boxHeight,
            child: Opacity(
              opacity: alpha.clamp(0.0, 1.0),
              child: ExcludeSemantics(
                excluding: !current,
                child: ImageFiltered(
                  enabled: sigma > .12,
                  imageFilter: ImageFilter.blur(
                    sigmaX: sigma,
                    sigmaY: sigma,
                    tileMode: TileMode.decal,
                  ),
                  // In tilted 3D mode, keep a uniform font size across short
                  // and long lines by allowing up to 2 wrapped lines instead of
                  // shrinking long lyrics way down with FittedBox.
                  child: Center(
                    child: Transform.scale(
                      scale: emphasis,
                      child: SizedBox(
                        width: slotW / emphasis,
                        child: tilted
                            ? RepaintBoundary(
                                child: DefaultTextStyle(
                                  style: style,
                                  child: text,
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: RepaintBoundary(
                                  child: DefaultTextStyle(
                                    style: style,
                                    child: text,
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

        Widget slots() {
          final scroll = _scroll;
          final first = math.max(0, (scroll - highest).ceil());
          final last = math.min(
            widget.lines.length - 1,
            (scroll + lowest).floor(),
          );
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = first; i <= last; i++) slot(i, scroll),
            ],
          );
        }

        Widget translationLine() {
          if (!hasTranslation) return const SizedBox.shrink();
          return softSwap(
            context,
            millis: 220,
            lift: !calm,
            child: Text(
              translation,
              key: ValueKey((widget.index, translation)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: type(captionSize, color: colors.ink),
            ),
          );
        }

        final track = widget.studio.current;

        // ── 纸面歌词: one full-stage tilted sheet ─────────────────────────
        if (!tilted) {
          Widget plane = AnimatedBuilder(
            animation: widget.studio.lyricTimeline,
            builder: (context, child) {
              final (yaw, roll) = _sway(calm);
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, persp)
                  ..rotateZ(roll)
                  ..rotateY(pose.yaw + yaw)
                  ..rotateX(pose.tilt),
                child: child,
              );
            },
            child: AnimatedBuilder(
              animation: _glide,
              builder: (context, _) => slots(),
            ),
          );
          return Stack(
            key: const ValueKey('depth-stage'),
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: ClipRect(
                  child: Stack(
                    key: const ValueKey('depth-column'),
                    fit: StackFit.expand,
                    clipBehavior: Clip.hardEdge,
                    children: [
                      if (!colors.high)
                        Positioned(
                          left: lw * .04,
                          right: lw * .04,
                          top: cy - step * 1.9,
                          height: step * 3.8,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  colors: [
                                    colors.accent.withValues(
                                      alpha: colors.dark ? .17 : .10,
                                    ),
                                    colors.accent.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(child: plane),
                      if (hasTranslation)
                        AnimatedPositioned(
                          key: const ValueKey('depth-translation'),
                          duration: motionTime(
                            context,
                            widget.chromeVisible ? 260 : 480,
                          ),
                          curve: Curves.easeInOutCubic,
                          left: lw * .09,
                          right: lw * .09,
                          bottom: subtitleBottom,
                          child: translationLine(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        // ── 3D歌词·左倾 / 右倾: two angled flanks meeting at the centre ───
        // The stage splits at x = lw. Each half hinges on that centre line
        // and swings its outer flank toward the viewer while its inner flank
        // folds away — the angle of a book opened wide (θ = 35.5°, dihedral
        // ≈ 109°, inside the 90°–120° spread), without drawing any book: the
        // lyrics and the sleeve block float straight on the backdrop, tilted
        // in space. 「左倾」 keeps the lyrics on the left flank and the sleeve
        // on the right; 「右倾」 swaps them, mirroring the spread.
        Widget lyricSurface() {
          return Stack(
            key: const ValueKey('depth-column'),
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              if (!colors.high)
                Positioned(
                  left: lw * .04 + poolShift,
                  right: lw * .04 - poolShift,
                  top: cy - step * 1.9,
                  height: step * 3.8,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            colors.accent.withValues(
                              alpha: colors.dark ? .17 : .10,
                            ),
                            colors.accent.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _glide,
                  builder: (context, _) => slots(),
                ),
              ),
            ],
          );
        }

        Widget infoSurface() {
          if (track == null) return const SizedBox.shrink();
          return _DepthNowPlaying(
            studio: widget.studio,
            track: track,
            calm: calm,
            pageOnLeft: true,
          );
        }

        Widget flank({
          required bool leftSide,
          required Widget child,
          required bool veiled,
        }) {
          Widget surface = child;
          if (veiled) {
            // The inner flank of the lyric side softly dissolves into the
            // depth of the fold (dstIn mask, strongest at the centre).
            final farLeft = !leftSide;
            final veil = LinearGradient(
              begin: farLeft ? Alignment.centerLeft : Alignment.centerRight,
              end: farLeft ? Alignment.centerRight : Alignment.centerLeft,
              colors: [
                white.withValues(alpha: .42),
                white,
                white,
              ],
              stops: const [0, .24, 1],
            );
            surface = ShaderMask(
              key: const ValueKey('depth-veil'),
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => veil.createShader(bounds),
              child: surface,
            );
          }
          // No sheet, clip or crease is painted: only the hinge rotation.
          // The angle is held rock-steady — no hover sway — so the glyphs
          // never shimmer or wobble while a line is being sung.
          return Transform(
            alignment: leftSide ? Alignment.centerRight : Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, persp)
              ..rotateY((leftSide ? -1 : 1) * pose.yaw.abs()),
            child: surface,
          );
        }

        return Stack(
          key: const ValueKey('depth-stage'),
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: lw,
              height: h,
              child: flank(
                leftSide: true,
                veiled: false,
                child: infoSurface(),
              ),
            ),
            Positioned(
              left: lw,
              top: 0,
              width: lw,
              height: h,
              child: flank(
                leftSide: false,
                veiled: true,
                child: lyricSurface(),
              ),
            ),
            if (hasTranslation)
              AnimatedPositioned(
                key: const ValueKey('depth-translation'),
                duration: motionTime(
                  context,
                  widget.chromeVisible ? 260 : 480,
                ),
                curve: Curves.easeInOutCubic,
                left: lw + leftPad,
                right: rightPad,
                bottom: subtitleBottom,
                child: translationLine(),
              ),
          ],
        );
      },
    );
  }
}

/// The song-info block on the free flank of the leaning depth scenes: the
/// track's sleeve, accent rule, title, artist and album, laid out in the
/// flank's own coordinates so the whole block (art and type alike) turns with
/// the flank's tilt about the centre line.
class _DepthNowPlaying extends StatelessWidget {
  const _DepthNowPlaying({
    required this.studio,
    required this.track,
    required this.calm,
    required this.pageOnLeft,
  });

  final StudioController studio;
  final StudioTrack track;
  final bool calm;

  /// Whether this block sits left of the centre line (「右倾」) or right
  /// (「左倾」).
  final bool pageOnLeft;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final dark = colors.dark;
    final ink = colors.ink;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        if (w <= 0 || h <= 0) return const SizedBox.shrink();
        // Sized so the whole sleeve (nudged outboard) stays clear of both
        // the centre fold and the screen rim at the wider opening angle.
        final cover = math.min(w * .60, h * .34).clamp(84.0, 420.0);
        final radius = (cover * .085).clamp(8.0, 30.0);
        final titleSize = (cover * .108).clamp(14.5, 34.0);
        final creditSize = (titleSize * .62).clamp(11.5, 19.0);
        final albumSize = (titleSize * .5).clamp(10.5, 15.0);
        final gap = (cover * .085).clamp(9.0, 26.0);
        final accent = colors.high ? ink : colors.accent;
        final shade = dark ? const Color(0xff020308) : const Color(0xff1b2538);
        final album = track.album.trim();
        final sleeve = DecoratedBox(
          key: const ValueKey('depth-info-sleeve'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: colors.high
                  ? ink
                  : white.withValues(alpha: dark ? .16 : .58),
              width: colors.high ? 1.5 : 1,
            ),
            boxShadow: colors.high
                ? null
                : [
                    BoxShadow(
                      color: shade.withValues(alpha: dark ? .42 : .17),
                      blurRadius: cover * .17,
                      offset: Offset(0, cover * .06),
                      spreadRadius: -cover * .02,
                    ),
                    BoxShadow(
                      color: accent.withValues(alpha: dark ? .22 : .13),
                      blurRadius: cover * .26,
                      spreadRadius: -cover * .07,
                    ),
                  ],
          ),
          child: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: cover,
            radius: radius,
          ),
        );
        // The visual middle of a foreshortened flank sits a touch outboard of
        // its geometric middle (the centre flank is compressed); nudge the
        // column toward the outer edge so it reads centred in its half.
        final nudge = w * (pageOnLeft ? -.04 : .04);
        return Center(
          child: Transform.translate(
            // Keyed on the shrink-wrapped block (not the full flank box) so
            // its bounds describe the actual art + type on screen.
            key: const ValueKey('depth-info'),
            offset: Offset(nudge, 0),
            child: softSwap(
              context,
              millis: 280,
              lift: !calm,
              child: Column(
                key: ValueKey((track.id, track.title, track.credit, album)),
                mainAxisSize: MainAxisSize.min,
                children: [
                  sleeve,
                  SizedBox(height: gap),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: colors.high ? 1 : .88),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: SizedBox(
                      width: (cover * .13).clamp(18.0, 40.0),
                      height: 3,
                    ),
                  ),
                  SizedBox(height: gap * .72),
                  Text(
                    track.title,
                    key: const ValueKey('depth-info-title'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: type(
                      titleSize,
                      weight: FontWeight.w700,
                      color: ink,
                      height: 1.18,
                    ).copyWith(
                      letterSpacing: titleSize * .01,
                      shadows: colors.high || !dark
                          ? null
                          : [
                              Shadow(
                                color: shade.withValues(alpha: .55),
                                blurRadius: 18,
                              ),
                            ],
                    ),
                  ),
                  SizedBox(height: (titleSize * .34).clamp(4.0, 10.0)),
                  Text(
                    track.credit,
                    key: const ValueKey('depth-info-credit'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: type(
                      creditSize,
                      weight: FontWeight.w500,
                      color: ink.withValues(alpha: colors.high ? 1 : .68),
                    ),
                  ),
                  if (album.isNotEmpty) ...[
                    SizedBox(height: (titleSize * .22).clamp(3.0, 7.0)),
                    Text(
                      album,
                      key: const ValueKey('depth-info-album'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: type(
                        albumSize,
                        weight: FontWeight.w500,
                        color: ink.withValues(alpha: colors.high ? 1 : .46),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}