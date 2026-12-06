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
import 'player_ambience.dart';

part 'lyric_scroll.dart';

enum LyricDensity {
  standard(28, 1.4, 10),
  compact(23, 1.22, 6),
  landscape(26, 1.3, 10.5),
  spacious(35, 1.4, 20);

  const LyricDensity(this.fontSize, this.leading, this.padding);
  final double fontSize, leading, padding;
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
  @override
  void initState() {
    super.initState();
    widget.studio.timeline.addListener(sync);
    widget.studio.addListener(sync);
    active = activeLyric(widget.lines, widget.studio.timeline.value.position);
    playing = widget.studio.playing;
  }

  void sync() {
    final next = activeLyric(
      widget.lines,
      widget.studio.timeline.value.position,
    );
    final nowPlaying = widget.studio.playing;
    if (next != active || nowPlaying != playing) {
      setState(() {
        active = next;
        playing = nowPlaying;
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
  });
  final List<LyricLine> lines;
  final int active;
  final ValueChanged<int>? onSeek;
  final LyricDensity density;
  final bool textHitOnly, centered, playing;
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
    final compact = density == LyricDensity.compact;
    final emphasisInk = Color.lerp(
      colors.lyricInk,
      colors.ink,
      colors.dark ? .10 : .19,
    )!;
    final inset = compact ? 2.0 : 10.0, textInset = compact ? 7.0 : 5.0;
    final defaults = DefaultTextStyle.of(context);
    final style = defaults.style
        .merge(
          type(
            density.fontSize,
            height: density.leading,
            weight: FontWeight.w600,
          ),
        )
        .merge(
          MediaQuery.boldTextOf(context)
              ? const TextStyle(fontWeight: FontWeight.bold)
              : null,
        );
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
          scaler: scaler,
          direction: direction,
          locale: locale,
          behavior: textHeightBehavior,
          padding: density.padding,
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
            final distance = colors.high || browsing || widget.active < 0
                ? 0.0
                : (widget.active - index).abs().clamp(0, 5).toDouble();
            final canSeek = line.time != null && widget.onSeek != null;
            void seek() {
              if (canSeek) widget.onSeek!(index);
            }

            final words = TweenAnimationBuilder<double>(
              tween: Tween(end: distance),
              curve: cleanEase,
              duration: motionTime(context, 350),
              builder: (_, depth, child) {
                final defocus = math.max(0.0, depth - .70);
                final sigma = defocus * defocus * (compact ? .23 : .33);
                return Opacity(
                  opacity: 1 - .93 * (depth / 5),
                  child: ImageFiltered(
                    enabled: sigma > .01,
                    imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: child,
                  ),
                );
              },
              child: Text(
                line.text,
                maxLines: null,
                softWrap: true,
                textAlign: widget.centered ? TextAlign.center : TextAlign.start,
              ),
            );
            final text = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: textInset,
                vertical: density.padding,
              ),
              child: TweenAnimationBuilder<double>(
                duration: motionTime(context, 240),
                curve: cleanEase,
                tween: Tween(end: selected ? 1 : 0),
                builder: (context, emphasis, child) => Transform.translate(
                  offset: Offset(
                    (widget.centered
                            ? 0
                            : compact
                            ? 4
                            : 11) *
                        (1 - emphasis),
                    0,
                  ),
                  child: Transform.scale(
                    scale: .82 + .18 * emphasis,
                    alignment: widget.centered
                        ? Alignment.center
                        : Alignment.centerLeft,
                    child: child,
                  ),
                ),
                child: AnimatedDefaultTextStyle(
                  duration: motionTime(context, 220),
                  curve: stateEase,
                  style: style.copyWith(
                    color: selected ? emphasisInk : colors.muted,
                    shadows: [
                      Shadow(
                        color: colors.accent.withValues(
                          alpha: selected && !colors.high
                              ? (colors.dark ? .76 : .58)
                              : 0,
                        ),
                        blurRadius: 8,
                      ),
                      Shadow(
                        color: colors.accent.withValues(
                          alpha: selected && !colors.high
                              ? (colors.dark ? .54 : .40)
                              : 0,
                        ),
                        blurRadius: 20,
                      ),
                      Shadow(
                        color: colors.accent.withValues(
                          alpha: selected && !colors.high
                              ? (colors.dark ? .34 : .24)
                              : 0,
                        ),
                        blurRadius: 38,
                      ),
                    ],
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
