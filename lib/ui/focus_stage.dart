part of 'full_player.dart';

class _StageBackdrop extends StatefulWidget {
  const _StageBackdrop({
    required this.studio,
    required this.track,
    required this.focusMode,
    required this.background,
  });
  final StudioController studio;
  final StudioTrack track;
  final bool focusMode;
  final LyricArt? background;

  @override
  State<_StageBackdrop> createState() => _StageBackdropState();
}

class _StageBackdropState extends State<_StageBackdrop> {
  Future<Uri?>? resolve() => widget.track.isLocal
      ? widget.studio.backend.artwork(widget.track, online: false)
      : null;
  late Future<Uri?>? image = resolve();

  @override
  void didUpdateWidget(_StageBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.track != oldWidget.track || widget.studio != oldWidget.studio) {
      image = resolve();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: image,
    builder: (context, snapshot) => AlbumBackdrop(
      art: widget.track.art,
      path:
          image != null &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.data?.scheme == 'file'
          ? snapshot.data!.toFilePath()
          : null,
      focus: widget.focusMode,
      illustrated: widget.background != null,
      artwork: widget.background != null
          ? LyricArtwork(
              slot: widget.background,
              fallback: RecordArt(
                widget.track,
                backend: widget.studio.backend,
                online: true,
                size: 1180,
                placeholder: const SizedBox.expand(),
                radius: 0,
              ),
            )
          : null,
      playing: widget.studio.playing,
    ),
  );
}

class _FocusStage extends StatelessWidget {
  const _FocusStage({
    super.key,
    required this.studio,
    required this.track,
    required this.heading,
    required this.visible,
    required this.panelInset,
    required this.scene,
  });
  final StudioController studio;
  final StudioTrack track;
  final Widget heading;
  final bool visible;
  final double panelInset;
  final LyricScene scene;

  Widget _chrome(BuildContext context, Widget child) =>
      _stageChrome(context, visible, child);

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxHeight < 455;
        final narrow = bounds.maxWidth < 655;
        final inset = narrow ? 14.0 : 28.0;
        final info = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoverSwipe.forStudio(
              studio,
              child: RecordArt(
                track,
                backend: studio.backend,
                online: true,
                size: 40,
                radius: 10,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    style: type(15, color: colors.ink, weight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.credit,
                    style: type(12, color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        );
        final transport = TransportControls(
          studio: studio,
          fullscreen: true,
          compact: true,
        );
        final progress = PlayerProgress(
          studio: studio,
          compact: true,
          controlKey: 'full-progress',
          key: ValueKey(track.id),
        );
        final immersive = scene == LyricScene.orbit || scene == LyricScene.chat;
        return Stack(
          fit: StackFit.expand,
          children: [
            AnimatedPadding(
              key: const ValueKey('stage-content'),
              curve: cleanEase,
              duration: motionTime(context, 310),
              padding: immersive
                  ? EdgeInsets.only(right: panelInset)
                  : EdgeInsets.fromLTRB(
                      narrow ? 20 : (bounds.maxWidth - panelInset) * .115,
                      compact ? 62 : 94,
                      narrow
                          ? 20
                          : (bounds.maxWidth - panelInset) * .115 + panelInset,
                      compact ? 75 : (narrow ? 163 : 123),
                    ),
              child: AnimatedScale(
                key: const ValueKey('theatre-playback-scale'),
                scale: studio.playing || quiet(context) || colors.high
                    ? 1
                    : .965,
                duration: motionTime(context, studio.playing ? 165 : 145),
                curve: Curves.easeOutCubic,
                child: softSwap(
                  context,
                  expand: true,
                  millis: 265,
                  lift: true,
                  child: TrackLyrics(
                    key: ValueKey((track.id, scene)),
                    studio: studio,
                    track: track,
                    density: switch (scene) {
                      LyricScene.orbit => LyricDensity.orbit,
                      LyricScene.chat => LyricDensity.chat,
                      _ => LyricDensity.focus,
                    },
                    centered: true,
                  ),
                ),
              ),
            ),
            Positioned(
              top: compact ? 4 : 14,
              left: inset,
              right: inset,
              child: _chrome(context, heading),
            ),
            if (immersive)
              Positioned(
                bottom: bounds.maxHeight < 460 ? 5 : 20,
                left: 12,
                right: 12,
                child: _chrome(
                  context,
                  _TheatreRail(
                    progress: progress,
                    transport: transport,
                    studio: studio,
                  ),
                ),
              )
            else
              Positioned(
                left: inset,
                right: math.max(inset, 68),
                bottom: compact ? 6 : (narrow ? 18 : 30),
                child: _chrome(
                  context,
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 780),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (narrow && !compact) ...[
                            info,
                            const SizedBox(height: 18),
                          ],
                          LiquidSurface.player(
                            radius: 38,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                narrow ? 8 : 18,
                                compact ? 4 : 10,
                                10,
                                compact ? 4 : 10,
                              ),
                              child: Row(
                                children: [
                                  if (!narrow) ...[
                                    Flexible(
                                      flex: 4,
                                      fit: FlexFit.tight,
                                      child: info,
                                    ),
                                    const SizedBox(width: 14),
                                  ],
                                  Expanded(flex: 5, child: progress),
                                  const SizedBox(width: 8),
                                  transport,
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
          ],
        );
      },
    );
  }
}

class _TheatreRail extends StatelessWidget {
  const _TheatreRail({
    required this.progress,
    required this.transport,
    required this.studio,
  });
  final Widget progress, transport;
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final low = MediaQuery.sizeOf(context).height < 460;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 50),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 396),
          child: LayoutBuilder(
            builder: (context, space) {
              final compact = space.maxWidth < 280;
              final padding = compact ? 5.0 : 10.0;
              Widget clock(bool elapsed) => Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
                  child: ValueListenableBuilder(
                    valueListenable: studio.timeline,
                    builder: (_, stamp, _) => FittedBox(
                      alignment: elapsed
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        clockText(elapsed ? stamp.position : stamp.total),
                        key: ValueKey(
                          elapsed ? 'theatre-position' : 'theatre-length',
                        ),
                        style:
                            type(
                              13,
                              weight: FontWeight.w500,
                              color: c.high
                                  ? c.ink
                                  : c.ink.withValues(alpha: .8),
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ),
                ),
              );
              return LiquidSurface.player(
                key: const ValueKey('theatre-glass'),
                radius: low ? 23 : 28,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    padding,
                    low ? 1 : 7,
                    padding,
                    low ? 1 : 5,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (!compact) clock(true),
                          if (compact) const Spacer(),
                          SizedBox(
                            height: low ? 38 : 44,
                            width: math.min(space.maxWidth - padding * 2, 144),
                            child: transport,
                          ),
                          if (compact) const Spacer(),
                          if (!compact) clock(false),
                        ],
                      ),
                      progress,
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
