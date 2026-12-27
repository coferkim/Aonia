part of 'full_player.dart';

class _StageBackdrop extends StatefulWidget {
  const _StageBackdrop({
    required this.studio,
    required this.track,
    required this.focusMode,
    required this.blurCover,
    required this.background,
  });
  final StudioController studio;
  final StudioTrack track;
  final bool focusMode;
  final bool blurCover;
  final LyricArt? background;

  @override
  State<_StageBackdrop> createState() => _StageBackdropState();
}

class _StageBackdropState extends State<_StageBackdrop> {
  Future<Uri?>? _lookup;
  Object? _requestKey;

  @override
  Widget build(BuildContext context) {
    final look = AppearanceScope.of(context);
    final slot = widget.background;
    final syncingApp =
        slot != null &&
        look != null &&
        look.canSyncLyricWithAppBackground &&
        look.isLyricSyncingAppBackground(slot);
    final showIllustrated =
        slot != null &&
        (!syncingApp ||
            (look.appBackgroundMode == AppBackgroundMode.custom &&
                look.appBackground != null));
    final showCover = widget.blurCover && !showIllustrated;
    final track = widget.track;
    final needsFile =
        track.isLocal ||
        showCover ||
        (showIllustrated && !syncingApp && look?.lyricArt(slot) == null);
    final key = (
      widget.studio,
      track.id,
      track.art,
      track.hasLocalCover,
      needsFile,
    );
    if (key != _requestKey) {
      _requestKey = key;
      _lookup = needsFile
          ? widget.studio.backend.artwork(track, online: true)
          : null;
    }
    return FutureBuilder<Uri?>(
      future: _lookup,
      builder: (context, snapshot) {
        final file = _lookup != null && snapshot.data?.scheme == 'file'
            ? File.fromUri(snapshot.data!)
            : null;
        final blur = showCover ? 34.0 : 0.0;
        // Do not race the shared album cache with a second network download.
        final sources = [
          if (file != null) sizedBackdrop(FileImage(file), blur),
          if (snapshot.connectionState == ConnectionState.done || !needsFile)
            for (final url in cloudImageCandidates(
              cloudThumbnail(track.art, showCover ? 256 : 1180),
            ))
              sizedBackdrop(
                NetworkImage(url, headers: cloudImageHeaders),
                blur,
              ),
        ];
        final orbit = slot == LyricArt.orbitBackground;
        final adjustable = orbit && !syncingApp && look != null;
        final custom =
            adjustable && look.lyricArt(LyricArt.orbitBackground) != null;
        // Keep the decoded source stable across slider changes. For song art,
        // filter each cached layer before the cover crossfade.
        Widget picture(double amount) {
          final cover = BackdropPicture(
            loading: snapshot.connectionState == ConnectionState.waiting,
            image: sources.firstOrNull,
            fallbacks: sources.skip(1).toList(),
            blur: custom ? 0 : amount,
            blurKey: ValueKey(
              orbit ? 'orbit-background-blur' : 'lyric-cover-backdrop-blur',
            ),
          );
          if (!showIllustrated) return cover;
          final image = LyricArtwork(slot: slot, fallback: cover);
          if (!custom) return image;
          return ClipRect(
            child: ImageFiltered(
              key: const ValueKey('orbit-background-blur'),
              enabled: amount > .1,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: amount,
                sigmaY: amount,
                tileMode: TileMode.clamp,
              ),
              child: image,
            ),
          );
        }

        return AlbumBackdrop(
          art: widget.track.art,
          path: file?.path,
          focus: widget.focusMode,
          classicOrbit: orbit,
          illustrated: showIllustrated || showCover,
          artwork: adjustable
              ? ValueListenableBuilder<double>(
                  valueListenable: look.orbitBackgroundBlur,
                  builder: (_, amount, _) => picture(amount),
                )
              : showIllustrated || showCover
              ? picture(blur)
              : null,
          playing: widget.studio.playing,
        );
      },
    );
  }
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
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final slim = mobile || compact;
    final info = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CoverSwipe.forStudio(
          studio,
          child: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: compact ? 34 : 40,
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
      slim: slim,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final showInfo = !slim && !narrow && box.maxWidth >= 460;
        final radius = slim ? 24.0 : 38.0;
        final corners = BorderRadius.circular(radius);
        final maxWidth = slim ? (narrow ? 340.0 : 410.0) : 780.0;
        final content = Padding(
          padding: EdgeInsets.fromLTRB(
            showInfo ? 18 : (slim ? 12 : 14),
            slim ? 6 : 10,
            slim ? 8 : 10,
            slim ? 6 : 10,
          ),
          child: Row(
            children: [
              if (showInfo) ...[
                Flexible(flex: 4, fit: FlexFit.tight, child: info),
                const SizedBox(width: 14),
              ],
              Expanded(flex: 5, child: progress),
              SizedBox(width: slim ? 6 : 8),
              transport,
            ],
          ),
        );
        final Widget shell = colors.high
            ? DecoratedBox(
                key: const ValueKey('theatre-glass'),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: corners,
                  border: Border.all(color: colors.ink, width: 1.5),
                ),
                child: content,
              )
            : DecoratedBox(
                key: const ValueKey('theatre-glass'),
                decoration: BoxDecoration(
                  borderRadius: corners,
                  boxShadow: [
                    BoxShadow(
                      color:
                          (colors.dark
                                  ? const Color(0xff020308)
                                  : const Color(0xff1b2538))
                              .withValues(alpha: colors.dark ? .26 : .10),
                      blurRadius: slim ? 14 : 22,
                      offset: const Offset(0, 6),
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: corners,
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: 16,
                      sigmaY: 16,
                      tileMode: TileMode.clamp,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: corners,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: colors.dark
                              ? [
                                  colors.surface.withValues(
                                    alpha: colors.glassAlpha(.28),
                                  ),
                                  colors.paper.withValues(
                                    alpha: colors.glassAlpha(.18),
                                  ),
                                ]
                              : [
                                  white.withValues(
                                    alpha: colors.glassAlpha(.46),
                                  ),
                                  colors.surface.withValues(
                                    alpha: colors.glassAlpha(.32),
                                  ),
                                ],
                        ),
                        border: Border.all(
                          color: white.withValues(
                            alpha: colors.dark ? .20 : .58,
                          ),
                          width: .85,
                        ),
                      ),
                      child: content,
                    ),
                  ),
                ),
              );
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: shell,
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
        final mobile =
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;
        final inset = narrow ? 14.0 : 28.0;
        final immersive = scene.immersive;
        final score = TrackLyrics(
          key: ValueKey((track.id, scene)),
          studio: studio,
          track: track,
          density: switch (scene) {
            LyricScene.orbit => LyricDensity.orbit,
            LyricScene.chat => LyricDensity.chat,
            LyricScene.paper => LyricDensity.paper,
            LyricScene.snow => LyricDensity.snow,
            _ => LyricDensity.focus,
          },
          centered: true,
          chromeVisible: visible,
        );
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
                      compact ? 58 : 90,
                      narrow
                          ? 20
                          : (bounds.maxWidth - panelInset) * .115 + panelInset,
                      compact ? 60 : (mobile ? 84 : 110),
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
                  child: scene == LyricScene.snow
                      ? SnowStage(
                          key: ValueKey(track.id),
                          track: track,
                          playing: studio.playing,
                          child: score,
                        )
                      : score,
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
              right: narrow ? (mobile ? 60 : 64) : 84,
              bottom: compact ? 8 : (mobile ? 14 : 24),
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
