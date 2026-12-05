part of 'cloud_pages.dart';

class _PersonalMixCard extends StatefulWidget {
  const _PersonalMixCard({
    required this.studio,
    required this.artwork,
    required this.busy,
    required this.onOpen,
    required this.onPlay,
  });

  final StudioController studio;
  final List<StudioTrack> artwork;
  final bool busy;
  final VoidCallback onOpen, onPlay;

  @override
  State<_PersonalMixCard> createState() => _PersonalMixCardState();
}

class _PersonalMixCardState extends State<_PersonalMixCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final colors = palette(context);
    final current = studio.privateFm ? studio.current : null;
    final playing = current != null && studio.playing;
    final entries = <StudioTrack>[
      ?current,
      ...widget.artwork.where((song) => song.id != current?.id),
    ].take(3).toList(growable: false);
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
  });

  final List<StudioTrack> tracks;
  final StudioController studio;
  final Color background;
  final bool hovered;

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
      return TweenAnimationBuilder<double>(
        tween: Tween(end: hovered ? 1 : 0),
        duration: motionTime(context, 340),
        curve: cleanEase,
        builder: (context, spread, _) {
          final leading = wide
              ? width * lerpDouble(.56, .46, spread)!
              : width * lerpDouble(.62, .54, spread)!;
          final step =
              edge *
              (wide
                  ? lerpDouble(.44, .84, spread)!
                  : lerpDouble(.24, .44, spread)!);
          final drop = lerpDouble(4, 7, spread)!;
          const restingAngles = [-.08, .02, .12];
          const openAngles = [-.15, .04, .22];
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
                Positioned(
                  key: ValueKey('mix-sleeve-$index'),
                  left: leading + step * index,
                  top: (bounds.maxHeight - edge) * .5 + index * drop,
                  child: Transform.rotate(
                    angle: lerpDouble(
                      restingAngles[index],
                      openAngles[index],
                      spread,
                    )!,
                    child: sleeves[index],
                  ),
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
                      wide ? .26 : .32,
                      wide ? lerpDouble(.50, .44, spread)! : .72,
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

int _recommendationCount(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600 ? 4 : 6;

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
  const _RecommendedTracks({required this.studio, required this.songs});
  final StudioController studio;
  final List<StudioTrack> songs;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, bounds) {
      final split =
          bounds.crossAxisExtent >= 710 &&
          MediaQuery.textScalerOf(context).scale(16) <= 21;
      final count = songs.take(_recommendationCount(context)).length;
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
    },
  );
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
