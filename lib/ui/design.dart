import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart'
    show BoxParentData, PipelineOwner, RenderShiftedBox;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import 'appearance.dart';

part 'glass_controls.dart';
part 'backdrop_picture.dart';
part 'skeleton.dart';

const cleanEase = Cubic(.23, 1, .32, 1);
const stateEase = Curves.easeInOutSine;
const sheetEase = Cubic(.32, .72, 0, 1);
const feedbackTime = 150;
const pageTime = 245;
const stateDuration = 220;
const clear = Color(0x00000000), white = Color(0xffffffff);

/// Formats a like / red-heart count: exact integer under 10,000,
/// and compact `Nw+` (e.g. `46w+`, `100w+`) at or above 10,000.
String formatLikeCount(int count) {
  if (count <= 0) return '0';
  if (count < 10000) return '$count';
  return '${count ~/ 10000}w+';
}

const systemFallback = [
  'PingFang SC',
  'Microsoft YaHei',
  'Noto Sans CJK SC',
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
];
String get systemFace => switch (defaultTargetPlatform) {
  TargetPlatform.iOS || TargetPlatform.macOS => 'CupertinoSystemText',
  TargetPlatform.windows => 'Microsoft YaHei',
  TargetPlatform.android => 'Roboto',
  _ => 'sans-serif',
};

const windowCaptionHeight = 36.0;

class BrandInCaption extends InheritedWidget {
  const BrandInCaption({super.key, required this.shown, required super.child});
  final bool shown;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandInCaption>()?.shown ??
      false;
  @override
  bool updateShouldNotify(BrandInCaption oldWidget) => shown != oldWidget.shown;
}

class StudioPalette {
  const StudioPalette(
    this.dark,
    this.high, [
    this.tint = StudioTint.graphite,
    this.rgb,
    this.antiGhosting = false,
    this.finish = GlassFinish.balanced,
  ]);
  final GlassFinish finish;

  // A refracted image already fills the lens. Tint it before painting the
  // specular rim so changing the finish never hides the optical edge.
  double get lensTint => switch (finish) {
    GlassFinish.airy => 0,
    GlassFinish.balanced => .18,
    GlassFinish.rich => .46,
  };

  double glassAlpha(double balanced) {
    if (high) return 1;
    if (antiGhosting) return .94;
    return (balanced + switch (finish) {
      GlassFinish.airy => -.18,
      GlassFinish.balanced => 0.0,
      GlassFinish.rich => .18,
    }).clamp(.08, .98);
  }
  final int? rgb;
  final StudioTint tint;
  final bool dark, high, antiGhosting;
  bool get _androidSoftDark =>
      defaultTargetPlatform == TargetPlatform.android && dark && !high;
  Color get paper {
    if (dark) {
      if (antiGhosting && !high) return const Color(0xff1d2029);
      if (_androidSoftDark) return const Color(0xff171a22);
      return const Color(0xff121419);
    }
    return antiGhosting && !high
        ? const Color(0xfff0f2f6)
        : const Color(0xfff6f7fa);
  }

  Color get surface {
    if (dark) {
      return antiGhosting && !high
          ? const Color(0xff262a34)
          : const Color(0xff20232b);
    }
    return antiGhosting && !high ? const Color(0xfff8f9fb) : white;
  }

  Color get ink {
    if (dark) {
      return antiGhosting && !high
          ? const Color(0xffdfe3ec)
          : const Color(0xfff7f7f9);
    }
    return antiGhosting && !high
        ? const Color(0xff242834)
        : const Color(0xff151821);
  }

  Color get muted => high
      ? ink
      : dark
      ? const Color(0xffb6b7c0)
      : const Color(0xff5d616b);
  Color get line => dark ? const Color(0xff45474e) : const Color(0xffd8dbe0);
  Color get fill => dark ? const Color(0xff2b2e37) : const Color(0xffe8eaf0);
  Color get rule => high ? line : ink.withValues(alpha: dark ? .10 : .075);
  Color get accent =>
      rgb == null ? (dark ? tint.dark : tint.light) : Color(0xff000000 | rgb!);
  Color get accentWash => Color.lerp(surface, accent, dark ? .19 : .12)!;
  Color get navWash =>
      high ? surface : Color.lerp(surface, accent, dark ? .13 : .075)!;

  // A very light or very dark custom accent still needs a legible label.
  Color get tabFill => high ? ink : Color.lerp(accent, ink, .1)!;
  Color get tabLabel =>
      tabFill.computeLuminance() > .179 ? const Color(0xff000000) : white;

  Color get lyricInk {
    if (high) return ink;
    final background = paper.computeLuminance();
    for (final mix in [0.0, .25, .5, .75]) {
      final color = Color.lerp(accent, ink, mix)!;
      final light = color.computeLuminance();
      final ratio = light > background
          ? (light + .05) / (background + .05)
          : (background + .05) / (light + .05);
      if (ratio >= 4.5) return color;
    }
    return ink;
  }

  Color get error => dark ? const Color(0xffff8e89) : const Color(0xffb72825);
  LinearGradient get background => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(paper, accent, dark ? .036 : .022)!,
      Color.lerp(paper, surface, .48)!,
      Color.lerp(
        paper,
        dark ? const Color(0xff46557d) : const Color(0xffb2c6e9),
        dark ? .12 : .18,
      )!,
    ],
    stops: const [0, .52, 1],
  );
}

/// Platform-tuned scrollable physics: Android uses clamping physics on standard
/// lists (and fast-decelerating bounce only where CupertinoSliverRefreshControl
/// requires top overscroll) to curb LCD/OLED ghosting while iOS/desktop retain
/// gentle bounce.
ScrollPhysics studioScrollPhysics({
  bool always = true,
  bool pullToRefresh = false,
}) {
  final base = defaultTargetPlatform == TargetPlatform.android
      ? (pullToRefresh
            ? const BouncingScrollPhysics(
                decelerationRate: ScrollDecelerationRate.fast,
              )
            : const ClampingScrollPhysics())
      : const BouncingScrollPhysics();
  return always ? AlwaysScrollableScrollPhysics(parent: base) : base;
}

class StudioScrollBehavior extends CupertinoScrollBehavior {
  const StudioScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      getPlatform(context) == TargetPlatform.android
      ? const ClampingScrollPhysics()
      : super.getScrollPhysics(context);
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => switch (getPlatform(context)) {
    TargetPlatform.windows || TargetPlatform.linux || TargetPlatform.macOS
        when axisDirectionToAxis(details.direction) == Axis.vertical =>
      _StudioDesktopScrollbar(controller: details.controller, child: child),
    _ => child,
  };
}

/// Sleek floating desktop scrollbar that blends tracklessly into the surface
/// at rest and smoothly expands with a fluid transition only when the pointer
/// enters the scrollbar edge zone or drags the thumb.
class _StudioDesktopScrollbar extends RawScrollbar {
  const _StudioDesktopScrollbar({required super.child, super.controller})
    : super(
        thumbVisibility: true,
        interactive: true,
        thickness: 4.5,
        radius: const Radius.circular(6),
        crossAxisMargin: 4,
        mainAxisMargin: 8,
        minThumbLength: 44,
      );

  @override
  RawScrollbarState<_StudioDesktopScrollbar> createState() =>
      _StudioDesktopScrollbarState();
}

class _StudioDesktopScrollbarState
    extends RawScrollbarState<_StudioDesktopScrollbar> {
  static const double _restThickness = 4.5;
  static const double _hoverThickness = 9.5;
  static const double _dragThickness = 10.5;
  static const double _hoverZoneWidth = 20.0;

  late final AnimationController _expand = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 185),
    reverseDuration: const Duration(milliseconds: 230),
  )..addListener(updateScrollbarPainter);

  bool _hovered = false;
  bool _dragging = false;

  @override
  bool get showScrollbar => true;

  @override
  bool get enableGestures => true;

  bool _inScrollbarZone(Offset globalPosition) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    final local = renderObject.globalToLocal(globalPosition);
    final size = renderObject.size;
    if (local.dy < 0 || local.dy > size.height) return false;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final onLeft =
        widget.scrollbarOrientation == ScrollbarOrientation.left ||
        (widget.scrollbarOrientation == null && isRtl);
    if (onLeft) {
      return local.dx >= 0 && local.dx <= _hoverZoneWidth;
    }
    return local.dx >= size.width - _hoverZoneWidth && local.dx <= size.width;
  }

  void _syncExpand() {
    final active = _hovered || _dragging;
    if (quiet(context)) {
      _expand.value = active ? 1.0 : 0.0;
      updateScrollbarPainter();
      return;
    }
    if (active) {
      _expand.forward();
    } else {
      _expand.reverse();
    }
  }

  @override
  void dispose() {
    _expand.dispose();
    super.dispose();
  }

  @override
  void updateScrollbarPainter() {
    if (!mounted) return;
    final colors = palette(context);
    final t = Curves.easeOutCubic.transform(_expand.value);
    final restAlpha = colors.high ? .56 : (colors.dark ? .22 : .16);
    final hotAlpha = colors.high
        ? (_dragging ? .92 : .78)
        : _dragging
        ? (colors.dark ? .68 : .56)
        : (colors.dark ? .52 : .40);
    final thumbAlpha = restAlpha + (hotAlpha - restAlpha) * t;
    final targetThickness = _dragging ? _dragThickness : _hoverThickness;
    final thickness = _restThickness + (targetThickness - _restThickness) * t;
    scrollbarPainter
      ..color = colors.ink.withValues(alpha: thumbAlpha)
      ..trackColor = clear
      ..trackBorderColor = clear
      ..textDirection = Directionality.of(context)
      ..thickness = thickness
      ..radius = Radius.circular(thickness / 2)
      ..trackRadius = Radius.circular(thickness / 2)
      ..crossAxisMargin = 4
      ..mainAxisMargin = 8
      ..minLength = 44
      ..minOverscrollLength = 24
      ..padding = MediaQuery.paddingOf(context)
      ..scrollbarOrientation = widget.scrollbarOrientation
      ..ignorePointer = !enableGestures;
  }

  @override
  void handleHover(PointerHoverEvent event) {
    super.handleHover(event);
    final over = _inScrollbarZone(event.position);
    if (_hovered != over) {
      _hovered = over;
      _syncExpand();
    }
  }

  @override
  void handleHoverExit(PointerExitEvent event) {
    super.handleHoverExit(event);
    if (_hovered) {
      _hovered = false;
      _syncExpand();
    }
  }

  @override
  void handleThumbPressStart(Offset localPosition) {
    super.handleThumbPressStart(localPosition);
    if (!_dragging) {
      _dragging = true;
      _syncExpand();
    }
  }

  @override
  void handleThumbPressEnd(Offset localPosition, Velocity velocity) {
    super.handleThumbPressEnd(localPosition, velocity);
    if (_dragging) {
      _dragging = false;
      _syncExpand();
    }
  }
}

StudioPalette palette(BuildContext context) => StudioPalette(
  CupertinoTheme.brightnessOf(context) == Brightness.dark,
  MediaQuery.highContrastOf(context),
  AppearanceScope.of(context)?.tint ?? StudioTint.graphite,
  AppearanceScope.of(context)?.rgb,
  AppearanceScope.of(context)?.antiGhosting ?? false,
  AppearanceScope.of(context)?.finish ?? GlassFinish.balanced,
);

bool quiet(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.accessibleNavigationOf(context);
Duration motionTime(BuildContext context, [int millis = 200]) {
  if (quiet(context)) return Duration.zero;
  if (AppearanceScope.of(context)?.antiGhosting == true) {
    return Duration(milliseconds: (millis * .55).round().clamp(55, millis));
  }
  return Duration(milliseconds: millis);
}

double pageInset(double width) => width < 600 ? 16 : 32;
// The toolbar and content have 32 logical pixels of padding on either side.
// Retain the original reading width on laptops. Above that, leave 12% of
// the pane on either side of the content, measured after the sidebar.
double pageBodyWidth(double available, {double readingWidth = 920}) =>
    math.min(available, math.max(readingWidth, available * .76 + 64));

double pageGutter(double available) =>
    (available - pageBodyWidth(available)) / 2;

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: constraints.hasBoundedWidth
            ? pageGutter(constraints.maxWidth)
            : 0,
      ),
      child: child,
    ),
  );
}

double dockClearance(bool hasPlayer) => hasPlayer ? 180 : 108;
double detailClearance(bool hasPlayer) => hasPlayer ? 116 : 32;

({int columns, double gap}) coverGridLayout(double width, TextScaler scale) {
  int fit(CoverTileLayout tile, double minimum, double gap) {
    final titleWidth =
        scale.scale(tile.titleSize) * 6 + tile.padding.horizontal;
    return ((width + gap) / (math.max(minimum, titleWidth) + gap)).floor();
  }

  const regularGap = 16.0, compactGap = 10.0;
  final regular = fit(CoverTileLayout.regular, 152, regularGap);
  if (regular >= 3) {
    return (columns: regular.clamp(3, 7), gap: regularGap);
  }
  return (
    columns: fit(CoverTileLayout.compact, 88, compactGap).clamp(1, 3),
    gap: compactGap,
  );
}

enum CoverTileLayout {
  compact(EdgeInsets.fromLTRB(4, 4, 4, 8), 11, 6, 13),
  regular(EdgeInsets.fromLTRB(10, 10, 10, 12), 16, 10, 15);

  const CoverTileLayout(
    this.padding,
    this.artRadius,
    this.titleGap,
    this.titleSize,
  );
  final EdgeInsets padding;
  final double artRadius, titleGap, titleSize;

  static CoverTileLayout forWidth(double width) =>
      width < 152 ? compact : regular;

  double titleHeight(TextScaler scale) =>
      (scale.scale(titleSize) * 1.25).ceilToDouble() * 2;
}

TextStyle type(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w500,
  double height = 1.25,
}) => TextStyle(
  fontFamily: Appearance.activeFont ?? systemFace,
  fontFamilyFallback: systemFallback,
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
  letterSpacing: 0,
);
TextStyle mono(double size, {Color? color}) => type(
  size,
  color: color,
).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

Widget softSwap(
  BuildContext context, {
  required Widget child,
  int millis = stateDuration,
  bool lift = false,
  bool page = false,
  Axis? sizeAxis,
  bool expand = false,
  Alignment alignment = Alignment.center,
}) {
  final moving = !quiet(context);
  return AnimatedSwitcher(
    duration: motionTime(context, page ? pageTime : millis),
    reverseDuration: motionTime(context, page ? 135 : millis),
    switchInCurve: page ? cleanEase : stateEase,
    switchOutCurve: page ? const Cubic(.5, 0, .85, .5) : stateEase,
    layoutBuilder: (current, previous) => Stack(
      fit: expand ? StackFit.expand : StackFit.loose,
      alignment: alignment,
      children: [...previous, ?current].map((entry) {
        final leaving = entry != current;
        return ExcludeFocus(
          key: entry.key,
          excluding: leaving,
          child: ExcludeSemantics(
            excluding: leaving,
            child: IgnorePointer(ignoring: leaving, child: entry),
          ),
        );
      }).toList(),
    ),
    transitionBuilder: (item, animation) {
      final fade = FadeTransition(opacity: animation, child: item);
      if (sizeAxis != null) {
        return SizeTransition(
          axis: sizeAxis,
          alignment: alignment,
          sizeFactor: animation,
          child: fade,
        );
      }
      if (page && moving) {
        return AnimatedBuilder(
          animation: animation,
          child: fade,
          builder: (_, content) => Transform.translate(
            offset: Offset(0, 10 * (1 - animation.value)),
            child: content,
          ),
        );
      }
      return lift && moving
          ? SlideTransition(
              position: Tween(
                begin: const Offset(0, .035),
                end: Offset.zero,
              ).animate(animation),
              child: fade,
            )
          : fade;
    },
    child: child,
  );
}

Widget reveal(
  BuildContext context,
  Widget? child, {
  Axis axis = Axis.vertical,
}) => softSwap(
  context,
  alignment: Alignment.center,
  sizeAxis: axis,
  child: child ?? const SizedBox.shrink(),
);

Widget artworkFrame(
  BuildContext context,
  Widget pixels,
  int? frame,
  bool synchronous,
  Widget placeholder,
) {
  if (synchronous) return pixels;
  return softSwap(
    context,
    expand: true,
    child: frame == null
        ? placeholder
        : KeyedSubtree(key: const ValueKey('pixels'), child: pixels),
  );
}

class SpringTap extends StatefulWidget {
  const SpringTap({
    super.key,
    required this.label,
    required this.child,
    required this.onTap,
    this.radius = 22,
    this.selected,
    this.hint = true,
    this.hoverTint = true,
    this.showFocusRing = true,
    this.pressedScale = .97,
    this.focusNode,
  });
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final bool? selected;
  final bool hint;
  final FocusNode? focusNode;
  final bool hoverTint;
  final bool showFocusRing;
  final double pressedScale;
  @override
  State<SpringTap> createState() => _SpringTapState();
}

class _SpringTapState extends State<SpringTap>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  bool _focus = false, _hover = false;
  int? _pointer;
  Offset _origin = Offset.zero;
  void _press(bool down) {
    if (quiet(context) || widget.onTap == null) {
      _scale.value = 1;
      return;
    }
    _scale.animateWith(
      SpringSimulation(
        SpringDescription.withDurationAndBounce(
          duration: Duration(milliseconds: down ? 135 : 260),
          bounce: down ? 0 : .18,
        ),
        _scale.value,
        down ? widget.pressedScale : 1,
        _scale.velocity,
        snapToEnd: true,
      ),
    );
  }

  void _release(int pointer) {
    if (_pointer != pointer) return;
    _pointer = null;
    _press(false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context) && (_scale.isAnimating || _scale.value != 1)) {
      _scale.value = 1;
    }
  }

  @override
  void didUpdateWidget(SpringTap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && oldWidget.onTap != null) {
      _pointer = null;
      _scale.value = 1;
      _hover = _focus = false;
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context), enabled = widget.onTap != null;
    final content = Semantics(
      button: true,
      label: widget.label,
      selected: widget.selected,
      enabled: enabled,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focus = value),
        onShowHoverHighlight: (value) => setState(() => _hover = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: ScaleTransition(
          scale: _scale,
          child: AnimatedContainer(
            duration: motionTime(context, stateDuration),
            curve: stateEase,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: colors.accent.withValues(
                  alpha: widget.showFocusRing && _focus && enabled ? 1 : 0,
                ),
                width: 2,
              ),
              color: colors.ink.withValues(
                alpha: _hover && enabled && widget.hoverTint ? .055 : 0,
              ),
            ),
            child: Listener(
              onPointerDown: (event) {
                if (!enabled ||
                    _pointer != null ||
                    event.buttons != kPrimaryButton) {
                  return;
                }
                _origin = event.position;
                _pointer = event.pointer;
                _press(true);
              },
              onPointerMove: (event) {
                if ((event.position - _origin).distance > kTouchSlop) {
                  _release(event.pointer);
                }
              },
              onPointerUp: (event) => _release(event.pointer),
              onPointerCancel: (event) => _release(event.pointer),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: widget.onTap,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.hint) return content;
    return _PointerTooltip(
      label: widget.label,
      enabled: enabled,
      child: content,
    );
  }
}

class _TooltipSignal extends ChangeNotifier {
  void ping() => notifyListeners();
}

final _tooltipStages = Expando<_TooltipStage>('aonia-tooltip-stage');

class _TooltipStage {
  _TooltipStage(this.overlay);
  static const _enterDelay = Duration(milliseconds: 300);

  final OverlayState overlay;
  final signal = _TooltipSignal();
  final cursor = ValueNotifier<Offset?>(null);
  OverlayEntry? _entry;
  Object? _owner;
  String _label = '';
  bool _visible = false;
  Timer? _showTimer;

  static _TooltipStage? of(BuildContext context) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return null;
    return _tooltipStages[overlay] ??= _TooltipStage(overlay);
  }

  String get label => _label;
  bool get visible => _visible;

  void enter(Object owner, String label, Offset globalPos) {
    _owner = owner;
    _label = label;
    cursor.value = globalPos;
    if (_entry != null) {
      _showTimer?.cancel();
      _showTimer = null;
      _visible = true;
      signal.ping();
      return;
    }
    _showTimer?.cancel();
    _showTimer = Timer(_enterDelay, () {
      _showTimer = null;
      if (_owner != owner || !overlay.mounted) return;
      _visible = true;
      _ensureEntry();
      signal.ping();
    });
  }

  void move(Object owner, String label, Offset globalPos) {
    if (_owner != owner) {
      enter(owner, label, globalPos);
      return;
    }
    cursor.value = globalPos;
    if (_label != label) {
      _label = label;
      if (_entry != null) signal.ping();
    }
  }

  void updateLabel(Object owner, String label) {
    if (_owner == owner && _label != label) {
      _label = label;
      if (_entry != null) signal.ping();
    }
  }

  void exit(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _showTimer?.cancel();
    _showTimer = null;
    if (_entry == null) return;
    _visible = false;
    signal.ping();
  }

  void dismissNow(Object owner) => exit(owner);

  void detach(Object owner) => exit(owner);

  void _ensureEntry() {
    if (_entry != null || !overlay.mounted) return;
    final entry = OverlayEntry(builder: (_) => _TooltipOverlay(stage: this));
    _entry = entry;
    overlay.insert(entry);
  }

  void onDismissed() {
    if (_visible) return;
    final entry = _entry;
    _entry = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  void overlayDisposed() {
    _showTimer?.cancel();
    _showTimer = null;
    _owner = null;
    _visible = false;
    _entry = null;
  }
}

class _PointerTooltip extends StatefulWidget {
  const _PointerTooltip({
    required this.label,
    required this.enabled,
    required this.child,
  });
  final String label;
  final bool enabled;
  final Widget child;

  @override
  State<_PointerTooltip> createState() => _PointerTooltipState();
}

class _PointerTooltipState extends State<_PointerTooltip> {
  _TooltipStage? _stage;

  _TooltipStage? _resolveStage() => _stage ??= _TooltipStage.of(context);

  void _enter(PointerEvent event) {
    if (!widget.enabled || event.kind == PointerDeviceKind.touch) return;
    _resolveStage()?.enter(this, widget.label, event.position);
  }

  void _move(PointerEvent event) {
    if (!widget.enabled || event.kind == PointerDeviceKind.touch) return;
    _resolveStage()?.move(this, widget.label, event.position);
  }

  @override
  void didUpdateWidget(_PointerTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _stage?.dismissNow(this);
    } else if (widget.label != oldWidget.label) {
      _stage?.updateLabel(this, widget.label);
    }
  }

  @override
  void deactivate() {
    _stage?.detach(this);
    super.deactivate();
  }

  @override
  void dispose() {
    _stage?.detach(this);
    _stage = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _stage?.dismissNow(this),
    child: MouseRegion(
      opaque: false,
      onEnter: _enter,
      onHover: _move,
      onExit: (_) => _stage?.exit(this),
      child: widget.child,
    ),
  );
}

class _TooltipOverlay extends StatefulWidget {
  const _TooltipOverlay({required this.stage});
  final _TooltipStage stage;

  @override
  State<_TooltipOverlay> createState() => _TooltipOverlayState();
}

class _TooltipOverlayState extends State<_TooltipOverlay>
    with TickerProviderStateMixin {
  late final _presence = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    reverseDuration: const Duration(milliseconds: 210),
  );
  late final _curve = CurvedAnimation(
    parent: _presence,
    curve: cleanEase,
    reverseCurve: const Cubic(.2, .85, .45, 1),
  );
  late final _scale = Tween<double>(begin: .92, end: 1.0).animate(_curve);
  late final _lift = Tween<Offset>(
    begin: const Offset(0, .14),
    end: Offset.zero,
  ).animate(_curve);

  @override
  void initState() {
    super.initState();
    widget.stage.signal.addListener(_sync);
    _presence.addStatusListener(_statusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(rebuild: false);
  }

  void _statusChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !widget.stage.visible) {
      widget.stage.onDismissed();
    }
  }

  void _sync({bool rebuild = true}) {
    if (!mounted) return;
    final reduced = quiet(context);
    if (widget.stage.visible) {
      if (reduced) {
        _presence.value = 1;
      } else {
        _presence.forward();
      }
    } else {
      if (reduced) {
        _presence.value = 0;
        widget.stage.onDismissed();
        return;
      }
      _presence.reverse();
    }
    if (rebuild) setState(() {});
  }

  @override
  void dispose() {
    widget.stage.signal.removeListener(_sync);
    _presence.removeStatusListener(_statusChanged);
    _curve.dispose();
    _presence.dispose();
    widget.stage.overlayDisposed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final label = widget.stage.label;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: _SmoothTooltipPosition(
          stage: widget.stage,
          reduceMotion: quiet(context),
          child: FadeTransition(
            opacity: _curve,
            child: SlideTransition(
              position: _lift,
              child: ScaleTransition(
                scale: _scale,
                alignment: Alignment.topLeft,
                child: DefaultTextStyle(
                  style: type(13, color: colors.paper),
                  child: DecoratedBox(
                    key: const ValueKey('hover-tooltip'),
                    decoration: BoxDecoration(
                      color: colors.ink.withValues(
                        alpha: colors.dark ? .94 : .92,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (colors.dark ? white : colors.paper).withValues(
                          alpha: .10,
                        ),
                        width: .75,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xff0b0d14)
                              .withValues(alpha: colors.dark ? .38 : .18),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                        BoxShadow(
                          color: const Color(0xff0b0d14)
                              .withValues(alpha: colors.dark ? .18 : .08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: AnimatedSize(
                      duration: motionTime(context, 180),
                      curve: cleanEase,
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: AnimatedSwitcher(
                          duration: motionTime(context, 140),
                          switchInCurve: cleanEase,
                          switchOutCurve: cleanEase,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: Text(
                            label,
                            key: ValueKey(label),
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmoothTooltipPosition extends SingleChildRenderObjectWidget {
  const _SmoothTooltipPosition({
    required this.stage,
    required this.reduceMotion,
    required super.child,
  });
  final _TooltipStage stage;
  final bool reduceMotion;

  @override
  _RenderSmoothTooltip createRenderObject(BuildContext context) =>
      _RenderSmoothTooltip(stage, reduceMotion);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSmoothTooltip renderObject,
  ) => renderObject
    ..stage = stage
    ..reduceMotion = reduceMotion;
}

class _RenderSmoothTooltip extends RenderShiftedBox {
  _RenderSmoothTooltip(this._stage, this._reduceMotion) : super(null);

  _TooltipStage _stage;
  bool _reduceMotion;
  Offset? _current;
  Offset _target = Offset.zero;
  Ticker? _ticker;
  Duration _lastTick = Duration.zero;

  set stage(_TooltipStage value) {
    if (identical(_stage, value)) return;
    if (attached) _stage.cursor.removeListener(_onCursorChanged);
    _stage = value;
    if (attached) {
      _stage.cursor.addListener(_onCursorChanged);
      _onCursorChanged();
    }
  }

  set reduceMotion(bool value) {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    if (value && _current != null) {
      _stopTicking();
      _current = _target;
      if (child != null) {
        (child!.parentData! as BoxParentData).offset = _current!;
      }
      markNeedsPaint();
    }
  }

  Offset _localCursor() {
    final global = _stage.cursor.value;
    if (global == null) return Offset.zero;
    if (!_stage.overlay.mounted) return global;
    final overlayBox = _stage.overlay.context.findRenderObject() as RenderBox?;
    return overlayBox != null && overlayBox.attached && overlayBox.hasSize
        ? overlayBox.globalToLocal(global)
        : global;
  }

  void _onCursorChanged() {
    if (!attached) return;
    if (hasSize && child != null) {
      _target = _computeTarget(size, child!.size, _localCursor());
      if (_current == null || _reduceMotion) {
        _current = _target;
        (child!.parentData! as BoxParentData).offset = _current!;
        markNeedsPaint();
      } else if ((_current! - _target).distance > .15) {
        _ensureTicking();
      }
    } else {
      markNeedsLayout();
    }
  }

  static Offset _computeTarget(Size area, Size childSize, Offset cursor) {
    const margin = 8.0;
    var left = cursor.dx + 14;
    if (left + childSize.width > area.width - margin) {
      left = cursor.dx - childSize.width - 12;
    }
    var top = cursor.dy + 18;
    if (top + childSize.height > area.height - margin) {
      top = cursor.dy - childSize.height - 14;
    }
    return Offset(
      left.clamp(
        margin,
        math.max(margin, area.width - childSize.width - margin),
      ),
      top.clamp(
        margin,
        math.max(margin, area.height - childSize.height - margin),
      ),
    );
  }

  void _ensureTicking() {
    if (!attached) return;
    _ticker ??= Ticker(_onTick);
    if (!_ticker!.isActive) {
      _lastTick = Duration.zero;
      _ticker!.start();
    }
  }

  void _stopTicking() {
    if (_ticker?.isActive == true) _ticker!.stop();
    _lastTick = Duration.zero;
  }

  void _onTick(Duration elapsed) {
    if (!attached || child == null || _current == null) {
      _stopTicking();
      return;
    }
    final dt = _lastTick == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, .05);
    _lastTick = elapsed;
    final factor = 1 - math.exp(-dt * 24.0);
    final next = Offset.lerp(_current!, _target, factor)!;
    if ((next - _target).distance <= .15) {
      _current = _target;
      _stopTicking();
    } else {
      _current = next;
    }
    (child!.parentData! as BoxParentData).offset = _current!;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _stage.cursor.addListener(_onCursorChanged);
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;
    child.layout(constraints.loosen(), parentUsesSize: true);
    _target = _computeTarget(size, child.size, _localCursor());
    if (_current == null || _reduceMotion) {
      _current = _target;
      _stopTicking();
    } else if ((_current! - _target).distance > .15) {
      _ensureTicking();
    }
    (child.parentData! as BoxParentData).offset = _current!;
  }

  @override
  void detach() {
    _stage.cursor.removeListener(_onCursorChanged);
    _stopTicking();
    super.detach();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ticker = null;
    super.dispose();
  }
}

/// Optical centering compensation for asymmetric glyphs inside circular buttons.
/// A right-pointing play triangle's geometric bounding box sits visually left of
/// its optical center of mass; nudging slightly right centers it cleanly.
Offset opticalIconOffset(IconData icon, double size) =>
    icon == CupertinoIcons.play_fill || icon == CupertinoIcons.play
    ? Offset(size * .085, -size * .015)
    : Offset.zero;

class RoundTool extends StatelessWidget {
  const RoundTool({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.fill,
    this.color,
    this.size = 44,
    this.iconSize = 21,
    this.selected,
    this.hint = true,
    this.focusNode,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? fill, color;
  final double size, iconSize;
  final bool? selected;
  final bool hint;
  final FocusNode? focusNode;
  @override
  Widget build(BuildContext context) => SpringTap(
    label: label,
    focusNode: focusNode,
    hint: hint,
    onTap: onTap,
    radius: 100,
    selected: selected,
    child: AnimatedContainer(
      duration: motionTime(context, stateDuration),
      curve: stateEase,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
      child: TweenAnimationBuilder<Color?>(
        duration: motionTime(context, stateDuration),
        curve: stateEase,
        tween: ColorTween(
          end: onTap == null
              ? palette(context).muted.withValues(alpha: .56)
              : color ?? palette(context).ink,
        ),
        builder: (context, foreground, _) => softSwap(
          context,
          millis: feedbackTime,
          child: Transform.translate(
            key: ValueKey(icon),
            offset: opticalIconOffset(icon, iconSize),
            child: Icon(icon, size: iconSize, color: foreground),
          ),
        ),
      ),
    ),
  );
}

class SmallLabel extends StatelessWidget {
  const SmallLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: mono(13, color: color ?? palette(context).muted),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

class ActionPill extends StatelessWidget {
  const ActionPill(
    this.title, {
    super.key,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.selected,
  });
  final String title;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool primary;
  final bool? selected;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final foreground = onTap == null
        ? colors.muted
        : primary
        ? colors.paper
        : selected == true
        ? colors.accent
        : colors.ink;
    return SpringTap(
      label: title,
      selected: selected,
      hint: false,
      onTap: onTap,
      radius: 30,
      child: AnimatedContainer(
        duration: motionTime(context, stateDuration),
        curve: stateEase,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: onTap != null && primary
              ? colors.ink
              : selected == true
              ? colors.accentWash
              : colors.fill,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              TweenAnimationBuilder<Color?>(
                duration: motionTime(context, stateDuration),
                curve: stateEase,
                tween: ColorTween(end: foreground),
                builder: (context, color, _) => softSwap(
                  context,
                  child: Icon(
                    icon,
                    key: ValueKey(icon),
                    color: color,
                    size: 16,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: AnimatedDefaultTextStyle(
                duration: motionTime(context, stateDuration),
                curve: stateEase,
                style: type(14, color: foreground, weight: FontWeight.w600),
                child: softSwap(
                  context,
                  child: Text(
                    title,
                    key: ValueKey(title),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ModeSelector extends StatelessWidget {
  const ModeSelector(
    this.labels,
    this.index,
    this.onChanged, {
    super.key,
    this.enabled = true,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final scale = MediaQuery.textScalerOf(context);
    final radius = BorderRadius.circular(32);
    final width =
        labels.length *
        (36 +
            scale.scale(14) *
                labels
                    .map((label) => label.length)
                    .reduce((left, right) => left > right ? left : right));
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.fill.withValues(alpha: .68),
          borderRadius: radius,
          border: Border.all(color: colors.line.withValues(alpha: .56)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(
            children: [
              if (index >= 0)
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: motionTime(context, 250),
                    curve: cleanEase,
                    alignment: Alignment(
                      labels.length < 2
                          ? 0
                          : -1 + 2 * index / (labels.length - 1),
                      0,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 1 / labels.length,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          color: colors.tabFill,
                          boxShadow: [
                            if (!colors.high)
                              BoxShadow(
                                color: colors.accent.withValues(alpha: .21),
                                offset: const Offset(0, 2),
                                blurRadius: 6,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final (number, label) in labels.indexed)
                    Expanded(
                      child: SpringTap(
                        key: ValueKey('segment-$label'),
                        label: label,
                        hint: false,
                        selected: number == index,
                        onTap: enabled
                            ? () {
                                if (number != index) onChanged(number);
                              }
                            : null,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 38),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 5,
                            ),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: motionTime(context, stateDuration),
                                curve: stateEase,
                                style: type(
                                  14,
                                  color: number == index
                                      ? colors.tabLabel
                                      : colors.muted,
                                  weight: FontWeight.w600,
                                ),
                                child: Text(label, textAlign: TextAlign.center),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioRow extends StatelessWidget {
  const StudioRow({
    super.key,
    required this.title,
    this.detail,
    this.detailWidget,
    this.leading,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String? detail;
  final Widget? leading, trailing, detailWidget;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final content = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 13)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type(16, color: colors.ink, weight: FontWeight.w600),
                ),
                if (detail != null && detail!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  detailWidget ??
                      Text(
                        detail!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: type(13, color: colors.muted),
                      ),
                ],
              ],
            ),
          ),
          if (trailing != null || onTap != null) ...[
            const SizedBox(width: 6),
            trailing ??
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 15,
                  color: colors.muted,
                ),
          ],
        ],
      ),
    );
    return onTap == null
        ? content
        : SpringTap(
            label: [title, ?detail].join('，'),
            onTap: onTap,
            hint: false,
            child: content,
          );
  }
}

BoxDecoration fieldDecoration(BuildContext context) => BoxDecoration(
  color: palette(context).surface.withValues(alpha: .79),
  border: Border.all(color: palette(context).line.withValues(alpha: .82)),
  borderRadius: BorderRadius.circular(24),
);

class CopyText extends StatelessWidget {
  const CopyText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => SelectableRegion(
    selectionControls: cupertinoTextSelectionHandleControls,
    contextMenuBuilder: (context, state) =>
        CupertinoAdaptiveTextSelectionToolbar.buttonItems(
          buttonItems: state.contextMenuButtonItems,
          anchors: state.contextMenuAnchors,
        ),
    child: Text(text, style: style),
  );
}
