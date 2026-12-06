import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

import '../studio/audio_fx.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'album_backdrop.dart';
import 'audio_fx.dart';
import 'appearance.dart';
import 'cover_swipe.dart';
import 'design.dart';
import 'artist_page.dart';
import 'glass_popover.dart';
import 'lyric_view.dart';
import 'mv_player.dart';
import 'player_ambience.dart';
import 'record_widgets.dart';
import 'record_sleeve.dart';
import 'sheets.dart';
import 'window_chrome.dart';

Future<void> openFullPlayer(
  BuildContext context,
  StudioController studio,
) async {
  Future<void> fullscreen(bool value) async {
    if (Platform.isWindows) {
      try {
        await windowChannel.invokeMethod('fullscreen', value);
        WindowChrome.syncState();
      } on MissingPluginException {
        return;
      }
    }
    if (Platform.isAndroid) {
      await SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
  }

  final entering = fullscreen(true);
  try {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: motionTime(context, 300),
        reverseTransitionDuration: motionTime(context, 240),
        transitionsBuilder: (_, animation, secondary, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(
              begin: .965,
              end: 1.0,
            ).animate(animation.drive(CurveTween(curve: cleanEase))),
            child: child,
          ),
        ),
        pageBuilder: (_, animation, secondary) => _FullPlayer(studio),
      ),
    );
  } finally {
    await entering;
    await fullscreen(false);
  }
}

class _FullPlayer extends StatefulWidget {
  const _FullPlayer(this.studio);
  final StudioController studio;
  @override
  State<_FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends State<_FullPlayer> {
  static const _idleDelay = Duration(milliseconds: 1500);
  bool chrome = true;
  Timer? _idle;

  bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    _idle?.cancel();
    if (_mobile) {
      if (!chrome && mounted) setState(() => chrome = true);
      return;
    }
    _idle = Timer(_idleDelay, () {
      if (mounted && !_mobile && chrome) setState(() => chrome = false);
    });
  }

  void _wake() {
    if (!chrome) setState(() => chrome = true);
    _arm();
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  Widget _fade(BuildContext context, Widget child) {
    final visible = _mobile || chrome;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: motionTime(context, 220),
      curve: cleanEase,
      child: IgnorePointer(ignoring: !visible, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    return Listener(
      onPointerHover: (_) => _wake(),
      onPointerMove: (_) => _wake(),
      onPointerDown: (_) => _wake(),
      onPointerSignal: (_) => _wake(),
      child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.maybePop(context),
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) _wake();
          return KeyEventResult.ignored;
        },
        child: ListenableBuilder(
        listenable: studio,
        builder: (context, _) {
          final track = studio.current, colors = palette(context);
          if (track == null) return const SizedBox.shrink();
          final mobile =
              defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS;
          final orientation = MediaQuery.orientationOf(context);
          final screen = MediaQuery.sizeOf(context);
          final landscape = orientation == Orientation.landscape;
          final phoneLandscape =
              mobile && landscape && screen.shortestSide < 600;
          final fullStyle =
              AppearanceScope.of(context)?.fullVinyl ?? FullVinylStyle.classic;
          final vinylStage = fullStyle != FullVinylStyle.classic;
          // Mobile only changes fullscreen layout in landscape orientation;
          // portrait always stays on the standard portrait layout.
          final vinylActive =
              vinylStage &&
              landscape &&
              (mobile || (screen.width >= 650 && screen.height >= 410));
          final topRightVinyl = fullStyle == FullVinylStyle.topRight;
          final headingButtonFill = topRightVinyl && vinylActive
              ? colors.surface.withValues(alpha: .56)
              : null;
          final compactChrome = phoneLandscape && vinylActive;
          final heading = Row(
            children: [
              Icon(CupertinoIcons.waveform, color: colors.accent, size: 20),
              const SizedBox(width: 10),
              Text('正在播放', style: type(15, color: colors.muted)),
              const Spacer(),
              if (studio.hasLyricTranslation) ...[
                LyricTranslateButton(
                  key: const ValueKey('full-player-translate'),
                  enabled: studio.lyricTranslation,
                  size: compactChrome ? 38 : 44,
                  fill: headingButtonFill,
                  onTap: studio.toggleLyricTranslation,
                ),
                SizedBox(width: compactChrome ? 8 : 10),
              ],
              if (track.hasMv) ...[
                RoundTool(
                  key: const ValueKey('full-player-mv'),
                  label: '观看 MV',
                  icon: CupertinoIcons.play_rectangle,
                  iconSize: compactChrome ? 20 : 22,
                  size: compactChrome ? 38 : 44,
                  fill: headingButtonFill,
                  onTap: () => openSongMv(context, studio, track),
                ),
                SizedBox(width: compactChrome ? 8 : 10),
              ],
              if (studio.supportsAudioFx) ...[
                ListenableBuilder(
                  listenable: studio,
                  builder: (button, _) => RoundTool(
                    key: const ValueKey('audio-fx'),
                    label: '音效：${audioFxLabel(studio.fxPreset)}',
                    icon: CupertinoIcons.hifispeaker,
                    iconSize: compactChrome ? 20 : 22,
                    size: compactChrome ? 38 : 44,
                    fill: headingButtonFill,
                    selected: studio.fxPreset != 0,
                    onTap: () => pickAudioFx(button, studio, anchorRect(button)),
                  ),
                ),
                SizedBox(width: compactChrome ? 8 : 10),
              ],
              RoundTool(
                key: const ValueKey('exit-fullscreen'),
                label: '退出全屏',
                icon: CupertinoIcons.fullscreen_exit,
                iconSize: compactChrome ? 22 : 26,
                size: compactChrome ? 40 : 48,
                fill: headingButtonFill,
                onTap: () => Navigator.pop(context),
              ),
            ],
          );
          return GlassPage(
            color: colors.paper,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AlbumBackdrop(art: track.art),
                PlayerAmbience(playing: studio.playing),
                if (vinylActive)
                  _VinylLayer(studio: studio, track: track, style: fullStyle),
                SafeArea(
                  child: Column(
                    children: [
                      if (!phoneLandscape || vinylActive)
                        Padding(
                          padding: compactChrome
                              ? const EdgeInsets.fromLTRB(16, 4, 16, 0)
                              : const EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: _fade(context, heading),
                        ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final wide =
                                MediaQuery.orientationOf(context) ==
                                    Orientation.landscape &&
                                (mobile || box.maxWidth >= 650);
                            final low =
                                wide && (box.maxHeight < 410 || phoneLandscape);
                            final cover = LayoutBuilder(
                              builder: (context, area) {
                                final size = math.max(
                                  0.0,
                                  math.min(
                                    440.0,
                                    math.min(
                                      (area.maxWidth - 36) / 1.24,
                                      area.maxHeight -
                                          126 -
                                          MediaQuery.textScalerOf(context)
                                              .scale(49),
                                    ),
                                  ),
                                );
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (size > 12)
                                      TiltCover(
                                        track: track,
                                        studio: studio,
                                        size: size,
                                        vinyl: true,
                                      ),
                                    SizedBox(height: size < 170 ? 5 : 17),
                                    Text(
                                      track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: type(23, weight: FontWeight.w700),
                                    ),
                                    ArtistByline(track, studio),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 480,
                                      ),
                                      child: PlayerProgress(
                                        key: ValueKey(track.id),
                                        studio: studio,
                                        controlKey: 'full-progress',
                                      ),
                                    ),
                                    TransportControls(
                                      studio: studio,
                                      fullscreen: true,
                                    ),
                                  ],
                                );
                              },
                            );
                            final lyrics = TrackLyrics(
                              key: ValueKey(track.id),
                              density: low
                                  ? LyricDensity.landscape
                                  : wide
                                  ? LyricDensity.spacious
                                  : LyricDensity.standard,
                              centered: low && !vinylActive,
                              studio: studio,
                              track: track,
                            );
                            if (vinylActive) {
                              return _VinylStage(
                                studio: studio,
                                track: track,
                                lyrics: lyrics,
                                chrome: mobile || chrome,
                                style: fullStyle,
                                compact: phoneLandscape,
                              );
                            }
                            return Padding(
                              padding: EdgeInsets.fromLTRB(
                                low
                                    ? 18
                                    : wide
                                    ? 42
                                    : 10,
                                0,
                                low
                                    ? 16
                                    : wide
                                    ? 42
                                    : 10,
                                8,
                              ),
                              child: wide
                                  ? Row(
                                      children: [
                                        Expanded(
                                          flex: low ? 4 : 1,
                                          child: low
                                              ? _LandscapeDeck(
                                                  studio,
                                                  track,
                                                  compact: phoneLandscape,
                                                  showChrome: mobile || chrome,
                                                )
                                              : cover,
                                        ),
                                        SizedBox(width: low ? 16 : 38),
                                        Expanded(
                                          flex: low ? 6 : 1,
                                          child: phoneLandscape
                                              ? Column(
                                                  children: [
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            left: 14,
                                                          ),
                                                      child: _fade(
                                                        context,
                                                        heading,
                                                      ),
                                                    ),
                                                    Expanded(child: lyrics),
                                                  ],
                                                )
                                              : lyrics,
                                        ),
                                      ],
                                    )
                                  : Column(
                                      children: [
                                        _fade(
                                          context,
                                          Padding(
                                            key: const ValueKey(
                                              'portrait-song-header',
                                            ),
                                            padding: const EdgeInsets.fromLTRB(
                                              12,
                                              8,
                                              8,
                                              6,
                                            ),
                                            child: Row(
                                              children: [
                                                CoverSwipe.forStudio(
                                                  studio,
                                                  child: RecordArt(
                                                    track,
                                                    backend: studio.backend,
                                                    online: true,
                                                    size: box.maxHeight >= 560
                                                        ? 82
                                                        : 64,
                                                    radius: 18,
                                                  ),
                                                ),
                                                const SizedBox(width: 16),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        track.title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: type(
                                                          23,
                                                          weight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      ArtistByline(
                                                        track,
                                                        studio,
                                                        size: 16,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        Expanded(child: lyrics),
                                        _fade(
                                          context,
                                          Column(
                                            children: [
                                              PlayerProgress(
                                                key: ValueKey(track.id),
                                                studio: studio,
                                                controlKey: 'full-progress',
                                              ),
                                              TransportControls(
                                                studio: studio,
                                                fullscreen: true,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                            );
                          },
                        ),
                      ),
                      if (phoneLandscape)
                        _fade(
                          context,
                          Padding(
                            key: const ValueKey('landscape-transport-rail'),
                            padding: const EdgeInsets.fromLTRB(21, 0, 15, 5),
                            child: Row(
                              children: [
                                Expanded(
                                  child: PlayerProgress(
                                    key: ValueKey(track.id),
                                    studio: studio,
                                    compact: true,
                                    controlKey: 'full-progress',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TransportControls(
                                  studio: studio,
                                  fullscreen: true,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
    ),
    );
  }
}

class _LandscapeDeck extends StatelessWidget {
  const _LandscapeDeck(
    this.studio,
    this.track, {
    this.compact = false,
    this.showChrome = true,
  });
  final StudioController studio;
  final StudioTrack track;
  final bool compact, showChrome;

  Widget _fade(BuildContext context, Widget child) => AnimatedOpacity(
    opacity: showChrome ? 1 : 0,
    duration: motionTime(context, 220),
    curve: cleanEase,
    child: IgnorePointer(ignoring: !showChrome, child: child),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, space) {
            final edge = math.max(
              1.0,
              math.min(
                compact ? 260.0 : 360.0,
                math.min((space.maxWidth - 12) / 1.18, space.maxHeight - 14),
              ),
            );
            return Align(
              alignment: compact ? const Alignment(0, .35) : Alignment.center,
              child: TiltCover(
                key: const ValueKey('landscape-cover'),
                track: track,
                studio: studio,
                size: edge,
                vinyl: true,
              ),
            );
          },
        ),
      ),
      _fade(
        context,
        Padding(
          key: const ValueKey('landscape-byline'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                flex: 3,
                child: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(17, weight: FontWeight.w700),
                ),
              ),
              if (track.credit.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    '·',
                    style: type(13, color: palette(context).muted),
                  ),
                ),
                Flexible(
                  flex: 2,
                  child: ArtistByline(track, studio, size: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      if (!compact)
        _fade(
          context,
          Column(
            children: [
              PlayerProgress(
                studio: studio,
                controlKey: 'full-progress',
                key: ValueKey(track.id),
              ),
              TransportControls(studio: studio, fullscreen: true),
            ],
          ),
        ),
    ],
  );
}

/// 黑胶唱片几何：以窗口真实边缘为基准（右上样式故意溢出，由窗口裁切）。
class _VinylGeometry {
  const _VinylGeometry(this.size, this.top, this.right);
  final double size;
  final double top;
  final double right;
}

_VinylGeometry _vinylGeometry(Size screen, FullVinylStyle style) {
  final compact = screen.height < 440;
  if (style == FullVinylStyle.topRight) {
    final size = math
        .min(screen.height * (compact ? .88 : .86), screen.width * .44)
        .clamp(compact ? 180.0 : 240.0, 940.0);
    return _VinylGeometry(size, -size * .24, -size * .18);
  }
  final size = math
      .min(screen.height * (compact ? .72 : .66), screen.width * .35)
      .clamp(compact ? 170.0 : 200.0, 680.0);
  return _VinylGeometry(
    size,
    (screen.height - size) / 2 - (compact ? 4 : 12),
    math.max(compact ? 18.0 : 36.0, screen.width * (compact ? .04 : .055)),
  );
}

/// 全屏页最外层的黑胶唱片：位于内容之下，直接以窗口边缘裁切。
class _VinylLayer extends StatelessWidget {
  const _VinylLayer({
    required this.studio,
    required this.track,
    required this.style,
  });
  final StudioController studio;
  final StudioTrack track;
  final FullVinylStyle style;

  @override
  Widget build(BuildContext context) {
    final geometry = _vinylGeometry(MediaQuery.sizeOf(context), style);
    final label = style == FullVinylStyle.topRight ? .74 : .56;
    return Positioned(
      key: const ValueKey('full-vinyl-disc'),
      right: geometry.right,
      top: geometry.top,
      child: CoverSwipe.forStudio(
        studio,
        child: VinylDisc(
          key: ValueKey(track.id),
          size: geometry.size,
          playing: studio.playing,
          timeline: studio.timeline,
          label: label,
          cover: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: geometry.size * label,
            radius: 0,
          ),
        ),
      ),
    );
  }
}

/// 歌词在唱片左侧留白区内对齐排布，避免与右侧黑胶重叠或偏移。
class _VinylStage extends StatelessWidget {
  const _VinylStage({
    required this.studio,
    required this.track,
    required this.lyrics,
    required this.chrome,
    required this.style,
    this.compact = false,
  });
  final StudioController studio;
  final StudioTrack track;
  final Widget lyrics;
  final bool chrome;
  final FullVinylStyle style;
  final bool compact;

  Widget _fade(BuildContext context, Widget child) => AnimatedOpacity(
    opacity: chrome ? 1 : 0,
    duration: motionTime(context, 220),
    curve: cleanEase,
    child: IgnorePointer(ignoring: !chrome, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final geometry = _vinylGeometry(screen, style);
    final vinylLeft = screen.width - geometry.right - geometry.size;
    final topRight = style == FullVinylStyle.topRight;
    final leftMargin = compact
        ? 16.0
        : math.max(48.0, screen.width * (topRight ? .065 : .06));
    final gap = compact ? 14.0 : math.max(32.0, screen.width * .038);
    final rightReserve = math.max(
      compact ? 18.0 : 48.0,
      screen.width - vinylLeft + gap,
    );
    final laneWidth = math.max(
      compact ? 180.0 : 240.0,
      screen.width - leftMargin - rightReserve,
    );
    final readingWidth = math.min(laneWidth, 820.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: leftMargin,
              right: rightReserve,
              top: compact ? 0 : 4,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: readingWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(left: compact ? 8 : 15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fade(
                            context,
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(
                                compact ? 18 : 23,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _fade(
                            context,
                            ArtistByline(
                              track,
                              studio,
                              size: compact ? 13 : 15,
                              flush: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: compact ? 4 : 10),
                    Expanded(child: lyrics),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Compact landscape uses the shared bottom rail in _FullPlayer.
        if (!compact)
          _fade(
            context,
            Padding(
              padding: const EdgeInsets.fromLTRB(42, 0, 42, 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    children: [
                      PlayerProgress(
                        key: ValueKey(track.id),
                        studio: studio,
                        controlKey: 'full-progress',
                      ),
                      TransportControls(studio: studio, fullscreen: true),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class TiltCover extends StatelessWidget {
  const TiltCover({
    super.key,
    required this.track,
    required this.studio,
    required this.size,
    this.vinyl = false,
  });
  final StudioTrack track;
  final StudioController studio;
  final double size;
  final bool vinyl;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(right: vinyl ? size * .20 : 0),
    child: SizedBox.square(
      dimension: size,
      child: CoverSwipe.forStudio(
        studio,
        child: RecordSleeve(
          key: ValueKey(track.id),
          vinyl: vinyl,
          playing: studio.playing && studio.current?.id == track.id,
          timeline: studio.timeline,
          cover: RecordArt(
            track,
            backend: studio.backend,
            online: true,
            size: size,
            radius: 0,
          ),
        ),
      ),
    ),
  );
}
