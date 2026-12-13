part of 'cloud_pages.dart';

class _PersonalMixCard extends StatefulWidget {
  const _PersonalMixCard({
    required this.studio,
    required this.artwork,
    required this.busy,
    required this.onOpen,
    required this.onPlay,
    this.revealSignal = 0,
  });

  final StudioController studio;
  final List<StudioTrack> artwork;
  final bool busy;
  final VoidCallback onOpen, onPlay;
  final int revealSignal;

  @override
  State<_PersonalMixCard> createState() => _PersonalMixCardState();
}

class _PersonalMixCardState extends State<_PersonalMixCard>
    with TickerProviderStateMixin {
  bool _hovered = false;
  bool _hadEntries = false;
  final _x = TiltSpring(), _y = TiltSpring(), _lift = TiltSpring();
  late final _tilt = createTicker(_advance);
  double _cardWidth = 320;
  Duration? _previous;
  final _pose = ValueNotifier(Matrix4.identity());
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  void _follow(PointerEvent event) {
    if (quiet(context) || event.kind == PointerDeviceKind.touch) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) return;
    final size = box.size;
    _aim(
      (event.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
      (event.localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      true,
    );
  }

  void _aim(double x, double y, bool hover) {
    if (_x.target == x && _y.target == y && _hovered == hover) return;
    if (_hovered != hover) setState(() => _hovered = hover);
    _x.target = x;
    _y.target = y;
    _lift.target = hover ? 1 : 0;
    if (!_tilt.isActive) {
      _previous = null;
      _tilt.start();
    }
  }

  void _advance(Duration elapsed) {
    final dt = _previous == null
        ? 1 / 120
        : (elapsed - _previous!).inMicroseconds / 1e6;
    _previous = elapsed;
    final rate = _hovered ? 36.0 : 27.0;
    final movingX = _x.advance(dt, rate);
    final movingY = _y.advance(dt, rate);
    final lifting = _lift.advance(dt, 29);
    if (!movingX && !movingY && !lifting) _tilt.stop();
    final lift = _lift.value;
    if (lift == 0 && !_hovered) {
      _pose.value = Matrix4.identity();
      return;
    }
    // Bound corner travel even on ultrawide screens. The flattened card
    // stays within its gutters while the nearer edge gains a little depth.
    final width = math.max(320.0, _cardWidth);
    final scale = 1 + lift * math.min(.012, 10 / width);
    _pose.value = Matrix4.identity()
      ..translateByDouble(
        _x.value * math.min(7.0, width * .008),
        _y.value * 2.8 - lift * 5,
        0,
        1,
      )
      ..setEntry(3, 2, -1.15 / math.max(560.0, width))
      ..rotateX(_y.value * .068)
      ..rotateY(-_x.value * math.min(.035, 39 / width))
      ..scaleByDouble(scale, scale, 1, 1);
  }

  List<StudioTrack> _resolveEntries() {
    final studio = widget.studio;
    final current = studio.privateFm ? studio.current : null;
    return <StudioTrack>[
      ?current,
      ...widget.artwork.where((song) => song.id != current?.id),
    ].take(3).toList(growable: false);
  }

  void _triggerEntrance() {
    if (!mounted) return;
    if (quiet(context)) {
      _entrance.value = 1;
      return;
    }
    if (!_entrance.isAnimating) _entrance.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _hadEntries = _resolveEntries().isNotEmpty;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _hadEntries) _triggerEntrance();
    });
  }

  @override
  void didUpdateWidget(covariant _PersonalMixCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final hasEntries = _resolveEntries().isNotEmpty;
    if (widget.revealSignal != oldWidget.revealSignal) {
      _hadEntries = hasEntries;
      if (hasEntries) _triggerEntrance();
      return;
    }
    if (!_hadEntries && hasEntries) {
      _hadEntries = true;
      _triggerEntrance();
    } else if (!hasEntries) {
      _hadEntries = false;
      _entrance.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context)) {
      _hovered = false;
      _tilt.stop();
      _x.reset();
      _y.reset();
      _lift.reset();
      _pose.value = Matrix4.identity();
      _entrance.value = 1;
    }
  }

  @override
  void dispose() {
    _tilt.dispose();
    _pose.dispose();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final colors = palette(context);
    final current = studio.privateFm ? studio.current : null;
    final playing = current != null && studio.playing;
    final entries = _resolveEntries();
    final reduced = quiet(context);
    final lead = entries.firstOrNull;
    final subtitle = current == null
        ? '私人 FM'
        : [
            current.title,
            if (current.artist.isNotEmpty) current.artist,
          ].join(' · ');
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        _cardWidth = width;
        final wide = width >= 630;
        final radius = wide ? 26.0 : 22.0;
        final padding = wide ? 28.0 : 18.0;
        final copyWidth = width * (wide ? .405 : .435);
        final titleSize = wide
            ? 35.0
            : width < 320
            ? 24.0
            : 27.0;
        final labelSize = MediaQuery.textScalerOf(context).scale(14);
        return MouseRegion(
          key: const ValueKey('recommend-fm-card'),
          onEnter: _follow,
          onHover: _follow,
          onExit: (_) => _aim(0, 0, false),
          child: RepaintBoundary(
            key: const ValueKey('mix-fixed-shell'),
            child: ValueListenableBuilder<Matrix4>(
              valueListenable: _pose,
              // Project a single composited layer, including the shadow and
              // clipping mask. The backdrop blur runs in its local coordinates.
              builder: (_, matrix, child) => Transform(
                alignment: Alignment.center,
                transformHitTests: false,
                transform: matrix,
                filterQuality: matrix.isIdentity() ? null : FilterQuality.high,
                child: child,
              ),
              child: RepaintBoundary(
                key: const ValueKey('mix-moving-card'),
                child: AnimatedContainer(
                  duration: motionTime(context, stateDuration),
                  curve: cleanEase,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xff101521).withValues(
                          alpha:
                              (colors.dark ? .24 : .12) + (_hovered ? .05 : 0),
                        ),
                        blurRadius: _hovered ? 24 : 19,
                        offset: Offset(0, _hovered ? 12 : 7),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: wide ? 200 : 160),
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          Positioned.fill(
                            child: SpringTap(
                              key: const ValueKey('recommend-fm'),
                              label:
                                  '个人心动，私人 FM${current == null ? '' : '，$subtitle'}',
                              hint: false,
                              onTap: widget.onOpen,
                              radius: radius,
                              hoverTint: false,
                              pressedScale: 1,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _MixBackdrop(track: lead, studio: studio),
                                  TiltSurface(
                                    angle: .016,
                                    child: _MixSleeves(
                                      entries,
                                      studio: studio,
                                      hovered: _hovered && !reduced,
                                      entrance: _entrance,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: padding,
                              vertical: wide ? 24 : 17,
                            ),
                            child: SizedBox(
                              width: copyWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  IgnorePointer(
                                    child: ExcludeSemantics(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                playing
                                                    ? CupertinoIcons.waveform
                                                    : CupertinoIcons
                                                          .antenna_radiowaves_left_right,
                                                color: white,
                                                size: wide ? 17 : 15,
                                              ),
                                              const SizedBox(width: 7),
                                              Flexible(
                                                child: softSwap(
                                                  context,
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: Text(
                                                    subtitle,
                                                    key: ValueKey(subtitle),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: type(
                                                      wide ? 14 : 12,
                                                      color: const Color(
                                                        0xfff2f4fa,
                                                      ),
                                                      weight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: wide ? 9 : 6),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              '个人心动',
                                              style: type(
                                                titleSize,
                                                color: white,
                                                weight: FontWeight.w700,
                                                height: 1.19,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: wide ? 22 : 14),
                                  _MixPlayButton(
                                    playing: playing,
                                    busy: widget.busy,
                                    started: current != null,
                                    showLabel:
                                        copyWidth >= 58 + labelSize * 4.2,
                                    onTap: widget.onPlay,
                                  ),
                                ],
                              ),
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
        );
      },
    );
  }
}

class _MixPlayButton extends StatelessWidget {
  const _MixPlayButton({
    required this.playing,
    required this.started,
    required this.busy,
    required this.showLabel,
    required this.onTap,
  });
  final bool playing, started, busy, showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = busy
        ? '连接中'
        : playing
        ? '暂停播放'
        : started
        ? '继续播放'
        : '开始播放';
    const ink = Color(0xff141827);
    return SpringTap(
      key: const ValueKey('recommend-fm-play'),
      label: busy
          ? '正在连接私人 FM'
          : playing
          ? '暂停私人 FM'
          : '播放私人 FM',
      hint: !showLabel,
      hoverTint: false,
      radius: 32,
      onTap: busy ? null : onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(32),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: 44,
            minWidth: showLabel
                ? 58 + MediaQuery.textScalerOf(context).scale(14) * 4
                : 44,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: showLabel ? 17 : 0,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                softSwap(
                  context,
                  millis: feedbackTime,
                  child: busy
                      ? CupertinoActivityIndicator(
                          radius: 8,
                          animating: !quiet(context),
                          color: ink,
                        )
                      : Icon(
                          playing
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          key: ValueKey(playing),
                          size: 16,
                          color: ink,
                        ),
                ),
                if (showLabel) ...[
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(14, color: ink, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MixBackdrop extends StatelessWidget {
  const _MixBackdrop({required this.track, required this.studio});
  final StudioTrack? track;
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final first = track;
    if (colors.high) return const ColoredBox(color: Color(0xff111217));
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  const Color(0xff202439),
                  Color.lerp(const Color(0xff5a6e89), colors.accent, .32)!,
                  const Color(0xff91aabe),
                ],
              ),
            ),
          ),
          // Filter the small cached cover before scaling it to the card.
          if (first != null && (first.art != null || first.hasLocalCover))
            softSwap(
              context,
              expand: true,
              millis: 270,
              child: FittedBox(
                key: ValueKey((first.id, first.art)),
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 7,
                    sigmaY: 7,
                    tileMode: TileMode.clamp,
                  ),
                  child: RecordArt(
                    first,
                    backend: studio.backend,
                    online: true,
                    size: 128,
                    radius: 0,
                  ),
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xc10b1020),
                  Color(0xab0b1020),
                  Color(0x220b1020),
                  Color(0x420b1020),
                ],
                stops: [0, .49, .76, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MixSleeves extends StatelessWidget {
  const _MixSleeves(
    this.tracks, {
    required this.studio,
    required this.hovered,
    required this.entrance,
  });

  final List<StudioTrack> tracks;
  final StudioController studio;
  final bool hovered;
  final Animation<double> entrance;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final wide = width >= 630;
      final reduced = quiet(context);
      final edge = math.min(
        (bounds.maxHeight * (wide ? .79 : .71)).clamp(88.0, 190.0),
        width * (wide ? .205 : .282),
      );
      if (tracks.isEmpty) {
        return Align(
          alignment: const Alignment(.64, 0),
          child: Icon(
            CupertinoIcons.music_albums,
            size: edge * .69,
            color: white.withValues(alpha: .26),
          ),
        );
      }
      final radius = BorderRadius.circular(edge * .105);
      final sleeves = [
        for (final (index, track) in tracks.indexed)
          RepaintBoundary(
            key: ValueKey('mix-sleeve-$index'),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x67070b14),
                    blurRadius: edge * .13,
                    offset: Offset(0, edge * .055),
                  ),
                ],
              ),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: const Color(0x35ffffff),
                    width: .85,
                  ),
                ),
                child: softSwap(
                  context,
                  child: RecordArt(
                    track,
                    key: ValueKey(track.id),
                    backend: studio.backend,
                    online: true,
                    size: edge,
                    radius: radius.topLeft.x,
                  ),
                ),
              ),
            ),
          ),
      ];
      // A single cover leaves space for the actual record on the right.
      final single = tracks.length == 1;
      final disc = single
          ? VinylDisc(
              size: edge * .94,
              playing: studio.privateFm && studio.playing,
              timeline: studio.privateFm ? studio.timeline : null,
              cover: RecordArt(
                tracks.first,
                backend: studio.backend,
                online: true,
                size: edge * .38,
              ),
              label: .38,
            )
          : null;
      return TweenAnimationBuilder<double>(
        tween: Tween(end: hovered ? 1 : 0),
        duration: motionTime(context, pageTime),
        curve: cleanEase,
        builder: (context, spread, _) => AnimatedBuilder(
          animation: entrance,
          builder: (context, _) {
            final progress = reduced ? 1.0 : entrance.value;
            final center = width * (wide ? .727 : .746);
            final step =
                edge *
                (wide
                    ? lerpDouble(.42, .775, spread)!
                    : lerpDouble(.27, .365, spread)!);
            final middle = (tracks.length - 1) * .5;
            final singleSpread = edge * (wide ? .55 : .4) + spread * edge * .16;
            return Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                if (disc != null)
                  Transform.translate(
                    offset: Offset(
                      center -
                          edge * .47 +
                          singleSpread * .5 * cleanEase.transform(progress),
                      0,
                    ),
                    child: disc,
                  ),
                for (var index = tracks.length - 1; index >= 0; index--)
                  Builder(
                    builder: (context) {
                      final delay = index * .105;
                      final t = ((progress - delay) / (1 - delay)).clamp(
                        0.0,
                        1.0,
                      );
                      final unfold = cleanEase.transform(t);
                      final fromCenter = index - middle;
                      final shift = single
                          ? -singleSpread * .5
                          : fromCenter * step;
                      final angle = single
                          ? -.084 - .04 * spread
                          : fromCenter * (.105 + spread * .058) - .014;
                      return Transform.translate(
                        offset: Offset(
                          center - edge * .5 + shift * unfold,
                          (index * 3 - 2 - spread * (index == 0 ? 3 : 1)) *
                              unfold,
                        ),
                        child: Transform.rotate(
                          angle: angle * unfold,
                          child: Transform.scale(
                            scale: lerpDouble(.94 - index * .017, 1, unfold),
                            child: sleeves[index],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      );
    },
  );
}

class _RecommendationHeading extends StatelessWidget {
  const _RecommendationHeading(this.title, {this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runAlignment: WrapAlignment.center,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: type(22, weight: FontWeight.w700)),
        ),
        ?trailing,
      ],
    ),
  );
}

class _PlayCollection extends StatelessWidget {
  const _PlayCollection({required this.studio, required this.songs});
  final StudioController studio;
  final List<StudioTrack> songs;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return RoundTool(
      key: const ValueKey('play-recommended-songs'),
      label: '播放全部推荐歌曲',
      icon: CupertinoIcons.play_fill,
      color: colors.lyricInk,
      fill: colors.accentWash,
      iconSize: 14,
      size: 38,
      onTap: songs.isEmpty ? null : () => studio.play(songs.first, songs),
    );
  }
}

class _RefreshDaily extends StatelessWidget {
  const _RefreshDaily({super.key, required this.busy, required this.onRefresh});
  final bool busy;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: busy && !quiet(context) ? .5 : 0,
    duration: motionTime(context, pageTime),
    curve: cleanEase,
    child: RoundTool(
      label: busy ? '正在刷新' : '刷新每日推荐',
      icon: busy ? CupertinoIcons.ellipsis : CupertinoIcons.refresh,
      iconSize: 17,
      size: 38,
      color: palette(context).muted,
      onTap: busy ? null : onRefresh,
    ),
  );
}

TrackRow _recommendationRow(
  StudioController studio,
  List<StudioTrack> songs,
  int index,
) => TrackRow(
  key: ValueKey(songs[index].id),
  track: songs[index],
  order: index,
  studio: studio,
  playlist: songs,
  onlineArt: true,
  compact: true,
);

class _RecommendedTracks extends StatefulWidget {
  const _RecommendedTracks({
    required this.studio,
    required this.songs,
    required this.count,
    required this.split,
  });
  final StudioController studio;
  final List<StudioTrack> songs;
  final int count;
  final bool split;

  @override
  State<_RecommendedTracks> createState() => _RecommendedTracksState();
}

class _RecommendedTracksState extends State<_RecommendedTracks> {
  final _entrance = TrackListEntrance();

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio, songs = widget.songs, count = widget.count;
    return !widget.split
        ? _entrance.sliver(
            itemCount: count,
            itemBuilder: (_, index) => _recommendationRow(studio, songs, index),
          )
        : _entrance.sliver(
            itemCount: (count + 1) ~/ 2,
            itemBuilder: (_, row) => Row(
              children: [
                Expanded(child: _recommendationRow(studio, songs, row * 2)),
                const SizedBox(width: 14),
                Expanded(
                  child: row * 2 + 1 < count
                      ? _recommendationRow(studio, songs, row * 2 + 1)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          );
  }
}

class _ShelfAction extends StatelessWidget {
  const _ShelfAction(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SpringTap(
    label: label,
    hint: false,
    radius: 15,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: type(
                13,
                color: palette(context).muted,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 12,
              color: palette(context).muted,
            ),
          ],
        ),
      ),
    ),
  );
}
