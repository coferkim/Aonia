import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show
        PaintingContext,
        RenderProxyBox,
        ScrollCacheExtent,
        ScrollDirection,
        ShaderMaskLayer;

import '../studio/controller.dart';
import '../studio/lyrics.dart';
import 'design.dart';

part 'lyric_scroll.dart';

/// Apple Music (AMLL) 排版密度：字号、行高 1.24（AMLL line-height 1.2 的
/// CJK 安全近似）、行内边距约为 .4em。
enum LyricDensity {
  standard(30, 1.24, 12),
  compact(24, 1.24, 9),
  landscape(26, 1.24, 10.5),
  spacious(40, 1.24, 16);

  const LyricDensity(this.fontSize, this.leading, this.padding);
  final double fontSize, leading, padding;
}

/// Apple Music (AMLL) 歌词阴影：柔和的深色投影（text-shadow:
/// 0 2px 8px rgba(0,0,0,.3), 0 8px 24px rgba(0,0,0,.2)），保证模糊封面
/// 与深色背景下的可读性；浅色与高对比主题下不投影，保持画面干净。
List<Shadow> lyricHalo(
  StudioPalette colors,
  double fontSize, {
  bool active = true,
  bool compact = false,
}) {
  if (colors.high || !colors.dark) return const [];
  final small = compact;
  return [
    Shadow(
      color: const Color(0x4D000000),
      blurRadius: small ? 6 : 8,
      offset: Offset(0, small ? 1.5 : 2),
    ),
    Shadow(
      color: const Color(0x33000000),
      blurRadius: small ? 16 : 24,
      offset: Offset(0, small ? 6 : 8),
    ),
  ];
}

/// AMLL 翻译行阴影：主行阴影的弱化版，单独跟随翻译文字。
List<Shadow> lyricTranslationHalo(StudioPalette colors, {bool active = true}) {
  if (colors.high || !colors.dark) return const [];
  return const [
    Shadow(color: Color(0x47000000), blurRadius: 10, offset: Offset(0, 3)),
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
    widget.studio.timeline.addListener(sync);
    widget.studio.addListener(sync);
    active = activeLyric(widget.lines, widget.studio.timeline.value.position);
    playing = widget.studio.playing;
    showTranslation = widget.studio.lyricTranslation;
  }

  void sync() {
    final next = activeLyric(
      widget.lines,
      widget.studio.timeline.value.position,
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
      oldWidget.studio.timeline.removeListener(sync);
      oldWidget.studio.removeListener(sync);
      widget.studio.timeline.addListener(sync);
      widget.studio.addListener(sync);
    }
    active = activeLyric(widget.lines, widget.studio.timeline.value.position);
    playing = widget.studio.playing;
    showTranslation = widget.studio.lyricTranslation;
  }

  @override
  void dispose() {
    widget.studio.timeline.removeListener(sync);
    widget.studio.removeListener(sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SyncedLyrics(
    lines: widget.lines,
    active: active,
    textHitOnly: widget.textHitOnly,
    density: widget.density,
    centered: widget.centered,
    playing: playing,
    showTranslation: showTranslation,
    onSeek: (index) => widget.studio.seek(widget.lines[index].time!),
  );
}

class SyncedLyrics extends StatefulWidget {
  const SyncedLyrics({
    super.key,
    required this.lines,
    required this.active,
    this.onSeek,
    this.density = LyricDensity.standard,
    this.textHitOnly = false,
    this.centered = false,
    this.playing = false,
    this.showTranslation = true,
  });
  final List<LyricLine> lines;
  final int active;
  final ValueChanged<int>? onSeek;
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
      // 目标位置取整：停稳在整像素上，模糊图层的栅格化结果每帧一致，
      // 不会因亚像素定位产生持续闪烁/抖动。
      final target = (leadSpace +
              map.starts[index] -
              (viewport.height - map.extent(index)) * .45)
          .roundToDouble();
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
    final compact = density == LyricDensity.compact;
    final bilingual =
        widget.showTranslation && hasChineseTranslation(widget.lines);
    // Apple Music (AMLL) 配色：所有行共用同一主色，层次由景深模糊
    // （2px 起、上限 5px）与 0.97/1.0 的缩放区分；高对比模式保留明暗双色。
    final activeInk = colors.high ? colors.ink : colors.lyricInk;
    final inactiveInk = colors.high ? colors.muted : colors.lyricInk;
    final activeTranslationInk = colors.high
        ? colors.ink
        : colors.lyricInk.withValues(alpha: .62);
    final inactiveTranslationInk = colors.high
        ? colors.muted
        : colors.lyricInk.withValues(alpha: .62);
    final mainShadows = lyricHalo(colors, density.fontSize);
    final translationShadows = lyricTranslationHalo(colors);
    final inset = compact ? 2.0 : 10.0, textInset = compact ? 8.0 : 10.0;
    final defaults = DefaultTextStyle.of(context);
    final boldText = MediaQuery.boldTextOf(context);
    final style = defaults.style
        .merge(
          type(
            density.fontSize,
            height: density.leading,
            weight: FontWeight.w800,
          ),
        )
        .merge(boldText ? const TextStyle(fontWeight: FontWeight.w900) : null);
    final translationFontSize = (density.fontSize * 0.5).roundToDouble();
    final translationStyle = defaults.style
        .merge(
          type(
            translationFontSize,
            height: 1.45,
            weight: FontWeight.w500,
          ),
        )
        .merge(
          boldText ? const TextStyle(fontWeight: FontWeight.w600) : null,
        );
    final translationGap = density.fontSize * .3;
    final verticalPadding =
        density.padding + (bilingual ? (compact ? 2.5 : 4.0) : 0.0);
    final scaler = MediaQuery.textScalerOf(context),
        direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final textHeightBehavior =
        defaults.textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context);
    scroll.reduceMotion = quiet(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.max(1.0, box.maxWidth - 2 * (inset + textInset));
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
            // 以下三个数值直接照搬参考插件所用 @applemusic-like-lyrics/core
            // 的 computeLineBlur 规则，保证观感与 Echo 插件一致：
            //   · 当前行不虚化；
            //   · 其余行 blurLevel 从 1 起算，位于当前行之上的行再多 +1，
            //     最终模糊值上限 5px（紧凑密度整体 ×0.8）；
            //   · 用户拖拽浏览、高对比模式、无时间戳歌词时整体取消虚化；
            //   · 鼠标悬停只取消模糊（插件用 `filter: unset` 去雾），不改变透明度。
            final clear = colors.high || browsing || widget.active < 0;
            final int dist = widget.active < 0
                ? 0
                : (widget.active - index).abs();
            final double level = (index < widget.active ? dist + 2.0 : dist + 1.0)
                .clamp(0.0, 5.0);
            final double sigma = clear || selected || hovered
                ? 0
                : level * (compact ? .8 : 1.0);
            final canSeek = line.time != null && widget.onSeek != null;
            void seek() {
              if (canSeek) widget.onSeek!(index);
            }

            final translation = bilingual ? line.translation : null;
            final align =
                widget.centered ? TextAlign.center : TextAlign.start;
            final lineBlock = translation == null || translation.isEmpty
                ? Text(
                    line.text,
                    maxLines: null,
                    softWrap: true,
                    textAlign: align,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: widget.centered
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.text,
                        maxLines: null,
                        softWrap: true,
                        textAlign: align,
                      ),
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
                          shadows: translationShadows,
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
            // 景深虚化：完全按插件的取值——2px 起步、每远一行 +1px、上限 5px。
            // 插件里非当前行不做额外淡化（颜色仍是 --amll-unplayed-color），
            // 层次感全部由模糊产生，所以这里也不叠透明度，避免发灰发闷。
            final words = TweenAnimationBuilder<double>(
              tween: Tween(end: sigma),
              curve: cleanEase,
              duration: motionTime(context, 400),
              builder: (_, blur, child) => ImageFiltered(
                enabled: blur > .01,
                imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: child,
              ),
              child: lineBlock,
            );
            final text = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: textInset,
                vertical: verticalPadding,
              ),
              child: TweenAnimationBuilder<double>(
                duration: motionTime(context, 320),
                curve: cleanEase,
                tween: Tween(end: selected ? 1 : 0),
                // 缩放取自插件的 SCALE_ASPECT = 97：背景行 0.97、当前行 1.0。
                // 不做水平位移，位置稳定不发飘。
                builder: (context, emphasis, child) => Transform.scale(
                  scale: .97 + .03 * emphasis,
                  alignment: widget.centered
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: child,
                ),
                child: AnimatedDefaultTextStyle(
                  duration: motionTime(context, 220),
                  curve: stateEase,
                  style: style.copyWith(
                    color: selected ? activeInk : inactiveInk,
                    shadows: mainShadows,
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
              builder: (_, amount, child) =>
                  _ScoreEdgeFade(strength: amount, child: child),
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
          // 鼠标移入歌词区即“去雾”：取消虚化与淡出，让所有歌词恢复清晰可读；
          // 只做透明度/模糊还原，不加任何底色或胶囊高亮。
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
