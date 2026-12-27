import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/backend.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'artist_page.dart';
import 'cover_swipe.dart';
import 'queue_modes.dart';
import 'record_sleeve.dart';
import 'cloud_art.dart';
import 'song_tools.dart';
import 'liquid_surface.dart';
import 'sheets.dart';
import 'glass_popover.dart';
import 'full_player.dart';
import 'mv_player.dart';
import 'water_scene.dart';

class RecordArt extends StatefulWidget {
  const RecordArt(
    this.track, {
    super.key,
    required this.backend,
    this.online = false,
    this.size = 50,
    this.radius = 15,
    this.placeholder,
  });
  final StudioTrack track;
  final StudioBackend backend;
  final bool online;
  final double size, radius;
  final Widget? placeholder;
  @override
  State<RecordArt> createState() => _RecordArtState();
}

class _RecordArtState extends State<RecordArt> {
  Future<Uri?> _resolve() =>
      widget.backend.artwork(widget.track, online: widget.online);
  late Future<Uri?>? _file = _resolve();
  @override
  void didUpdateWidget(RecordArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id ||
        oldWidget.track.art != widget.track.art ||
        oldWidget.track.hasLocalCover != widget.track.hasLocalCover ||
        oldWidget.online != widget.online ||
        oldWidget.backend != widget.backend) {
      _file = _resolve();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final placeholder =
        widget.placeholder ??
        ColoredBox(
          color: colors.fill,
          child: LayoutBuilder(
            builder: (context, bounds) => Center(
              child: Icon(
                CupertinoIcons.double_music_note,
                color: colors.muted,
                size: math.min(widget.size, bounds.biggest.shortestSide) * .43,
              ),
            ),
          ),
        );
    final pixels = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(48, 1200);
    Widget from(ImageProvider provider, {Widget? fallback}) => Image(
      image: ResizeImage.resizeIfNeeded(pixels, null, provider),
      fit: BoxFit.cover,
      errorBuilder: (_, error, stack) => fallback ?? placeholder,
      frameBuilder: (context, child, frame, sync) =>
          artworkFrame(context, child, frame, sync, placeholder),
    );
    final thumbnail = widget.online
        ? cloudThumbnail(widget.track.art, pixels)
        : null;
    final remote = thumbnail == null
        ? placeholder
        : CloudArt(thumbnail, pixels: pixels, placeholder: placeholder);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: SizedBox.square(
          dimension: widget.size,
          child: FutureBuilder(
            future: _file,
            builder: (_, result) => result.data != null
                ? from(FileImage(File.fromUri(result.data!)), fallback: remote)
                : result.connectionState == ConnectionState.done
                ? remote
                : placeholder,
          ),
        ),
      ),
    );
  }
}

/// Only the large covers warm adjacent pages. The dock, rows and hidden
/// previews should never start a chain of artwork requests.
class SwipeableArt extends StatefulWidget {
  const SwipeableArt({
    super.key,
    required this.studio,
    required this.track,
    required this.size,
    this.placeholder,
    this.plain = false,
    this.vinyl = true,
  });

  final StudioController studio;
  final StudioTrack track;
  final double size;
  final Widget? placeholder;
  final bool plain, vinyl;

  @override
  State<SwipeableArt> createState() => _SwipeableArtState();
}

class _SwipeableArtState extends State<SwipeableArt> {
  Object? _warmed;

  Future<void> _warm(StudioTrack track, int pixels, Object key) async {
    try {
      final uri = await widget.studio.backend.artwork(track, online: true);
      if (!mounted || _warmed != key || uri?.scheme != 'file') return;
      await precacheImage(
        ResizeImage.resizeIfNeeded(pixels, null, FileImage(File.fromUri(uri!))),
        context,
        onError: (_, _) {},
      );
    } on Exception {
      // Normal cover loading still handles missing files and remote fallbacks.
    }
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final pixels = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(48, 1200);
    final key = (studio, widget.track.id, studio.queue, studio.mode, pixels);
    if (_warmed != key &&
        !quiet(context) &&
        TickerMode.valuesOf(context).enabled) {
      _warmed = key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _warmed != key ||
            studio.current?.id != widget.track.id) {
          return;
        }
        final next = studio.peekSkip(1);
        final previous = studio.peekSkip(-1);
        if (next != null) _warm(next, pixels, key);
        if (previous != null && previous.id != next?.id) {
          _warm(previous, pixels, key);
        }
      });
    }
    // Round, tilt and shadow each page independently. The slide moves the
    // complete sleeve, including the exposed part of the vinyl.
    final playing = studio.playing && studio.current?.id == widget.track.id;
    Widget page(StudioTrack item) {
      final image = RecordArt(
        item,
        backend: studio.backend,
        online: true,
        size: widget.size,
        radius: widget.plain ? 26 : 0,
        placeholder: item.id == widget.track.id ? widget.placeholder : null,
      );
      if (widget.plain) return PlaybackScale(playing: playing, child: image);
      return RecordSleeve(
        key: ValueKey(item.id),
        vinyl: widget.vinyl,
        playing: playing,
        timeline: studio.timeline,
        cover: image,
      );
    }

    return CoverSwipe.forStudio(
      studio,
      pageExtent: !widget.plain && widget.vinyl ? 1.32 : 1.08,
      preview: page,
      child: page(widget.track),
    );
  }
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.order,
    required this.studio,
    required this.playlist,
    this.compact = false,
    this.onlineArt = false,
    this.fm = false,
    this.numbered = false,
    this.removal,
    this.statistic,
  });
  final StudioTrack track;
  final int order;
  final StudioController studio;
  final List<StudioTrack> playlist;
  final bool compact, onlineArt, fm, numbered;
  final RowRemoval? removal;
  final String? statistic;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context), active = track.id == studio.current?.id;
    final responsiveRow = LayoutBuilder(
      builder: (context, bounds) {
        final hot = _TrackScope.hot(context);
        final compactActions = bounds.maxWidth < 470;
        final titleInk = active
            ? colors.lyricInk
            : hot
            ? Color.lerp(colors.ink, colors.lyricInk, .52)!
            : colors.ink;
        final toolInk = hot ? colors.ink : colors.muted;
        final artSize = compact ? 42.0 : (compactActions ? 44.0 : 50.0);
        final artRadius = compact ? 11.0 : (compactActions ? 11.0 : 13.0);
        final toolSize = bounds.maxWidth < 340
            ? 28.0
            : (compactActions ? 32.0 : 42.0);
        return Padding(
          padding: EdgeInsets.only(
            left: compactActions ? 4 : 8,
            right: compactActions ? 4 : 8,
            top: compact ? 1 : 3,
            bottom: compact ? 1 : 3,
          ),
          child: Row(
            children: [
              Expanded(
                child: SpringTap(
                  key: ValueKey('track-${track.id}'),
                  label:
                      '${active && studio.playing ? '暂停' : '播放'} ${track.title}，${track.credit}',
                  onTap: () => studio.toggle(track, playlist, fm: fm),
                  hint: false,
                  hoverTint: false,
                  // A fixed 3% squeeze can shift a desktop title by 15 px.
                  pressedScale: 1 - (5 / bounds.maxWidth).clamp(0.0, .025),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compactActions ? 4 : 8,
                      vertical: compact ? 6 : 8,
                    ),
                    child: Row(
                      children: [
                        if (numbered) ...[
                          SizedBox(
                            width: compactActions ? 22 : 30,
                            child: Center(
                              child: Builder(
                                builder: (context) => softSwap(
                                  context,
                                  millis: feedbackTime,
                                  child: hot
                                      ? Icon(
                                          active && studio.playing
                                              ? CupertinoIcons.pause_fill
                                              : CupertinoIcons.play_fill,
                                          key: const ValueKey('number-play'),
                                          size: 15,
                                          color: active
                                              ? colors.lyricInk
                                              : colors.ink,
                                        )
                                      : Text(
                                          '${order + 1}',
                                          key: ValueKey('number-${track.id}'),
                                          style: mono(
                                            13,
                                            color: active
                                                ? colors.accent
                                                : colors.muted,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: compactActions ? 2 : 4),
                        ],
                        _TrackCover(
                          hot: hot,
                          active: active,
                          radius: artRadius,
                          showPlay: !numbered && !active,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              RecordArt(
                                track,
                                backend: studio.backend,
                                online: onlineArt,
                                size: artSize,
                                radius: artRadius,
                              ),
                              softSwap(
                                context,
                                child: !active
                                    ? const SizedBox.shrink()
                                    : Container(
                                        width: artSize,
                                        height: artSize,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: const Color(0x66000000),
                                          borderRadius: BorderRadius.circular(
                                            artRadius,
                                          ),
                                        ),
                                        child: softSwap(
                                          context,
                                          millis: feedbackTime,
                                          child:
                                              studio.playing && !quiet(context)
                                              ? RepaintBoundary(
                                                  key: const ValueKey(
                                                    'playing-meter',
                                                  ),
                                                  child: CustomPaint(
                                                    size: const Size(20, 20),
                                                    painter: _PlayingMeter(
                                                      studio.timeline,
                                                    ),
                                                  ),
                                                )
                                              : Icon(
                                                  key: ValueKey(studio.playing),
                                                  studio.playing
                                                      ? CupertinoIcons.waveform
                                                      : CupertinoIcons
                                                            .play_fill,
                                                  color: white,
                                                  size: 20,
                                                ),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: compactActions ? 8 : 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: AnimatedDefaultTextStyle(
                                      duration: motionTime(
                                        context,
                                        stateDuration,
                                      ),
                                      curve: stateEase,
                                      style: type(
                                        compact ? 15 : 16,
                                        color: titleInk,
                                        weight: FontWeight.w600,
                                      ),
                                      child: Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  if (track.hasMv) ...[
                                    const SizedBox(width: 6),
                                    MvBadge(
                                      key: ValueKey('mv-${track.id}'),
                                      track: track,
                                      compact: compact,
                                      onTap: () =>
                                          openSongMv(context, studio, track),
                                    ),
                                  ],
                                ],
                              ),
                              ArtistByline(
                                track,
                                studio,
                                size: compact ? 12 : 13,
                                flush: true,
                              ),
                              if (statistic != null)
                                Text(
                                  statistic!,
                                  maxLines: 1,
                                  style: mono(11, color: colors.muted),
                                ),
                            ],
                          ),
                        ),
                        if (!compact &&
                            !compactActions &&
                            track.duration > Duration.zero)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              clockText(track.duration),
                              style: mono(12, color: colors.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Builder(
                builder: (button) => RoundTool(
                  key: ValueKey('more-${track.id}'),
                  label: '更多操作 ${track.title}',
                  icon: CupertinoIcons.ellipsis,
                  iconSize: compactActions ? 17 : 19,
                  size: toolSize,
                  color: toolInk,
                  onTap: () => songTools(
                    context,
                    studio,
                    track,
                    anchorRect(button),
                    removal: removal,
                  ),
                ),
              ),
              SizedBox(width: compactActions ? 2 : 8),
              RoundTool(
                key: ValueKey('play-next-${track.id}'),
                label: active ? '正在播放' : '下一首播放',
                icon: CupertinoIcons.text_insert,
                iconSize: compactActions ? 16 : 18,
                size: toolSize,
                color: toolInk,
                onTap: active ? null : () => studio.playNext(track),
              ),
              SizedBox(width: compactActions ? 2 : 8),
              ListenableBuilder(
                listenable: studio,
                builder: (context, _) {
                  final currentLike = studio.liked(track);
                  return RoundTool(
                    key: ValueKey('heart-${track.id}'),
                    label: '${currentLike ? '取消喜欢' : '喜欢'} ${track.title}',
                    icon: currentLike
                        ? CupertinoIcons.heart_fill
                        : CupertinoIcons.heart,
                    iconSize: compactActions ? 17 : 21,
                    size: toolSize,
                    color: currentLike ? colors.accent : toolInk,
                    selected: currentLike,
                    onTap: () => studio.toggleFavorite(track),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
    return GestureDetector(
      onSecondaryTapUp: (details) {
        final anchor = details.globalPosition & const Size(1, 1);
        songTools(context, studio, track, anchor, removal: removal);
      },
      onLongPressStart: (details) {
        final anchor = details.globalPosition & const Size(1, 1);
        songTools(context, studio, track, anchor, removal: removal);
      },
      child: _TrackHover(
        active: active,
        compact: compact,
        child: responsiveRow,
      ),
    );
  }
}

class _TrackCover extends StatelessWidget {
  const _TrackCover({
    required this.hot,
    required this.active,
    required this.showPlay,
    required this.radius,
    required this.child,
  });

  final bool hot, active, showPlay;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = quiet(context);
    final corners = BorderRadius.circular(radius);
    return TweenAnimationBuilder<double>(
      tween: Tween(
        end: hot
            ? 1
            : active
            ? .38
            : 0,
      ),
      duration: motionTime(context, hot ? 155 : 205),
      curve: cleanEase,
      child: child,
      builder: (context, value, cover) {
        final lift = still ? 0.0 : value;
        return Transform(
          key: const ValueKey('track-cover'),
          alignment: Alignment.center,
          transformHitTests: false,
          transform: Matrix4.identity()
            ..translateByDouble(0, -1.6 * lift, 0, 1)
            ..rotateZ(-.045 * lift)
            ..scaleByDouble(1 + .078 * lift, 1 + .078 * lift, 1, 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: corners,
              boxShadow: value == 0
                  ? null
                  : [
                      BoxShadow(
                        blurRadius: 9 * value,
                        offset: Offset(0, 4 * value),
                        color: const Color(0xff000000)
                            .withValues(alpha: .23 * value),
                      ),
                    ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                cover!,
                if (showPlay && value > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: corners,
                          color: const Color(0xff000000)
                              .withValues(alpha: .28 * value),
                        ),
                        child: Transform.translate(
                          offset: opticalIconOffset(
                            CupertinoIcons.play_fill,
                            19,
                          ),
                          child: Icon(
                            CupertinoIcons.play_fill,
                            size: 19,
                            color: white.withValues(alpha: value),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Decorative playback indicator. It follows the existing clock and never
/// requests frames of its own or rebuilds a song row.
class _PlayingMeter extends CustomPainter {
  _PlayingMeter(this.clock) : super(repaint: clock);
  final ValueNotifier<Timeline> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value.position.inMilliseconds / 1000;
    final paint = Paint()
      ..color = white
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 5; i++) {
      final envelope = .68 + .32 * math.cos((i - 2) * 1.25);
      final half =
          1.4 + envelope * (4.4 + 2.3 * math.sin(t * (5.2 + i * .7) + i * 2));
      final x = size.width * (i + .5) / 5;
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PlayingMeter oldDelegate) => clock != oldDelegate.clock;
}

class _TrackHover extends StatefulWidget {
  const _TrackHover({
    required this.active,
    required this.compact,
    required this.child,
  });
  final bool active, compact;
  final Widget child;
  @override
  State<_TrackHover> createState() => _TrackHoverState();
}

class _TrackHoverState extends State<_TrackHover> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final active = widget.active;
    final inset = widget.compact ? 2.0 : 3.0;
    final tint = active && !colors.high ? colors.accent : colors.ink;
    final strength = active
        ? (hovered ? .13 : .092)
        : hovered
        ? (colors.dark ? .078 : .048)
        : 0.0;
    // Keep the whole row interactive, including the gap between paint bounds.
    // The cover only moves in paint. Action targets stay fixed.
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Stack(
        children: [
          Positioned.fill(
            top: inset,
            bottom: inset,
            child: IgnorePointer(
              child: AnimatedContainer(
                key: const ValueKey('track-surface'),
                duration: motionTime(context, hovered ? 105 : feedbackTime),
                curve: cleanEase,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      tint.withValues(alpha: strength),
                      tint.withValues(
                        alpha: active ? strength * .24 : strength,
                      ),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(widget.compact ? 12 : 15),
                  border: colors.high && hovered
                      ? Border.all(color: colors.ink)
                      : null,
                ),
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  key: const ValueKey('track-marker'),
                  duration: motionTime(context, 190),
                  curve: cleanEase,
                  width: 3,
                  height: active ? (widget.compact ? 19 : 25) : 0,
                  decoration: BoxDecoration(
                    color: colors.lyricInk,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
          _TrackScope(hovered: hovered, child: widget.child),
        ],
      ),
    );
  }
}

class _TrackScope extends InheritedWidget {
  const _TrackScope({required this.hovered, required super.child});
  final bool hovered;
  static bool hot(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TrackScope>()?.hovered ??
      false;
  @override
  bool updateShouldNotify(_TrackScope oldWidget) =>
      hovered != oldWidget.hovered;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: type(22, weight: FontWeight.w700)),
        ),
      ),
      ?trailing,
    ],
  );
}

class EmptyShelf extends StatelessWidget {
  const EmptyShelf({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onTap,
  });
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 14),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: palette(context).muted, size: 32),
        const SizedBox(height: 12),
        Text(
          text,
          style: type(16, color: palette(context).muted),
          textAlign: TextAlign.center,
        ),
        if (action != null) ...[
          const SizedBox(height: 14),
          ActionPill(action!, onTap: onTap),
        ],
      ],
    ),
  );
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.studio,
    this.onOpen,
    this.scene,
    this.docked = false,
    this.attachedBottom = false,
  });

  static const mobileMaxWidth = 470.0;
  final StudioController studio;
  final VoidCallback? onOpen;
  final WaterSceneLink? scene;
  final bool docked, attachedBottom;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: openPlayerSheetCount(context),
    builder: (context, openSheets, _) {
      final current = studio.current;
      if (current == null) return const SizedBox.shrink();
      // Keep the decoded disc, rotation and playback state across the flight.
      return Offstage(
        offstage: openSheets > 0,
        child: ExcludeFocus(
          excluding: openSheets > 0,
          child: TickerMode(
            enabled: openSheets == 0,
            child: _buildPlayer(context, current),
          ),
        ),
      );
    },
  );

  Widget _buildPlayer(BuildContext context, StudioTrack current) {
    final colors = palette(context);
    return LiquidSurface.player(
      key: const ValueKey('mini-glass'),
      scene: docked ? null : scene,
      radius: attachedBottom ? 42 : 999,
      bottomFlat: attachedBottom,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = !docked && box.maxWidth >= 504;
          final spacious =
              wide &&
              box.maxWidth >= 730 &&
              MediaQuery.textScalerOf(context).scale(12) < 17;
          final roomForNext = box.maxWidth >= (docked ? 240 : 420);
          final buttonSize = wide ? 36.0 : 34.0;
          Widget tool(
            String id,
            String label,
            IconData icon,
            void Function(BuildContext, Rect) tap,
          ) => Builder(
            builder: (button) => RoundTool(
              key: ValueKey('mini-$id'),
              size: buttonSize,
              iconSize: wide ? 18 : 17,
              label: label,
              icon: icon,
              onTap: () => tap(context, anchorRect(button)),
            ),
          );
          final disc = RepaintBoundary(
            key: const ValueKey('mini-cover'),
            child: _SpinningDisc(
              key: ValueKey(current.id),
              studio: studio,
              track: current,
              size: wide ? 44 : 42,
            ),
          );
          final meta = box.maxWidth >= 204
              ? Expanded(
                  child: softSwap(
                    context,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      key: ValueKey(current.id),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                studio.trial
                                    ? '试听 · ${current.title}'
                                    : current.title,
                                key: const ValueKey('mini-title'),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: type(
                                  wide ? 15 : 14.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (wide && current.hasMv) ...[
                              const SizedBox(width: 6),
                              MvBadge(
                                key: const ValueKey('mini-mv'),
                                track: current,
                                compact: true,
                                onTap: () =>
                                    openSongMv(context, studio, current),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 1),
                        ArtistByline(
                          current,
                          studio,
                          key: const ValueKey('mini-artist'),
                          fadeOverflow: true,
                          size: 12,
                          flush: true,
                        ),
                      ],
                    ),
                  ),
                )
              : null;
          final recordContent = wide
              ? Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    CoverSwipe.forStudio(studio, child: disc),
                    if (meta != null) ...[const SizedBox(width: 10), meta],
                  ],
                )
              : CoverSwipe.forStudio(
                  studio,
                  child: Row(
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      disc,
                      if (meta != null) ...[const SizedBox(width: 10), meta],
                    ],
                  ),
                );
          final record = SpringTap(
            key: const ValueKey('open-player'),
            pressedScale: .99,
            hoverTint: false,
            label: '展开播放器，${current.title}',
            onTap:
                onOpen ??
                () => openPlayer(
                  context,
                  studio,
                  scene: SceneScope.maybeOf(context) ?? scene,
                  origin: anchorRect(context),
                  sourceParts: quiet(context)
                      ? null
                      : PlayerSource.capture(context),
                ),
            hint: false,
            child: recordContent,
          );
          final progress = RepaintBoundary(
            child: PlayerProgress(
              key: ValueKey(current.id),
              studio: studio,
              compact: true,
              slim: !wide,
              controlKey: 'mini-progress',
              followSamples: false,
            ),
          );
          final queue = tool(
            'queue',
            '播放队列',
            CupertinoIcons.music_note_list,
            (context, anchor) => openQueuePopover(context, anchor, studio),
          );
          final more = tool(
            'more',
            '更多',
            CupertinoIcons.ellipsis,
            (context, anchor) => songTools(
              context,
              studio,
              current,
              anchor,
              playbackOptions: true,
              fullscreen: () => openFullPlayer(context, studio),
            ),
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(
              attachedBottom ? (wide ? 26 : 18) : (wide ? 18 : 10),
              attachedBottom ? 8 : (wide ? 6 : 7),
              attachedBottom ? (wide ? 26 : 18) : (wide ? 16 : 10),
              attachedBottom ? (wide ? 11 : 10) : (wide ? 4 : 2),
            ),
            child: !wide
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(child: record),
                          const SizedBox(width: 8),
                          RoundTool(
                            key: const ValueKey('mini-play'),
                            label: studio.playing ? '暂停播放' : '继续播放',
                            size: 36,
                            iconSize: 18,
                            fill: colors.ink,
                            color: colors.paper,
                            icon: studio.playing
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_fill,
                            onTap: studio.togglePlayback,
                          ),
                          if (roomForNext) ...[
                            const SizedBox(width: 2),
                            RoundTool(
                              key: const ValueKey('mini-next'),
                              label: '下一首',
                              size: buttonSize,
                              iconSize: 16,
                              icon: CupertinoIcons.forward_end_fill,
                              onTap: studio.canSkip(1)
                                  ? () => studio.skip(1)
                                  : null,
                            ),
                          ],
                          if (!docked) ...[
                            const SizedBox(width: 4),
                            queue,
                            const SizedBox(width: 2),
                            more,
                          ],
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: progress,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(flex: spacious ? 3 : 1, child: record),
                      Expanded(
                        flex: spacious ? 5 : 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 5),
                            TransportControls(
                              studio: studio,
                              compact: true,
                              dock: true,
                            ),
                            if (spacious)
                              Row(
                                children: [
                                  _Clock(
                                    studio,
                                    key: const ValueKey('mini-elapsed'),
                                    elapsed: true,
                                  ),
                                  Expanded(child: progress),
                                  _Clock(
                                    studio,
                                    key: const ValueKey('mini-duration'),
                                    elapsed: false,
                                  ),
                                ],
                              )
                            else
                              progress,
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        flex: spacious ? 3 : 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: spacious
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          spacing: 6,
                          children: [
                            tool(
                              'fullscreen',
                              '全屏播放',
                              CupertinoIcons.fullscreen,
                              (context, _) => openFullPlayer(context, studio),
                            ),
                            queue,
                            VolumeButton(
                              studio: studio,
                              id: 'mini',
                              size: buttonSize,
                            ),
                            more,
                          ],
                        ),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

/// Rebuild labels only when the displayed second changes.
class _Clock extends StatefulWidget {
  const _Clock(this.studio, {super.key, required this.elapsed});
  final StudioController studio;
  final bool elapsed;
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late int seconds = readSeconds();
  int readSeconds() {
    final value = widget.studio.timeline.value;
    return (widget.elapsed ? value.position : value.total).inSeconds;
  }

  void updateClock() {
    final next = readSeconds();
    if (next != seconds) setState(() => seconds = next);
  }

  @override
  void initState() {
    super.initState();
    widget.studio.timeline.addListener(updateClock);
  }

  @override
  void didUpdateWidget(_Clock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio != widget.studio) {
      oldWidget.studio.timeline.removeListener(updateClock);
      widget.studio.timeline.addListener(updateClock);
    }
    seconds = readSeconds();
  }

  @override
  void dispose() {
    widget.studio.timeline.removeListener(updateClock);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 48,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: widget.elapsed
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: Text(
          clockText(Duration(seconds: seconds)),
          style: mono(11, color: palette(context).muted),
        ),
      ),
    ),
  );
}

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.studio,
    this.compact = false,
    this.fullscreen = false,
    this.dock = false,
    this.previous = true,
    this.slim = false,
  });
  final StudioController studio;
  final bool compact, fullscreen, dock, previous, slim;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final size = fullscreen
            ? (slim ? 32.0 : (compact ? 44.0 : 48.0))
            : compact
            ? dock
                  ? 36.0
                  : 32.0
            : 44.0,
        icon = fullscreen
            ? (slim ? 14.5 : (compact ? 17.0 : 24.0))
            : compact
            ? 16.0
            : 21.0;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: fullscreen && !compact
            ? 12
            : slim
            ? 4
            : compact
            ? 6
            : 8,
        children: [
          if (previous)
            RoundTool(
              key: dock ? const ValueKey('mini-previous') : null,
              label: '上一首',
              size: size,
              iconSize: icon,
              icon: CupertinoIcons.backward_end_fill,
              onTap: studio.canSkip(-1) ? () => studio.skip(-1) : null,
            ),
          RoundTool(
            key: dock ? const ValueKey('mini-play') : null,
            label: studio.playing ? '暂停播放' : '继续播放',
            size: size,
            iconSize: icon + (slim ? 2 : 3),
            fill: fullscreen || dock ? colors.ink : null,
            color: fullscreen || dock ? colors.paper : null,
            icon: studio.playing
                ? CupertinoIcons.pause_fill
                : CupertinoIcons.play_fill,
            onTap: studio.togglePlayback,
          ),
          RoundTool(
            key: dock ? const ValueKey('mini-next') : null,
            label: '下一首',
            size: size,
            iconSize: icon,
            icon: CupertinoIcons.forward_end_fill,
            onTap: studio.canSkip(1) ? () => studio.skip(1) : null,
          ),
        ],
      ),
    );
  }
}

class _SpinningDisc extends StatelessWidget {
  const _SpinningDisc({
    super.key,
    required this.studio,
    required this.track,
    this.size = 44,
  });
  final StudioController studio;
  final StudioTrack track;
  final double size;
  @override
  Widget build(BuildContext context) => PlaybackScale(
    playing: studio.playing,
    paused: .86,
    child: Stack(
      alignment: Alignment.center,
      children: [
        RecordRotation(
          playing: studio.playing,
          timeline: studio.timeline,
          periodMs: 18000,
          followSamples: false,
          rotationKey: const ValueKey('disc-angle'),
          child: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: size,
            radius: size / 2,
          ),
        ),
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette(context).paper,
            border: Border.all(width: 1.2, color: const Color(0xaaffffff)),
          ),
        ),
      ],
    ),
  );
}
