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
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _hadEntries = false;
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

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
    _entrance.forward(from: 0);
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
  void dispose() {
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
    final base = Color.lerp(const Color(0xff21232a), colors.accent, .10)!;
    const text = Color(0xfff9f9fb), muted = Color(0xffe0e0e7);
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 630;
        final trackWidth = wide ? .42 : .54;
        final padding = wide ? 25.0 : 18.0;
        return MouseRegion(
          key: const ValueKey('recommend-fm-card'),
          onEnter: (event) {
            if (event.kind != PointerDeviceKind.touch && !_hovered) {
              setState(() => _hovered = true);
            }
          },
          onExit: (_) {
            if (_hovered) setState(() => _hovered = false);
          },
          child: TiltSurface(
            angle: .018,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xff15161d)
                        .withValues(alpha: colors.dark ? .24 : .13),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: ColoredBox(
                  color: base,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: wide ? 188 : 154),
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: _MixSleeves(
                                entries,
                                studio: studio,
                                background: base,
                                hovered: _hovered,
                                entrance: _entrance,
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.all(padding),
                          child: SizedBox(
                            width: (bounds.maxWidth * trackWidth).clamp(
                              125,
                              390,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SpringTap(
                                  key: const ValueKey('recommend-fm'),
                                  label: '个人心动，私人 FM',
                                  hint: false,
                                  onTap: widget.onOpen,
                                  hoverTint: false,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '个人心动',
                                        style: type(
                                          wide ? 31 : 25,
                                          color: text,
                                          weight: FontWeight.w700,
                                          height: 1.16,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        current?.title ?? '私人 FM',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type(13, color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 13),
                                RoundTool(
                                  label: playing ? '暂停私人 FM' : '播放私人 FM',
                                  icon: playing
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  size: 44,
                                  iconSize: 18,
                                  fill: text,
                                  color: base,
                                  onTap: widget.busy ? null : widget.onPlay,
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
        );
      },
    );
  }
}

class _MixSleeves extends StatelessWidget {
  const _MixSleeves(
    this.tracks, {
    required this.studio,
    required this.background,
    required this.hovered,
    required this.entrance,
  });

  final List<StudioTrack> tracks;
  final StudioController studio;
  final Color background;
  final bool hovered;
  final Animation<double> entrance;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final wide = width >= 630;
      final edge = (bounds.maxHeight * (wide ? .82 : .74)).clamp(96.0, 190.0);
      final sleeves = [
        for (final track in tracks)
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x860b0c10),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: softSwap(
              context,
              child: RecordArt(
                track,
                key: ValueKey(track.id),
                backend: studio.backend,
                online: true,
                size: edge,
                radius: 14,
              ),
            ),
          ),
      ];
      return AnimatedBuilder(
        animation: entrance,
        builder: (context, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: hovered ? 1 : 0),
          duration: motionTime(context, 340),
          curve: cleanEase,
          builder: (context, spread, _) {
            final leading = wide
                ? width * lerpDouble(.56, .46, spread)!
                : width * lerpDouble(.52, .46, spread)!;
            final step =
                edge *
                (wide
                    ? lerpDouble(.44, .84, spread)!
                    : lerpDouble(.32, .46, spread)!);
            final drop = lerpDouble(4, 7, spread)!;
            final collapsedLeft = wide ? width * .66 : width * .64;
            final restingAngles = wide
                ? const [-.08, .02, .12]
                : const [-.10, .02, .14];
            final openAngles = wide
                ? const [-.15, .04, .22]
                : const [-.16, .04, .22];
            const unfoldCurve = Cubic(0.18, 1.05, 0.32, 1.0);
            final progress = quiet(context) ? 1.0 : entrance.value;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (tracks.isEmpty)
                  Align(
                    alignment: const Alignment(.70, 0),
                    child: Icon(
                      CupertinoIcons.music_albums,
                      size: edge * .72,
                      color: white.withValues(alpha: .24),
                    ),
                  ),
                for (var index = tracks.length - 1; index >= 0; index--)
                  Builder(
                    builder: (context) {
                      final delay = index * 0.08;
                      final localT = ((progress - delay) / (1 - delay)).clamp(
                        0.0,
                        1.0,
                      );
                      final unfold = unfoldCurve.transform(localT);
                      final targetLeft = leading + step * index;
                      final left = lerpDouble(collapsedLeft, targetLeft, unfold)!;
                      final top =
                          (bounds.maxHeight - edge) * .5 +
                          index * drop * unfold.clamp(0.0, 1.15);
                      final targetAngle = lerpDouble(
                        restingAngles[index],
                        openAngles[index],
                        spread,
                      )!;
                      final angle = targetAngle * unfold;
                      final scale = lerpDouble(
                        0.90 - index * 0.03,
                        1.0,
                        unfold.clamp(0.0, 1.0),
                      )!;
                      return Positioned(
                        key: ValueKey('mix-sleeve-$index'),
                        left: left,
                        top: top,
                        child: Transform.scale(
                          scale: scale,
                          child: Transform.rotate(
                            angle: angle,
                            child: sleeves[index],
                          ),
                        ),
                      );
                    },
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        background,
                        background,
                        background.withValues(alpha: 0),
                      ],
                      stops: [
                        0,
                        wide ? .26 : .30,
                        wide ? lerpDouble(.50, .44, spread)! : .66,
                      ],
                    ),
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

class _RecommendedTracks extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (!split) {
      return SliverList.builder(
        itemCount: count,
        itemBuilder: (_, index) => _recommendationRow(studio, songs, index),
      );
    }
    return SliverList.builder(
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
