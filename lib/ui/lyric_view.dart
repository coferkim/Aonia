import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:flutter/rendering.dart'
    show
        PaintingContext,
        RenderProxyBox,
        ScrollCacheExtent,
        ScrollDirection,
        ShaderMaskLayer;

import '../studio/controller.dart';
import '../studio/lyrics.dart';
import '../studio/track.dart' show StudioTrack, clockText;
import 'appearance.dart';
import 'design.dart';
import 'lyric_artwork.dart';
import 'player_ambience.dart';
import 'record_widgets.dart';

part 'lyric_scroll.dart';
part 'focus_lyrics.dart';
part 'kinetic_lyrics.dart';
part 'orbit_mesh.dart';
part 'depth_lyrics.dart';

enum LyricDensity {
  standard(28, 1.4, 10),
  compact(23, 1.22, 6),
  floating(22, 1.42, 12),
  landscape(26, 1.3, 10.5),
  spacious(36, 1.36, 16),
  focus(52, 1.32, 0),
  orbit(48, 1.3, 0),
  chat(24, 1.3, 0),
  paper(48, 1.28, 0),
  depthLeft(48, 1.28, 0),
  depthRight(48, 1.28, 0);

  const LyricDensity(this.fontSize, this.leading, this.padding);
  final double fontSize, leading, padding;

  /// Densities rendered by the depth-plane lyric stage (纸面歌词 / 左倾 / 右倾).
  bool get isDepth =>
      this == paper || this == depthLeft || this == depthRight;
}

List<Shadow> lyricHalo(
  StudioPalette colors,
  double fontSize, {
  bool active = true,
  bool compact = false,
}) {
  final on = active && !colors.high;
  if (compact) {
    return on
        ? [
            Shadow(
              color: colors.accent.withValues(alpha: colors.dark ? .70 : .52),
              blurRadius: 8,
            ),
            Shadow(
              color: colors.accent.withValues(alpha: colors.dark ? .46 : .34),
              blurRadius: 20,
            ),
          ]
        : const [];
  }
  return [
    Shadow(
      color: colors.accent.withValues(
        alpha: on ? (colors.dark ? .76 : .58) : 0,
      ),
      blurRadius: 8,
    ),
    Shadow(
      color: colors.accent.withValues(
        alpha: on ? (colors.dark ? .54 : .40) : 0,
      ),
      blurRadius: 20,
    ),
    Shadow(
      color: colors.accent.withValues(
        alpha: on ? (colors.dark ? .34 : .24) : 0,
      ),
      blurRadius: 38,
    ),
  ];
}

List<Shadow> lyricTranslationHalo(StudioPalette colors, {bool active = true}) {
  final on = active && !colors.high;
  return [
    Shadow(
      color: colors.accent.withValues(
        alpha: on ? (colors.dark ? .30 : .20) : 0,
      ),
      blurRadius: 12,
    ),
  ];
}

/// Compact circular toggle button (`译`) placed in the player's top-right header
/// for foreign-language songs that provide Chinese lyric translations.
class LyricTranslateButton extends StatelessWidget {
  const LyricTranslateButton({
    super.key,
    required this.enabled,
    required this.onTap,
    this.size = 44,
    this.fill,
  });

  final bool enabled;
  final VoidCallback onTap;
  final double size;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final activeFill = colors.high
        ? colors.ink
        : colors.accent.withValues(alpha: colors.dark ? .22 : .14);
    final borderColor = enabled
        ? (colors.high
              ? colors.ink
              : colors.accent.withValues(alpha: colors.dark ? .52 : .42))
        : (colors.high
              ? colors.line
              : colors.ink.withValues(alpha: colors.dark ? .20 : .15));
    final glyphColor = enabled
        ? (colors.high ? colors.paper : colors.lyricInk)
        : colors.ink;
    final glyphSize = size <= 38 ? 13.5 : 14.5;
    return SpringTap(
      label: enabled ? '关闭歌词中翻' : '开启歌词中翻',
      selected: enabled,
      radius: size / 2,
      onTap: onTap,
      child: AnimatedContainer(
        duration: motionTime(context, stateDuration),
        curve: stateEase,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? activeFill : (fill ?? const Color(0x00000000)),
          shape: BoxShape.circle,
          border: Border.all(color: borderColor, width: 1.15),
        ),
        child: Text(
          '译',
          style: type(
            glyphSize,
            color: glyphColor,
            weight: enabled ? FontWeight.w700 : FontWeight.w600,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class LyricView extends StatefulWidget {
  const LyricView({
    super.key,
    required this.lines,
    required this.studio,
    this.textHitOnly = false,
    this.density = LyricDensity.standard,
    this.centered = false,
    this.chromeVisible = true,
  });
  final List<LyricLine> lines;
  final StudioController studio;
  final LyricDensity density;
  final bool textHitOnly, centered, chromeVisible;
  @override
  State<LyricView> createState() => _LyricViewState();
}

class _LyricViewState extends State<LyricView> {
  int active = -1;
  bool playing = false;
  bool showTranslation = true;
  @override
  void initState() {
    super.initState();
    widget.studio.lyricTimeline.addListener(sync);
    widget.studio.addListener(sync);
    active = activeLyric(
      widget.lines,
      widget.studio.lyricTimeline.value.position,
    );
    playing = widget.studio.playing;
    showTranslation = widget.studio.lyricTranslation;
  }

  void sync() {
    final next = activeLyric(
      widget.lines,
      widget.studio.lyricTimeline.value.position,
    );
    final nowPlaying = widget.studio.playing;
    final nowTranslate = widget.studio.lyricTranslation;
    if (next != active ||
        nowPlaying != playing ||
        nowTranslate != showTranslation) {
      setState(() {
        active = next;
        playing = nowPlaying;
        showTranslation = nowTranslate;
      });
    }
  }

  @override
  void didUpdateWidget(LyricView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.studio != oldWidget.studio) {
      oldWidget.studio.lyricTimeline.removeListener(sync);
      oldWidget.studio.removeListener(sync);
      widget.studio.lyricTimeline.addListener(sync);
      widget.studio.addListener(sync);
    }
    active = activeLyric(
      widget.lines,
      widget.studio.lyricTimeline.value.position,
    );
    playing = widget.studio.playing;
    showTranslation = widget.studio.lyricTranslation;
  }

  @override
  void dispose() {
    widget.studio.lyricTimeline.removeListener(sync);
    widget.studio.removeListener(sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theatre =
        widget.density == LyricDensity.chat ||
        widget.density == LyricDensity.orbit;
    final depth = widget.density.isDepth;
    if ((theatre || depth || widget.density == LyricDensity.focus) &&
        widget.lines.isNotEmpty &&
        widget.lines.first.time != null) {
      final index = active;
      final track = widget.studio.current;
      final c = palette(context);
      final Widget content;
      if (index < 0 && !theatre && !depth) {
        content = Center(
          key: const ValueKey('lyric-intro'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track?.title ?? '前奏',
                    style: type(48, weight: FontWeight.w600, color: c.ink),
                  ),
                  if (track != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      track.credit,
                      style: type(
                        19,
                        color: c.ink.withValues(alpha: c.high ? 1 : .72),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      } else if (depth) {
        content = _DepthLyrics(
          studio: widget.studio,
          lines: widget.lines,
          index: math.max(index, 0),
          intro: index < 0,
          showTranslation: showTranslation,
          chromeVisible: widget.chromeVisible,
          pose: switch (widget.density) {
            LyricDensity.depthLeft => _DepthPose.left,
            LyricDensity.depthRight => _DepthPose.right,
            _ => _DepthPose.paper,
          },
        );
      } else if (theatre) {
        content = _KineticLyrics(
          studio: widget.studio,
          lines: widget.lines,
          index: math.max(index, 0),
          intro: index < 0,
          chat: widget.density == LyricDensity.chat,
          showTranslation: showTranslation,
          chromeVisible: widget.chromeVisible,
        );
      } else {
        content = _FocusLyrics(
          lines: widget.lines,
          index: index,
          studio: widget.studio,
          showTranslation: showTranslation,
        );
      }
      return softSwap(
        context,
        child: content,
        millis: 235,
        expand: true,
        lift: true,
      );
    }
    return SyncedLyrics(
      studio: widget.studio,
      lines: widget.lines,
      active: active,
      textHitOnly: widget.textHitOnly,
      density: theatre || depth || widget.density == LyricDensity.focus
          ? LyricDensity.standard
          : widget.density,
      centered: widget.centered,
      playing: playing,
      showTranslation: showTranslation,
      onSeek: (index) => widget.studio.seekLyric(widget.lines[index].time!),
    );
  }
}

class SyncedLyrics extends StatefulWidget {
  const SyncedLyrics({
    super.key,
    required this.lines,
    required this.active,
    this.onSeek,
    this.studio,
    this.density = LyricDensity.standard,
    this.textHitOnly = false,
    this.centered = false,
    this.playing = false,
    this.showTranslation = true,
  });
  final List<LyricLine> lines;
  final int active;
  final ValueChanged<int>? onSeek;
  final StudioController? studio;
  final LyricDensity density;
  final bool textHitOnly, centered, playing, showTranslation;
  @override
  State<SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<SyncedLyrics> {
  final scroll = _ScoreController();
  _LineMap? geometry;
  Size viewport = Size.zero;
  double leadSpace = 0;
  int revision = 0;
  bool browsing = false, hovered = false;
  Timer? idle;
  final pointers = <int>{};

  void scheduleFollow() {
    idle?.cancel();
    if (!browsing ||
        pointers.isNotEmpty ||
        !scroll.hasClients ||
        scroll.position.isScrollingNotifier.value) {
      return;
    }
    idle = Timer(const Duration(seconds: 2), follow);
  }

  void browse() {
    if (!scroll.hasClients || scroll.position.maxScrollExtent <= 0) {
      return;
    }
    if (!browsing) {
      revision++;
      setState(() => browsing = true);
    }
    scheduleFollow();
  }

  void follow() {
    idle?.cancel();
    if (!mounted || !browsing) return;
    setState(() => browsing = false);
    centerLine();
  }

  void _followNow(int index, {required bool animate}) {
    final map = geometry;
    if (map == null ||
        !scroll.hasClients ||
        !scroll.position.hasContentDimensions ||
        index < 0 ||
        index >= map.lines.length) {
      return;
    }
    final target =
        leadSpace +
        map.starts[index] -
        (viewport.height - map.extent(index)) * .45;
    scroll.follow(target, animate: animate && !scroll.reduceMotion);
  }

  void centerLine({bool animate = true}) {
    final serial = ++revision, index = widget.active;
    if (browsing || index < 0 || index >= widget.lines.length) return;
    // Start the scroll spring on the exact same frame as the highlight change
    // whenever layout geometry is already current, eliminating 1-frame hitching.
    if (geometry != null &&
        geometry!.lines == widget.lines &&
        scroll.hasClients &&
        scroll.position.hasContentDimensions) {
      _followNow(index, animate: animate);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || serial != revision) return;
      _followNow(index, animate: animate);
    });
  }

  @override
  void didUpdateWidget(SyncedLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      centerLine();
    }
  }

  @override
  void dispose() {
    idle?.cancel();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final density = widget.density;
    final compact =
        density == LyricDensity.compact || density == LyricDensity.floating;
    final bilingual =
        widget.showTranslation && hasChineseTranslation(widget.lines);
    final emphasisInk = Color.lerp(
      colors.lyricInk,
      colors.ink,
      colors.dark ? .10 : .19,
    )!;
    final activeTranslationInk = colors.high
        ? colors.ink
        : Color.lerp(
            colors.ink,
            colors.lyricInk,
            colors.dark ? .34 : .28,
          )!.withValues(alpha: colors.dark ? .84 : .78);
    final inactiveTranslationInk = colors.high
        ? colors.muted
        : colors.muted.withValues(alpha: colors.dark ? .72 : .76);
    final activeHalo = lyricHalo(colors, density.fontSize, active: true);
    final inactiveHalo = lyricHalo(colors, density.fontSize, active: false);
    final activeTransHalo = lyricTranslationHalo(colors, active: true);
    final inactiveTransHalo = lyricTranslationHalo(colors, active: false);
    final inset = compact ? 2.0 : 10.0, textInset = compact ? 7.0 : 5.0;
    final showCueBar =
        !widget.centered && !compact && !colors.high && !widget.textHitOnly;
    final cueBarSpace = showCueBar ? 15.5 : 0.0;
    final defaults = DefaultTextStyle.of(context);
    final boldText = MediaQuery.boldTextOf(context);
    final style = defaults.style
        .merge(
          type(
            density.fontSize,
            height: density.leading,
            weight: FontWeight.w600,
          ),
        )
        .merge(boldText ? const TextStyle(fontWeight: FontWeight.bold) : null);
    final translationFontSize = (density.fontSize * 0.62).roundToDouble();
    final translationStyle = defaults.style
        .merge(type(translationFontSize, height: 1.35, weight: FontWeight.w500))
        .merge(boldText ? const TextStyle(fontWeight: FontWeight.w600) : null);
    final translationGap = compact
        ? 3.5
        : density == LyricDensity.spacious
        ? 7.5
        : 5.5;
    final verticalPadding =
        density.padding + (bilingual ? (compact ? 2.5 : 4.0) : 0.0);
    final scaler = MediaQuery.textScalerOf(context),
        direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final textHeightBehavior =
        defaults.textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context);
    final reduced = quiet(context);
    scroll.reduceMotion = reduced;
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.max(
          1.0,
          box.maxWidth - 2 * (inset + textInset) - cueBarSpace,
        );
        final spec = (
          width: width,
          style: style,
          translationStyle: translationStyle,
          translationGap: translationGap,
          showTranslation: bilingual,
          scaler: scaler,
          direction: direction,
          locale: locale,
          behavior: textHeightBehavior,
          padding: verticalPadding,
        );
        final changed =
            geometry?.lines != widget.lines || geometry?.spec != spec;
        if (changed) geometry = _LineMap(widget.lines, spec);
        final map = geometry!;
        if (changed || viewport != box.biggest) {
          viewport = box.biggest;
          leadSpace = map.lines.isEmpty
              ? 0
              : math.max(0, (viewport.height - map.extent(0)) * .45);
          centerLine(animate: false);
        }
        final scrollView = ListView.custom(
          key: const ValueKey('lyrics-lines'),
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
            inset,
            leadSpace,
            inset,
            map.lines.isEmpty
                ? 0
                : math.max(
                    0,
                    (viewport.height - map.extent(map.lines.length - 1)) * .55,
                  ),
          ),
          scrollCacheExtent: const ScrollCacheExtent.pixels(420),
          itemExtentBuilder: (index, _) =>
              index < map.lines.length ? map.extent(index) : null,
          childrenDelegate: _ScoreRows(map, (context, index) {
            final line = widget.lines[index];
            final selected = widget.active == index;
            final distance =
                colors.high || reduced || browsing || widget.active < 0
                ? 0.0
                : (widget.active - index).abs().clamp(0, 5).toDouble();
            final canSeek = line.time != null && widget.onSeek != null;
            return _SyncedLyricRow(
              index: index,
              line: line,
              translation: bilingual ? line.translation : null,
              selected: selected,
              distance: distance,
              browsing: browsing,
              compact: compact,
              centered: widget.centered,
              textHitOnly: widget.textHitOnly,
              showCueBar: showCueBar,
              canSeek: canSeek,
              onSeek: canSeek ? () => widget.onSeek!(index) : null,
              studio: widget.studio,
              reduced: reduced,
              colors: colors,
              density: density,
              emphasisInk: emphasisInk,
              activeTranslationInk: activeTranslationInk,
              inactiveTranslationInk: inactiveTranslationInk,
              activeHalo: activeHalo,
              inactiveHalo: inactiveHalo,
              activeTransHalo: activeTransHalo,
              inactiveTransHalo: inactiveTransHalo,
              style: style,
              translationStyle: translationStyle,
              translationGap: translationGap,
              textInset: textInset,
              verticalPadding: verticalPadding,
              boldText: boldText,
              align: widget.centered ? TextAlign.center : TextAlign.start,
              direction: direction,
              scaler: scaler,
              locale: locale,
              textHeightBehavior: textHeightBehavior,
            );
          }),
        );
        final behavior = ScrollConfiguration.of(context);
        void release(PointerEvent event) {
          if (pointers.remove(event.pointer) && pointers.isEmpty) {
            setState(() {});
          }
          scheduleFollow();
        }

        final score = Listener(
          onPointerDown: (event) {
            if (pointers.add(event.pointer) && pointers.length == 1) {
              setState(() {});
            }
            idle?.cancel();
          },
          onPointerUp: release,
          onPointerCancel: release,
          onPointerSignal: (event) {
            if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
              browse();
            }
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (event) {
              if (event.depth == 0 &&
                  browsing &&
                  event is ScrollEndNotification) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) scheduleFollow();
                });
              }
              if (event.depth == 0 &&
                  (event is ScrollStartNotification &&
                          event.dragDetails != null ||
                      event is UserScrollNotification &&
                          event.direction != ScrollDirection.idle)) {
                browse();
              }
              return false;
            },
            child: ScrollConfiguration(
              behavior: behavior.copyWith(
                scrollbars: false,
                dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
              ),
              child: scrollView,
            ),
          ),
        );
        final content = Stack(
          fit: StackFit.expand,
          children: [
            AmbientMotion(
              enabled:
                  widget.playing &&
                  widget.active >= 0 &&
                  !browsing &&
                  !hovered &&
                  pointers.isEmpty,
              period: const Duration(seconds: 18),
              builder: (context, phase) => AnimatedBuilder(
                animation: phase,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(
                    end: colors.high || browsing || viewport.height < 210
                        ? 0.0
                        : 1.0,
                  ),
                  duration: motionTime(context, 260),
                  curve: cleanEase,
                  child: score,
                  builder: (_, amount, child) => RepaintBoundary(
                    child: _ScoreEdgeFade(strength: amount, child: child!),
                  ),
                ),
                builder: (_, child) => Transform.translate(
                  key: const ValueKey('lyrics-ambient-drift'),
                  transformHitTests: false,
                  offset: Offset(
                    math.sin(phase.value * 2 * math.pi) * .85,
                    math.sin(phase.value * 4 * math.pi) * .65,
                  ),
                  child: child,
                ),
              ),
            ),
            Positioned(
              right: 6,
              bottom: 4,
              child: reveal(
                context,
                browsing && widget.active >= 0
                    ? RoundTool(
                        key: const ValueKey('lyrics-follow'),
                        label: '回到当前歌词',
                        icon: CupertinoIcons.scope,
                        size: 40,
                        fill: colors.surface,
                        color: colors.accent,
                        onTap: follow,
                      )
                    : null,
              ),
            ),
          ],
        );
        return MouseRegion(
          onEnter: (event) {
            if (event.kind == PointerDeviceKind.mouse && !hovered) {
              setState(() => hovered = true);
            }
          },
          onExit: (_) {
            if (hovered) setState(() => hovered = false);
          },
          child: content,
        );
      },
    );
  }
}

/// Single scrolling lyric row with synchronized highlight glide and GPU-cached
/// bloom so switching the active line never triggers per-frame CPU text-shadow
/// re-blurring or mid-tween font-weight layout pops.
class _SyncedLyricRow extends StatefulWidget {
  const _SyncedLyricRow({
    required this.index,
    required this.line,
    required this.translation,
    required this.selected,
    required this.distance,
    required this.browsing,
    required this.compact,
    required this.centered,
    required this.textHitOnly,
    required this.showCueBar,
    required this.canSeek,
    required this.onSeek,
    required this.studio,
    required this.reduced,
    required this.colors,
    required this.density,
    required this.emphasisInk,
    required this.activeTranslationInk,
    required this.inactiveTranslationInk,
    required this.activeHalo,
    required this.inactiveHalo,
    required this.activeTransHalo,
    required this.inactiveTransHalo,
    required this.style,
    required this.translationStyle,
    required this.translationGap,
    required this.textInset,
    required this.verticalPadding,
    required this.boldText,
    required this.align,
    required this.direction,
    required this.scaler,
    required this.locale,
    required this.textHeightBehavior,
  });

  final int index;
  final LyricLine line;
  final String? translation;
  final bool selected,
      browsing,
      compact,
      centered,
      textHitOnly,
      showCueBar,
      canSeek,
      reduced,
      boldText;
  final double distance, translationGap, textInset, verticalPadding;
  final VoidCallback? onSeek;
  final StudioController? studio;
  final StudioPalette colors;
  final LyricDensity density;
  final Color emphasisInk, activeTranslationInk, inactiveTranslationInk;
  final List<Shadow> activeHalo, inactiveHalo, activeTransHalo, inactiveTransHalo;
  final TextStyle style, translationStyle;
  final TextAlign align;
  final TextDirection direction;
  final TextScaler scaler;
  final Locale? locale;
  final TextHeightBehavior? textHeightBehavior;

  @override
  State<_SyncedLyricRow> createState() => _SyncedLyricRowState();
}

class _SyncedLyricRowState extends State<_SyncedLyricRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _emphasisCtrl = AnimationController(
    vsync: this,
    value: widget.selected ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(_SyncedLyricRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.line.text != oldWidget.line.text ||
        widget.line.time != oldWidget.line.time) {
      _emphasisCtrl.value = widget.selected ? 1.0 : 0.0;
      return;
    }
    if (widget.selected != oldWidget.selected) {
      final duration = motionTime(context, 460);
      if (duration == Duration.zero) {
        _emphasisCtrl.value = widget.selected ? 1.0 : 0.0;
      } else {
        _emphasisCtrl.animateTo(
          widget.selected ? 1.0 : 0.0,
          duration: duration,
          curve: cleanEase,
        );
      }
    }
  }

  @override
  void dispose() {
    _emphasisCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final fixedWeight = widget.boldText ? FontWeight.w700 : FontWeight.w600;
    final fixedTransWeight = widget.boldText
        ? FontWeight.w600
        : FontWeight.w500;
    final useTimedWords =
        widget.selected &&
        !widget.browsing &&
        widget.line.words.isNotEmpty &&
        widget.studio != null &&
        !colors.high &&
        !widget.reduced;
    final activeGlowStyle = widget.style.copyWith(
      fontWeight: fixedWeight,
      color: widget.emphasisInk,
      shadows: widget.activeHalo,
    );

    final Widget foregroundTitle = useTimedWords
        ? _TimedWords(
            line: widget.line,
            studio: widget.studio!,
            align: widget.align,
          )
        : Builder(
            // Strip animated shadows from the live foreground paragraph so Skia
            // never re-blurs 38px glyph masks on the CPU every frame; the static
            // bloom sits in the GPU-cached RepaintBoundary directly behind.
            builder: (context) => Text(
              widget.line.text,
              maxLines: null,
              softWrap: true,
              textAlign: widget.align,
              style: DefaultTextStyle.of(
                context,
              ).style.copyWith(shadows: const []),
            ),
          );

    final Widget title = useTimedWords || colors.high
        ? foregroundTitle
        : Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -_StaticLyricGlowPainter.pad,
                right: -_StaticLyricGlowPainter.pad,
                top: -_StaticLyricGlowPainter.pad,
                bottom: -_StaticLyricGlowPainter.pad,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: FadeTransition(
                      opacity: _emphasisCtrl,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _StaticLyricGlowPainter(
                            text: widget.line.text,
                            style: activeGlowStyle,
                            align: widget.align,
                            direction: widget.direction,
                            scaler: widget.scaler,
                            locale: widget.locale,
                            textHeightBehavior: widget.textHeightBehavior,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              foregroundTitle,
            ],
          );

    final translation = widget.translation;
    final lineBlock = translation == null || translation.isEmpty
        ? title
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: widget.centered
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              title,
              SizedBox(height: widget.translationGap),
              AnimatedDefaultTextStyle(
                duration: motionTime(context, 460),
                curve: cleanEase,
                style: widget.translationStyle.copyWith(
                  color: widget.selected
                      ? widget.activeTranslationInk
                      : widget.inactiveTranslationInk,
                  fontWeight: fixedTransWeight,
                  shadows: widget.selected
                      ? widget.activeTransHalo
                      : widget.inactiveTransHalo,
                ),
                child: Text(
                  translation,
                  maxLines: null,
                  softWrap: true,
                  textAlign: widget.align,
                ),
              ),
            ],
          );

    final words = TweenAnimationBuilder<double>(
      tween: Tween(end: widget.distance),
      curve: cleanEase,
      duration: motionTime(context, 460),
      builder: (_, depth, child) {
        // Gentle optical depth-of-field blur: razor sharp on the active line and
        // softly diffused farther away without smearing nearby lines or choking GPU.
        final rawSigma = colors.antiGhosting || depth <= .01
            ? 0.0
            : (math.pow(depth, 1.04) * (widget.compact ? .52 : .68))
                  .clamp(0.0, 2.6)
                  .toDouble();
        final sigma = rawSigma <= .05
            ? 0.0
            : (rawSigma * 8).roundToDouble() / 8;
        return Opacity(
          opacity: (1 - .76 * math.pow(depth / 5, 1.12)).clamp(.14, 1.0),
          child: ImageFiltered(
            enabled: sigma > .05,
            imageFilter: ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            ),
            child: child,
          ),
        );
      },
      child: lineBlock,
    );

    final styledWords = AnimatedDefaultTextStyle(
      duration: motionTime(context, 460),
      curve: cleanEase,
      style: widget.style.copyWith(
        fontWeight: fixedWeight,
        color: widget.selected ? widget.emphasisInk : colors.muted,
        shadows: widget.selected ? widget.activeHalo : widget.inactiveHalo,
      ),
      child: widget.textHitOnly
          ? Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                key: ValueKey('lyric-${widget.index}'),
                button: widget.canSeek,
                selected: widget.selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onSeek,
                  onLongPress: widget.onSeek,
                  child: words,
                ),
              ),
            )
          : words,
    );

    final Widget cueBar = Container(
      width: 3.5,
      height: (widget.density.fontSize * .78).clamp(18.0, 30.0),
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.accent.withValues(alpha: .42),
            colors.lyricInk,
            colors.accent.withValues(alpha: .42),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.accent.withValues(alpha: colors.dark ? .55 : .32),
            blurRadius: 10,
          ),
        ],
      ),
    );

    final text = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.textInset,
        vertical: widget.verticalPadding,
      ),
      child: AnimatedBuilder(
        animation: _emphasisCtrl,
        child: styledWords,
        builder: (context, child) {
          final emphasis = _emphasisCtrl.value;
          return Transform.translate(
            offset: Offset(
              (widget.centered || widget.reduced
                      ? 0
                      : widget.compact
                      ? 4
                      : 10) *
                  (1 - emphasis),
              0,
            ),
            child: Transform.scale(
              scale: widget.reduced ? 1 : .91 + .09 * emphasis,
              alignment: widget.centered
                  ? Alignment.center
                  : Alignment.centerLeft,
              child: widget.showCueBar
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Opacity(
                          opacity: emphasis.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scaleY: .35 + .65 * emphasis,
                            child: cueBar,
                          ),
                        ),
                        Expanded(child: child!),
                      ],
                    )
                  : child,
            ),
          );
        },
      ),
    );

    if (widget.textHitOnly || !widget.canSeek) {
      return text;
    }
    return SpringTap(
      key: ValueKey('lyric-${widget.index}'),
      label: widget.line.text,
      selected: widget.selected,
      hint: false,
      hoverTint: false,
      onTap: widget.onSeek,
      child: text,
    );
  }
}

class _StaticLyricGlowPainter extends CustomPainter {
  const _StaticLyricGlowPainter({
    required this.text,
    required this.style,
    required this.align,
    required this.direction,
    required this.scaler,
    required this.locale,
    required this.textHeightBehavior,
  });

  static const double pad = 42.0;

  final String text;
  final TextStyle style;
  final TextAlign align;
  final TextDirection direction;
  final TextScaler scaler;
  final Locale? locale;
  final TextHeightBehavior? textHeightBehavior;

  @override
  void paint(Canvas canvas, Size size) {
    final contentWidth = math.max(1.0, size.width - pad * 2);
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      textHeightBehavior: textHeightBehavior,
    )..layout(minWidth: contentWidth, maxWidth: contentWidth);
    painter.paint(canvas, const Offset(pad, pad));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_StaticLyricGlowPainter old) =>
      old.text != text ||
      old.style != style ||
      old.align != align ||
      old.direction != direction ||
      old.scaler != scaler ||
      old.locale != locale ||
      old.textHeightBehavior != textHeightBehavior;
}
