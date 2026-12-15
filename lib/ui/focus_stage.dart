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

class _StageCredit extends StatelessWidget {
  const _StageCredit(this.track, {required this.compact});
  final StudioTrack track;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final heading =
        type(
          compact ? 15 : 19,
          weight: FontWeight.w700,
          height: 1.2,
          color: c.ink,
        ).copyWith(
          shadows: c.high
              ? null
              : [Shadow(color: c.paper.withValues(alpha: .88), blurRadius: 9)],
        );
    return Padding(
      padding: EdgeInsets.only(right: 8, left: compact ? 1 : 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: softSwap(
          context,
          alignment: Alignment.centerLeft,
          millis: 210,
          child: Column(
            key: ValueKey((track.id, track.title, track.credit)),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                key: const ValueKey('stage-title'),
                style: heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: compact ? 2 : 3),
              Text(
                track.credit,
                key: const ValueKey('stage-artist'),
                style: heading.copyWith(
                  fontSize: compact ? 12 : 14,
                  fontWeight: FontWeight.w500,
                  color: c.ink.withValues(alpha: c.high ? 1 : .76),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageFloatingDock extends StatelessWidget {
  const _StageFloatingDock({
    required this.studio,
    required this.track,
    required this.compact,
    required this.narrow,
  });

  final StudioController studio;
  final StudioTrack track;
  final bool compact;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final info = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CoverSwipe.forStudio(
          studio,
          child: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: compact ? 36 : 40,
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
    final progress = PlayerProgress(
      studio: studio,
      compact: true,
      controlKey: 'full-progress',
      key: ValueKey(track.id),
    );
    final transport = TransportControls(
      studio: studio,
      fullscreen: true,
      compact: true,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final showInfo = !narrow && box.maxWidth >= 380;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: LiquidSurface.player(
              key: const ValueKey('theatre-glass'),
              radius: 38,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  showInfo ? 18 : 12,
                  compact ? 7 : 10,
                  10,
                  compact ? 7 : 10,
                ),
                child: Row(
                  children: [
                    if (showInfo) ...[
                      Flexible(flex: 4, fit: FlexFit.tight, child: info),
                      const SizedBox(width: 14),
                    ],
                    Expanded(flex: 5, child: progress),
                    const SizedBox(width: 8),
                    transport,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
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
        final compact = bounds.maxHeight < 460;
        final narrow = bounds.maxWidth < 655;
        final inset = narrow ? 14.0 : 28.0;
        final immersive = scene.isDynamic;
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
                      compact ? 62 : 90,
                      narrow
                          ? 20
                          : (bounds.maxWidth - panelInset) * .115 + panelInset,
                      compact ? 74 : 110,
                    ),
              child: AnimatedScale(
                key: const ValueKey('theatre-playback-scale'),
                scale: studio.playing || quiet(context) || colors.high
                    ? 1
                    : .965,
                duration: motionTime(context, studio.playing ? 380 : 340),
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
            Positioned(
              left: narrow ? 12 : 84,
              right: narrow ? 64 : 84,
              bottom: compact ? 6 : 24,
              child: _chrome(
                context,
                _StageFloatingDock(
                  studio: studio,
                  track: track,
                  compact: compact,
                  narrow: narrow,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
