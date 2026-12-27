import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

import '../studio/controller.dart';
import '../studio/track.dart';
import 'album_backdrop.dart';
import 'appearance.dart';
import 'cover_swipe.dart';
import 'design.dart';
import 'dynamic_island.dart';
import 'glass_popover.dart' show anchorRect;
import 'queue_modes.dart' show openQueuePopover;
import 'artist_page.dart';
import 'lyric_view.dart';
import 'lyric_artwork.dart';
import 'mv_player.dart';
import 'player_ambience.dart';
import 'record_widgets.dart';
import 'record_sleeve.dart';
import 'sheets.dart';
import 'window_chrome.dart';

part 'focus_stage.dart';
part 'stage_panel.dart';

Future<void> openFullPlayer(
  BuildContext context,
  StudioController studio,
) async {
  Future<void> fullscreen(bool value) async {
    if (Platform.isWindows) {
      if (value) DynamicIslandBridge.instance.setFullscreen(true);
      try {
        await windowChannel.invokeMethod('fullscreen', value);
        WindowChrome.syncState();
      } on MissingPluginException {
        if (value) DynamicIslandBridge.instance.setFullscreen(false);
        return;
      } catch (_) {
        if (value) DynamicIslandBridge.instance.setFullscreen(false);
        rethrow;
      }
      if (!value) {
        DynamicIslandBridge.instance.setFullscreen(false);
      }
    }
    if (Platform.isAndroid) {
      await SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
  }

  final desktopFrame =
      Platform.isWindows && defaultTargetPlatform == TargetPlatform.windows;
  Size? stage;
  final route = PageRouteBuilder<void>(
    settings: const RouteSettings(name: 'aonia/full-player'),
    allowSnapshotting: false,
    transitionDuration: motionTime(context, 365),
    reverseTransitionDuration: motionTime(context, 240),
    transitionsBuilder: (context, animation, secondary, child) {
      if (quiet(context)) return child;
      return FadeTransition(
        opacity: animation.drive(
          CurveTween(
            // Leave the player opaque for the first few frames of a Windows
            // restore. The workspace is already laid out when it becomes visible.
            curve: desktopFrame && animation.status == AnimationStatus.reverse
                ? const Interval(0, .82, curve: Curves.easeInOutCubic)
                : Curves.easeInOutCubic,
          ),
        ),
        child: ScaleTransition(
          key: const ValueKey('fullscreen-entrance'),
          alignment: const Alignment(0, .75),
          scale: Tween(
            begin: .965,
            end: 1.0,
          ).animate(animation.drive(CurveTween(curve: cleanEase))),
          child: child,
        ),
      );
    },
    pageBuilder: (_, animation, secondary) {
      final player = _FullPlayer(studio);
      if (!desktopFrame) return player;
      // Keep the same render tree and aspect ratio while Windows shrinks the
      // view. Reflowing a landscape deck to portrait mid-fade flashes an
      // entirely different layout. A live viewport also retains video/lyrics.
      return LayoutBuilder(
        builder: (context, box) {
          if (box.biggest.isEmpty) return const SizedBox.shrink();
          if (stage == null || animation.status != AnimationStatus.reverse) {
            stage = box.biggest;
          }
          return FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox.fromSize(
              size: stage,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: stage),
                child: player,
              ),
            ),
          );
        },
      );
    },
  );
  final entering = fullscreen(true);
  try {
    await Navigator.of(context).push(route);
    if (!desktopFrame) await route.completed;
  } finally {
    // Restore the HWND while the player still covers the workspace. Waiting
    // until disposal would display the library at monitor size, then resize it.
    await entering;
    await fullscreen(false);
  }
  if (desktopFrame) await route.completed;
}

Widget _stageChrome(BuildContext context, bool visible, Widget child) =>
    ExcludeFocus(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: motionTime(context, visible ? 240 : 540),
          curve: Curves.easeInOutCubic,
          opacity: visible ? 1 : 0,
          child: child,
        ),
      ),
    );

class _FullPlayer extends StatefulWidget {
  const _FullPlayer(this.studio);
  final StudioController studio;
  @override
  State<_FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends State<_FullPlayer> {
  static const _idleDelay = Duration(milliseconds: 2600);
  bool chrome = true;
  LyricScene? _localScene;
  Brightness? _localTone;
  LyricScene get scene =>
      AppearanceScope.of(context)?.lyricScene ??
      _localScene ??
      LyricScene.classic;
  bool get focusMode => scene != LyricScene.classic;
  Brightness? get tone {
    final look = AppearanceScope.of(context);
    return look == null ? _localTone : look.lyricTone;
  }

  bool panel = false;
  String? timingFor;
  bool get timing =>
      panel && timingFor != null && timingFor == widget.studio.current?.id;

  void _toggleTiming() {
    setState(() => timingFor = timing ? null : widget.studio.current?.id);
    _wake();
  }

  void _nudge(int delta) {
    final studio = widget.studio;
    if (!timing || studio.switchingTrack) return;
    studio.setLyricOffset(studio.lyricOffsetMs + delta);
  }

  void _close() {
    if (ModalRoute.isCurrentOf(context) == true) Navigator.pop(context);
  }

  void _changeScene(LyricScene next) {
    AppearanceScope.of(context)?.setLyricScene(next);
    setState(() => _localScene = next);
    _syncIdlePolicy();
    _wake();
  }

  void _changeTone(Brightness? next) {
    AppearanceScope.of(context)?.setLyricTone(next);
    setState(() => _localTone = next);
    _wake();
  }

  void _panel() {
    setState(() {
      panel = !panel;
      timingFor = null;
    });
    _wake();
  }

  bool queueOpen = false;

  Future<void> _showQueue(BuildContext button) async {
    if (queueOpen) return;
    queueOpen = true;
    _idle?.cancel();
    try {
      await openQueuePopover(button, anchorRect(button), widget.studio);
    } finally {
      queueOpen = false;
      if (mounted) _wake();
    }
  }

  bool holdChrome = false;
  final pointers = <int>{};
  Timer? _idle;

  bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncIdlePolicy();
  }

  void _syncIdlePolicy() {
    final keepVisible = MediaQuery.accessibleNavigationOf(context);
    // Theme, text metrics and the root media query can change during playback.
    // Only input and actual accessibility changes restart the idle countdown.
    if (holdChrome == keepVisible && _idle != null) return;
    holdChrome = keepVisible;
    if (holdChrome) chrome = true;
    _arm();
  }

  void _toggleFocus() {
    _changeScene(focusMode ? LyricScene.classic : LyricScene.focus);
  }

  void _arm() {
    _idle?.cancel();
    if (panel || queueOpen || holdChrome || pointers.isNotEmpty) return;
    _idle = Timer(_idleDelay, () {
      if (mounted && chrome) setState(() => chrome = false);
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

  Widget _fade(BuildContext context, Widget child) =>
      _stageChrome(context, chrome, child);

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerHover: (_) => _wake(),
      onPointerMove: (_) => _wake(),
      onPointerDown: (event) {
        pointers.add(event.pointer);
        _wake();
      },
      onPointerUp: (event) {
        pointers.remove(event.pointer);
        _arm();
      },
      onPointerCancel: (event) {
        pointers.remove(event.pointer);
        _arm();
      },
      onPointerSignal: (_) => _wake(),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyL): _toggleFocus,
          const SingleActivator(LogicalKeyboardKey.keyT): _panel,
          if (timing) ...{
            const SingleActivator(LogicalKeyboardKey.bracketLeft): () =>
                _nudge(-100),
            const SingleActivator(LogicalKeyboardKey.bracketRight): () =>
                _nudge(100),
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (timing) {
              _toggleTiming();
            } else if (panel) {
              _panel();
            } else {
              _close();
            }
          },
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) _wake();
            return KeyEventResult.ignored;
          },
          child: CupertinoTheme(
            data: CupertinoTheme.of(context).copyWith(
              brightness:
                  tone ??
                  (scene == LyricScene.snow
                      ? Brightness.dark
                      : CupertinoTheme.brightnessOf(context)),
            ),
            child: Builder(
              builder: (context) => DefaultTextStyle(
                style: type(16, color: palette(context).ink),
                child: ListenableBuilder(
                  listenable: studio,
                  builder: (context, _) {
                    final track = studio.current, colors = palette(context);
                    if (track == null) return const SizedBox.shrink();
                    final mobile = _mobile;
                    final orientation = MediaQuery.orientationOf(context);
                    final screen = MediaQuery.sizeOf(context);
                    final panelInset = panel && !mobile && screen.width >= 960
                        ? _ThemePanel.width + 28
                        : 0.0;
                    final landscape = orientation == Orientation.landscape;
                    final phoneLandscape =
                        mobile && landscape && screen.shortestSide < 600;
                    final stageHeight =
                        screen.height - MediaQuery.paddingOf(context).vertical;
                    final fullStyle =
                        AppearanceScope.of(context)?.fullVinyl ??
                        FullVinylStyle.classic;
                    final vinylStage = fullStyle != FullVinylStyle.classic;
                    // Mobile only changes fullscreen layout in landscape orientation;
                    // portrait always stays on the standard portrait layout.
                    final vinylActive =
                        vinylStage &&
                        landscape &&
                        (mobile ||
                            (screen.width >= 650 && screen.height >= 410));
                    final topRightVinyl = fullStyle == FullVinylStyle.topRight;
                    final headingButtonFill =
                        topRightVinyl && vinylActive && !focusMode
                        ? colors.surface.withValues(alpha: .56)
                        : null;
                    final compactChrome =
                        phoneLandscape ||
                        screen.width < 520 ||
                        screen.height < 460;
                    final themeButton = RoundTool(
                      key: const ValueKey('theme-rail-button'),
                      label: '歌词主题 (T)',
                      icon: CupertinoIcons.slider_horizontal_3,
                      size: compactChrome ? 38 : 44,
                      iconSize: compactChrome ? 19 : 21,
                      fill: headingButtonFill,
                      onTap: _panel,
                    );
                    final heading = Row(
                      children: [
                        if (focusMode && scene != LyricScene.snow)
                          Expanded(
                            child: _StageCredit(track, compact: compactChrome),
                          )
                        else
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
                        themeButton,
                        SizedBox(width: compactChrome ? 6 : 10),
                        RoundTool(
                          key: const ValueKey('exit-fullscreen'),
                          label: '退出全屏',
                          icon: CupertinoIcons.fullscreen_exit,
                          iconSize: compactChrome ? 22 : 26,
                          size: compactChrome ? 44 : 48,
                          fill: headingButtonFill,
                          onTap: _close,
                        ),
                      ],
                    );
                    return GlassPage(
                      color: colors.paper,
                      allowBackground: false,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (scene == LyricScene.snow)
                            ColoredBox(
                              color: colors.dark
                                  ? (colors.antiGhosting
                                        ? colors.paper
                                        : const Color(0xff000000))
                                  : const Color(0xfffaf8fc),
                            )
                          else
                            _StageBackdrop(
                              studio: studio,
                              track: track,
                              focusMode: focusMode,
                              blurCover:
                                  scene == LyricScene.classic ||
                                  scene == LyricScene.focus,
                              background: scene.background,
                            ),
                          if (!focusMode)
                            PlayerAmbience(playing: studio.playing),
                          if (vinylActive && !focusMode)
                            _VinylLayer(
                              studio: studio,
                              track: track,
                              style: fullStyle,
                            ),
                          SafeArea(
                            child: softSwap(
                              context,
                              expand: true,
                              millis: 240,
                              lift: true,
                              child: focusMode
                                  ? _FocusStage(
                                      key: const ValueKey('focus-stage'),
                                      panelInset: panelInset,
                                      studio: studio,
                                      track: track,
                                      heading: heading,
                                      scene: scene,
                                      visible: chrome,
                                    )
                                  : Column(
                                      key: const ValueKey('standard-stage'),
                                      children: [
                                        if (!phoneLandscape || vinylActive)
                                          Padding(
                                            padding: EdgeInsets.fromLTRB(
                                              screen.width < 655 ? 14 : 28,
                                              screen.height < 460 ? 4 : 14,
                                              screen.width < 655 ? 14 : 28,
                                              0,
                                            ),
                                            child: _fade(context, heading),
                                          ),
                                        Expanded(
                                          child: LayoutBuilder(
                                            builder: (context, box) {
                                              final wide =
                                                  MediaQuery.orientationOf(
                                                        context,
                                                      ) ==
                                                      Orientation.landscape &&
                                                  (mobile ||
                                                      box.maxWidth >= 650);
                                              final low =
                                                  wide &&
                                                  (box.maxHeight < 410 ||
                                                      phoneLandscape);
                                              final cover = LayoutBuilder(
                                                builder: (context, area) {
                                                  final size = math.max(
                                                    0.0,
                                                    math.min(
                                                      420.0,
                                                      math.min(
                                                        (area.maxWidth - 40) /
                                                            1.24,
                                                        area.maxHeight -
                                                            92 -
                                                            MediaQuery.textScalerOf(
                                                              context,
                                                            ).scale(52),
                                                      ),
                                                    ),
                                                  );
                                                  return Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      if (size > 12)
                                                        DecoratedBox(
                                                          decoration: BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            boxShadow:
                                                                colors.high
                                                                ? null
                                                                : [
                                                                    BoxShadow(
                                                                      color: colors.accent.withValues(
                                                                        alpha:
                                                                            colors.dark
                                                                            ? .22
                                                                            : .14,
                                                                      ),
                                                                      blurRadius:
                                                                          size *
                                                                          .28,
                                                                      spreadRadius:
                                                                          -size *
                                                                          .08,
                                                                    ),
                                                                  ],
                                                          ),
                                                          child: TiltCover(
                                                            track: track,
                                                            studio: studio,
                                                            size: size,
                                                            vinyl: true,
                                                          ),
                                                        ),
                                                      SizedBox(
                                                        height: size < 170
                                                            ? 10
                                                            : 22,
                                                      ),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                              maxWidth: 460,
                                                            ),
                                                        child: Column(
                                                          children: [
                                                            Text(
                                                              track.title,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              style:
                                                                  type(
                                                                    27,
                                                                    color: colors
                                                                        .ink,
                                                                    weight:
                                                                        FontWeight
                                                                            .w700,
                                                                    height:
                                                                        1.24,
                                                                  ).copyWith(
                                                                    letterSpacing:
                                                                        -.3,
                                                                  ),
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            ArtistByline(
                                                              track,
                                                              studio,
                                                              size: 15,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  );
                                                },
                                              );
                                              final look = AppearanceScope.of(
                                                context,
                                              );
                                              final classicTilt =
                                                  _useClassicTilt(context);
                                              final lyrics = _ClassicLyricLane(
                                                margin:
                                                    look?.classicMargin ?? 0,
                                                wide:
                                                    wide &&
                                                    !low &&
                                                    !vinylActive,
                                                child: TrackLyrics(
                                                  key: ValueKey(track.id),
                                                  density: low
                                                      ? LyricDensity.landscape
                                                      : wide
                                                      ? LyricDensity.spacious
                                                      : LyricDensity.standard,
                                                  centered: low && !vinylActive,
                                                  studio: studio,
                                                  track: track,
                                                  classicTilt: classicTilt,
                                                  classicMirror: vinylActive,
                                                  classicGlow:
                                                      look?.classicGlow ?? true,
                                                ),
                                              );
                                              if (vinylActive) {
                                                return _VinylStage(
                                                  studio: studio,
                                                  track: track,
                                                  lyrics: lyrics,
                                                  chrome: chrome,
                                                  style: fullStyle,
                                                  compact: phoneLandscape,
                                                );
                                              }
                                              return AnimatedPadding(
                                                duration: motionTime(
                                                  context,
                                                  310,
                                                ),
                                                curve: cleanEase,
                                                padding: EdgeInsets.fromLTRB(
                                                  low
                                                      ? 18
                                                      : wide
                                                      ? 36
                                                      : 10,
                                                  0,
                                                  (low
                                                          ? 16.0
                                                          : wide
                                                          ? 36.0
                                                          : 10.0) +
                                                      (screen.width >= 1100
                                                          ? panelInset
                                                          : 0),
                                                  8,
                                                ),
                                                child: wide
                                                    ? Row(
                                                        children: [
                                                          Expanded(
                                                            flex: low
                                                                ? 4
                                                                : (box.maxWidth <
                                                                          560
                                                                      ? 50
                                                                      : 46),
                                                            child: low
                                                                ? _LandscapeDeck(
                                                                    studio,
                                                                    track,
                                                                    stageHeight: phoneLandscape ? stageHeight : null,
                                                                    showChrome:
                                                                        chrome,
                                                                  )
                                                                : cover,
                                                          ),
                                                          SizedBox(
                                                            width: low
                                                                ? 16
                                                                : (box.maxWidth <
                                                                          560
                                                                      ? 22
                                                                      : 28),
                                                          ),
                                                          Expanded(
                                                            flex: low
                                                                ? 6
                                                                : (box.maxWidth <
                                                                          560
                                                                      ? 50
                                                                      : 55),
                                                            child:
                                                                phoneLandscape
                                                                ? Column(
                                                                    children: [
                                                                      Padding(
                                                                        padding: const EdgeInsets.only(
                                                                          left:
                                                                              14,
                                                                        ),
                                                                        child: _fade(
                                                                          context,
                                                                          heading,
                                                                        ),
                                                                      ),
                                                                      Expanded(
                                                                        child:
                                                                            lyrics,
                                                                      ),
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
                                                              key:
                                                                  const ValueKey(
                                                                    'portrait-song-header',
                                                                  ),
                                                              padding:
                                                                  const EdgeInsets.fromLTRB(
                                                                    12,
                                                                    8,
                                                                    12,
                                                                    10,
                                                                  ),
                                                              child: Row(
                                                                children: [
                                                                  ClassicTiltPlane(
                                                                    enabled:
                                                                        classicTilt,
                                                                    width:
                                                                        box.maxHeight >=
                                                                            560
                                                                        ? 78
                                                                        : 62,
                                                                    cover: true,
                                                                    child: CoverSwipe.forStudio(
                                                                      studio,
                                                                      child: DecoratedBox(
                                                                        decoration: BoxDecoration(
                                                                          borderRadius: BorderRadius.circular(
                                                                            18,
                                                                          ),
                                                                          boxShadow:
                                                                              colors.high
                                                                              ? null
                                                                              : [
                                                                                  BoxShadow(
                                                                                    color: const Color(0xff0b0f18).withValues(alpha: colors.dark ? .34 : .16),
                                                                                    blurRadius: 16,
                                                                                    offset: const Offset(0, 6),
                                                                                  ),
                                                                                ],
                                                                        ),
                                                                        child: RecordArt(
                                                                          track,
                                                                          backend:
                                                                              studio.backend,
                                                                          online:
                                                                              true,
                                                                          size:
                                                                              box.maxHeight >= 560
                                                                              ? 78
                                                                              : 62,
                                                                          radius:
                                                                              18,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 16,
                                                                  ),
                                                                  Expanded(
                                                                    child: Column(
                                                                      crossAxisAlignment:
                                                                          CrossAxisAlignment
                                                                              .start,
                                                                      children: [
                                                                        Text(
                                                                          track
                                                                              .title,
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                          style: type(
                                                                            22,
                                                                            color:
                                                                                colors.ink,
                                                                            weight:
                                                                                FontWeight.w700,
                                                                            height:
                                                                                1.22,
                                                                          ).copyWith(letterSpacing: -.2),
                                                                        ),
                                                                        const SizedBox(
                                                                          height:
                                                                              3,
                                                                        ),
                                                                        ArtistByline(
                                                                          track,
                                                                          studio,
                                                                          size:
                                                                              15,
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                          if (!colors.high)
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        18,
                                                                  ),
                                                              child: Container(
                                                                height: 1,
                                                                decoration: BoxDecoration(
                                                                  gradient: LinearGradient(
                                                                    colors: [
                                                                      clear,
                                                                      colors.ink.withValues(
                                                                        alpha:
                                                                            colors.dark
                                                                            ? .12
                                                                            : .08,
                                                                      ),
                                                                      clear,
                                                                    ],
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          Expanded(
                                                            child: lyrics,
                                                          ),
                                                        ],
                                                      ),
                                              );
                                            },
                                          ),
                                        ),
                                        _fade(
                                          context,
                                          LayoutBuilder(
                                            builder: (context, dockArea) {
                                              final narrowDock =
                                                  dockArea.maxWidth < 655;
                                              final compactDock =
                                                  screen.height < 460;
                                              return Padding(
                                                key: phoneLandscape
                                                    ? const ValueKey(
                                                        'landscape-transport-rail',
                                                      )
                                                    : null,
                                                padding: EdgeInsets.fromLTRB(
                                                  narrowDock ? 12 : 84,
                                                  compactDock ? 4 : 8,
                                                  narrowDock
                                                      ? (mobile ? 60 : 64)
                                                      : 84,
                                                  compactDock
                                                      ? 8
                                                      : (mobile ? 14 : 24),
                                                ),
                                                child: _StageFloatingDock(
                                                  studio: studio,
                                                  track: track,
                                                  compact: compactDock,
                                                  narrow: narrowDock,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          Positioned(
                            right: screen.width >= 655
                                ? ((mobile || screen.height < 460) ? 16 : 28)
                                : 12,
                            bottom: screen.height < 460
                                ? 10
                                : (mobile ? 16 : 32),
                            child: SafeArea(
                              child: _fade(
                                context,
                                Builder(
                                  builder: (button) {
                                    final slimQueue =
                                        mobile || screen.height < 460;
                                    final tool = RoundTool(
                                      key: const ValueKey('full-queue'),
                                      label: '播放队列',
                                      size: slimQueue ? 38 : 44,
                                      iconSize: slimQueue ? 17 : 20,
                                      icon: CupertinoIcons.music_note_list,
                                      fill: colors.high
                                          ? colors.paper
                                          : colors.surface.withValues(
                                              alpha: colors.dark ? .24 : .38,
                                            ),
                                      onTap: () => _showQueue(button),
                                    );
                                    if (colors.high) return tool;
                                    return ClipOval(
                                      child: BackdropFilter(
                                        filter: ui.ImageFilter.blur(
                                          sigmaX: 16,
                                          sigmaY: 16,
                                          tileMode: TileMode.clamp,
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: white.withValues(
                                                alpha: colors.dark ? .20 : .58,
                                              ),
                                              width: .85,
                                            ),
                                          ),
                                          child: tool,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          // The first touch after idle wakes controls. It must not
                          // seek a chat lyric or activate the hidden transport.
                          if (mobile && !chrome)
                            const Positioned.fill(child: AbsorbPointer()),
                          Positioned.fill(
                            child: softSwap(
                              context,
                              expand: true,
                              millis: 205,
                              lift: true,
                              child: panel
                                  ? _ThemePanel(
                                      key: const ValueKey('lyric-theme-panel'),
                                      timing: timing,
                                      onTiming: _toggleTiming,
                                      onNudge: _nudge,
                                      studio: studio,
                                      track: track,
                                      scene: scene,
                                      tone: tone,
                                      onScene: _changeScene,
                                      onTone: _changeTone,
                                      onClose: _panel,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _useClassicTilt(BuildContext context) =>
    (AppearanceScope.of(context)?.classicTilt ?? false) &&
    !palette(context).high &&
    !quiet(context);

/// Reserve the inset during layout so line wrapping, hit testing and the
/// perspective transform share the same bounds. Never translate a full-width
/// score beyond its viewport on short landscape displays.
class _ClassicLyricLane extends StatelessWidget {
  const _ClassicLyricLane({
    required this.margin,
    required this.wide,
    required this.child,
  });

  final double margin;
  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // The control is intentionally a rightward nudge. Older builds used
      // right padding here, which made a larger value push the lyric column
      // left and made the setting feel backwards.
      final baseLeft = wide ? math.min(40.0, box.maxWidth * .08) : 0.0;
      final offset = math.min(
        margin,
        math.max(0.0, (box.maxWidth - baseLeft - 160) / 2),
      );
      final left = baseLeft + offset;
      final right = math.min(
        offset * 2 + 24,
        math.max(0.0, box.maxWidth - left - 1),
      );
      return Padding(
        key: const ValueKey('classic-lyric-lane'),
        padding: EdgeInsets.only(left: left, right: right),
        child: child,
      );
    },
  );
}

class _LandscapeDeck extends StatelessWidget {
  const _LandscapeDeck(
    this.studio,
    this.track, {
    this.stageHeight,
    this.showChrome = true,
  });
  final StudioController studio;
  final StudioTrack track;
  final double? stageHeight;
  final bool showChrome;

  Widget _fade(BuildContext context, Widget child) =>
      _stageChrome(context, showChrome, child);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, space) {
            final height = stageHeight;
            final edge = math.max(
              1.0,
              math.min(
                height != null ? 260.0 : 360.0,
                math.min((space.maxWidth - 12) / 1.18, space.maxHeight - 14),
              ),
            );
            final cover = Center(
              child: TiltCover(
                key: const ValueKey('landscape-cover'),
                track: track,
                studio: studio,
                size: edge,
                vinyl: true,
              ),
            );
            if (height == null) return cover;
            // Keep the score and sleeve at fixed dimensions. The byline and
            // transport still occupy space after their 540 ms fade.
            final resting = (space.maxHeight - edge) * .175;
            final centered = (height - space.maxHeight) / 2;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: showChrome ? 0 : 1),
              duration: motionTime(context, showChrome ? 540 : 860),
              child: cover,
              builder: (_, value, child) {
                final t = const Interval(540 / 860, 1, curve: stateEase)
                    .transform(value);
                return Transform.translate(
                  offset: Offset(0, ui.lerpDouble(resting, centered, t)!),
                  child: child,
                );
              },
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
                  style: type(
                    17,
                    color: palette(context).ink,
                    weight: FontWeight.w700,
                  ),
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
                Flexible(flex: 2, child: ArtistByline(track, studio, size: 13)),
              ],
            ],
          ),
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
      child: ClassicTiltPlane(
        enabled: _useClassicTilt(context),
        width: geometry.size,
        cover: true,
        mirror: true,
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

  Widget _fade(BuildContext context, Widget child) =>
      _stageChrome(context, chrome, child);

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
                                color: palette(context).ink,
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
  Widget build(BuildContext context) => ClassicTiltPlane(
    enabled: vinyl && _useClassicTilt(context),
    width: size * (vinyl ? 1.2 : 1),
    cover: true,
    child: Padding(
      padding: EdgeInsets.only(right: vinyl ? size * .20 : 0),
      child: SizedBox.square(
        dimension: size,
        child: SwipeableArt(
          studio: studio,
          track: track,
          size: size,
          vinyl: vinyl,
        ),
      ),
    ),
  );
}
