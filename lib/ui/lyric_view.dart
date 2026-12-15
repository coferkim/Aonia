import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart'
    show
        PaintingContext,
        RenderProxyBox,
        ScrollCacheExtent,
        ScrollDirection,
        ShaderMaskLayer;

import '../studio/controller.dart';
import '../studio/lyrics.dart';
import '../studio/track.dart' show clockText;
import 'appearance.dart';
import 'design.dart';
import 'lyric_artwork.dart';
import 'player_ambience.dart';
import 'record_widgets.dart';

part 'lyric_scroll.dart';
part 'focus_lyrics.dart';
part 'kinetic_lyrics.dart';
part 'orbit_mesh.dart';

enum LyricDensity {
  standard(28, 1.4, 10),
  compact(23, 1.22, 6),
  floating(22, 1.42, 12),
  landscape(26, 1.3, 10.5),
  spacious(36, 1.36, 16),
  focus(52, 1.32, 0),
  orbit(48, 1.3, 0),
  chat(24, 1.3, 0);

  const LyricDensity(this.fontSize, this.leading, this.padding);
  final double fontSize, leading, padding;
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
  });
  final List<LyricLine> lines;
  final StudioController studio;
  final LyricDensity density;
  final bool textHitOnly, centered;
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
    if ((theatre || widget.density == LyricDensity.focus) &&
        widget.lines.isNotEmpty &&
        widget.lines.first.time != null) {
      final index = active;
      final track = widget.studio.current;
      final c = palette(context);
      final Widget content;
      if (index < 0 && !theatre) {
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
      } else if (theatre) {
        content = _KineticLyrics(
          studio: widget.studio,
          lines: widget.lines,
          index: math.max(index, 0),
          intro: index < 0,
          chat: widget.density == LyricDensity.chat,
          showTranslation: showTranslation,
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
      density: theatre || widget.density == LyricDensity.focus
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

  void centerLine({bool animate = true}) {
    final serial = ++revision, index = widget.active;
    if (browsing || index < 0 || index >= widget.lines.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || serial != revision || !scroll.hasClients) return;
      final map = geometry;
      if (map == null || !scroll.position.hasContentDimensions) return;
      final target =
          leadSpace +
          map.starts[index] -
          (viewport.height - map.extent(index)) * .45;
      scroll.follow(target, animate: animate && !quiet(context));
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
            void seek() {
              if (canSeek) widget.onSeek!(index);
            }

            final translation = bilingual ? line.translation : null;
            final align = widget.centered ? TextAlign.center : TextAlign.start;
            final title =
                selected &&
                    !browsing &&
                    line.words.isNotEmpty &&
                    widget.studio != null &&
                    !colors.high &&
                    !reduced
                ? _TimedWords(line: line, studio: widget.studio!, align: align)
                : Text(
                    line.text,
                    maxLines: null,
                    softWrap: true,
                    textAlign: align,
                  );
            final lineBlock = translation == null || translation.isEmpty
                ? title
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: widget.centered
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      title,
                      SizedBox(height: translationGap),
                      AnimatedDefaultTextStyle(
                        duration: motionTime(context, 220),
                        curve: stateEase,
                        style: translationStyle.copyWith(
                          color: selected
                              ? activeTranslationInk
                              : inactiveTranslationInk,
                          fontWeight: selected
                              ? (boldText ? FontWeight.w700 : FontWeight.w500)
                              : (boldText ? FontWeight.w500 : FontWeight.w400),
                          shadows: selected
                              ? activeTransHalo
                              : inactiveTransHalo,
                        ),
                        child: Text(
                          translation,
                          maxLines: null,
                          softWrap: true,
                          textAlign: align,
                        ),
                      ),
                    ],
                  );
            final words = TweenAnimationBuilder<double>(
              tween: Tween(end: distance),
              curve: Curves.easeOutCubic,
              duration: motionTime(context, 480),
              builder: (_, depth, child) {
                // Progressive optical depth-of-field blur: razor sharp on the
                // active line and smoothly blurrier the farther above/below.
                final sigma = depth <= .01
                    ? 0.0
                    : (math.pow(depth, 1.12) * (compact ? 1.15 : 1.38))
                          .clamp(0.0, 6.0)
                          .toDouble();
                return Opacity(
                  opacity: (1 - .76 * math.pow(depth / 5, 1.12)).clamp(
                    .14,
                    1.0,
                  ),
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
            final text = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: textInset,
                vertical: verticalPadding,
              ),
              child: TweenAnimationBuilder<double>(
                duration: motionTime(context, 440),
                curve: Curves.easeOutCubic,
                tween: Tween(end: selected ? 1 : 0),
                builder: (context, emphasis, child) => Transform.translate(
                  offset: Offset(
                    (widget.centered || reduced
                            ? 0
                            : compact
                            ? 4
                            : 10) *
                        (1 - emphasis),
                    0,
                  ),
                  child: Transform.scale(
                    scale: reduced ? 1 : .90 + .10 * emphasis,
                    alignment: widget.centered
                        ? Alignment.center
                        : Alignment.centerLeft,
                    child: showCueBar
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Opacity(
                                opacity: emphasis.clamp(0.0, 1.0),
                                child: Transform.scale(
                                  scaleY: .35 + .65 * emphasis,
                                  child: Container(
                                    width: 3.5,
                                    height: (density.fontSize * .78).clamp(
                                      18.0,
                                      30.0,
                                    ),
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
                                          color: colors.accent.withValues(
                                            alpha: colors.dark ? .55 : .32,
                                          ),
                                          blurRadius: 10,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(child: child!),
                            ],
                          )
                        : child,
                  ),
                ),
                child: AnimatedDefaultTextStyle(
                  duration: motionTime(context, 400),
                  curve: stateEase,
                  style: style.copyWith(
                    fontWeight: selected
                        ? FontWeight.w700
                        : (boldText ? FontWeight.w600 : FontWeight.w500),
                    color: selected ? emphasisInk : colors.muted,
                    shadows: selected ? activeHalo : inactiveHalo,
                  ),
                  child: widget.textHitOnly
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Semantics(
                            key: ValueKey('lyric-$index'),
                            button: canSeek,
                            selected: selected,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: seek,
                              onLongPress: canSeek ? seek : null,
                              child: words,
                            ),
                          ),
                        )
                      : words,
                ),
              ),
            );
            if (widget.textHitOnly || !canSeek) {
              return text;
            }
            return SpringTap(
              key: ValueKey('lyric-$index'),
              label: line.text,
              selected: selected,
              hint: false,
              hoverTint: false,
              onTap: () => widget.onSeek!(index),
              child: text,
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
            TweenAnimationBuilder<double>(
              tween: Tween(
                end: colors.high || browsing || viewport.height < 210
                    ? 0.0
                    : 1.0,
              ),
              duration: motionTime(context, 260),
              curve: cleanEase,
              child: RepaintBoundary(child: score),
              builder: (_, amount, child) => _ScoreEdgeFade(
                strength: amount,
                child: AmbientMotion(
                  enabled:
                      widget.playing &&
                      widget.active >= 0 &&
                      !browsing &&
                      !hovered &&
                      pointers.isEmpty,
                  period: const Duration(seconds: 18),
                  builder: (context, phase) => AnimatedBuilder(
                    animation: phase,
                    child: child,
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
