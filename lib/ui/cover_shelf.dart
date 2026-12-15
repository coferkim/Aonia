import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart' show Ticker;

import '../features/social.dart';
import 'design.dart';
import 'social_widgets.dart';
import 'tilt_surface.dart' show TiltSpring;

class CoverLink extends StatefulWidget {
  const CoverLink({
    super.key,
    required this.title,
    required this.onOpen,
    required this.cover,
    required this.layout,
    this.selected,
  });
  final String title;
  final VoidCallback onOpen;
  final Widget cover;
  final Widget Function(Widget cover) layout;
  final bool? selected;
  @override
  State<CoverLink> createState() => _CoverLinkState();
}

class _CoverLinkState extends State<CoverLink> {
  bool hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (event) {
      if (event.kind == PointerDeviceKind.mouse) setState(() => hover = true);
    },
    onExit: (_) => setState(() => hover = false),
    child: SpringTap(
      label: widget.title,
      hint: false,
      hoverTint: false,
      selected: widget.selected,
      onTap: widget.onOpen,
      child: widget.layout(
        TweenAnimationBuilder<double>(
          duration: motionTime(context, feedbackTime),
          curve: cleanEase,
          tween: Tween(end: hover && !quiet(context) ? 1 : 0),
          builder: (_, value, child) => Transform.rotate(
            angle: -.038 * value,
            child: Transform.scale(scale: 1 + .055 * value, child: child),
          ),
          child: widget.cover,
        ),
      ),
    ),
  );
}

class ShelfTile extends StatefulWidget {
  const ShelfTile({
    super.key,
    required this.name,
    required this.image,
    required this.onOpen,
    this.caption = '',
    this.trackCount,
    this.wrapArtwork,
  });
  final String name, caption;
  final int? trackCount;
  final Widget Function(BuildContext, Widget)? wrapArtwork;
  final String? image;
  final VoidCallback onOpen;

  @override
  State<ShelfTile> createState() => _ShelfTileState();
}

class _ShelfTileState extends State<ShelfTile>
    with SingleTickerProviderStateMixin {
  late final _sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 390),
  );
  bool _hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context) && (_sheen.isAnimating || _sheen.value != 0)) {
      _sheen.reset();
    }
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  void _setHover(PointerEvent event, bool value) {
    if (event.kind != PointerDeviceKind.mouse || _hovered == value) return;
    setState(() => _hovered = value);
    if (value && !quiet(context)) {
      _sheen.forward(from: 0);
    } else if (!value && quiet(context)) {
      _sheen.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final reduced = quiet(context);
    final showSheen = _hovered && !reduced;
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final tile = CoverTileLayout.forWidth(box.maxWidth);
        final artEdge = math.max(0.0, box.maxWidth - tile.padding.horizontal);
        final radius = tile.artRadius + tile.padding.left * .8;
        final cardRadius = BorderRadius.circular(radius);
        final borderColor = colors.high
            ? colors.accent
            : colors.dark
            ? white.withValues(alpha: .22)
            : colors.accent.withValues(alpha: .38);
        return MouseRegion(
          onEnter: (event) => _setHover(event, true),
          onExit: (event) => _setHover(event, false),
          child: SpringTap(
            label: (widget.trackCount ?? 0) > 0
                ? '${widget.name}，${widget.trackCount} 首'
                : widget.name,
            hint: false,
            hoverTint: false,
            radius: radius,
            onTap: widget.onOpen,
            child: TweenAnimationBuilder<double>(
              duration: motionTime(context, feedbackTime),
              curve: cleanEase,
              tween: Tween(end: _hovered && !reduced ? 1 : 0),
              builder: (_, lift, child) => Transform.scale(
                scale: 1 + .009 * lift,
                transformHitTests: false,
                child: child,
              ),
              child: AnimatedContainer(
                key: const ValueKey('shelf-hover-card'),
                duration: motionTime(context, feedbackTime),
                curve: cleanEase,
                decoration: BoxDecoration(
                  color: _hovered
                      ? colors.surface.withValues(
                          alpha: colors.dark ? .80 : .94,
                        )
                      : colors.surface.withValues(alpha: 0),
                  borderRadius: cardRadius,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xff0b0d14).withValues(
                        alpha: _hovered ? (colors.dark ? .34 : .12) : 0,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: cardRadius,
                  border: Border.all(
                    width: 1,
                    color: _hovered
                        ? borderColor
                        : borderColor.withValues(alpha: 0),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: cardRadius,
                  child: Stack(
                    children: [
                      Padding(
                        padding: tile.padding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TweenAnimationBuilder<double>(
                              duration: motionTime(context, feedbackTime),
                              curve: cleanEase,
                              tween: Tween(end: _hovered && !reduced ? 1 : 0),
                              builder: (_, value, child) => Transform.scale(
                                scale: 1 + .024 * value,
                                transformHitTests: false,
                                child: child,
                              ),
                              child: _ShelfArtwork(
                                image: widget.image,
                                edge: artEdge,
                                radius: tile.artRadius,
                                trackCount: widget.trackCount,
                                wrapArtwork: widget.wrapArtwork,
                              ),
                            ),
                            SizedBox(height: tile.titleGap),
                            SizedBox(
                              height: tile.titleHeight(textScaler),
                              child: Text(
                                widget.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: type(
                                  tile.titleSize,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (widget.caption.isNotEmpty)
                              Text(
                                widget.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(12, color: colors.muted),
                              ),
                          ],
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: AnimatedOpacity(
                              key: const ValueKey('shelf-hover-sheen'),
                              opacity: showSheen ? 1 : 0,
                              duration: motionTime(context, feedbackTime),
                              curve: stateEase,
                              onEnd: () {
                                if (!_hovered &&
                                    (_sheen.isAnimating || _sheen.value != 0)) {
                                  _sheen.reset();
                                }
                              },
                              child: RepaintBoundary(
                                child: AnimatedBuilder(
                                  animation: _sheen,
                                  builder: (context, _) {
                                    final progress = _sheen.value;
                                    if (progress <= 0 || progress >= 1) {
                                      return const SizedBox.shrink();
                                    }
                                    final sweep = Curves.ease.transform(
                                      progress,
                                    );
                                    final slide = -1.56 + sweep * 3.12;
                                    final peak = colors.dark ? .16 : .27;
                                    final edge = colors.dark ? .025 : .055;
                                    return DecoratedBox(
                                      key: const ValueKey(
                                        'shelf-hover-sheen-beam',
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment(
                                            slide - .56,
                                            slide - .36,
                                          ),
                                          end: Alignment(
                                            slide + .56,
                                            slide + .36,
                                          ),
                                          colors: [
                                            clear,
                                            white.withValues(alpha: edge),
                                            white.withValues(alpha: peak),
                                            white.withValues(alpha: edge),
                                            clear,
                                          ],
                                          stops: const [0, .24, .5, .76, 1],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShelfArtwork extends StatelessWidget {
  const _ShelfArtwork({
    required this.image,
    required this.edge,
    required this.radius,
    required this.trackCount,
    required this.wrapArtwork,
  });
  final String? image;
  final double edge, radius;
  final int? trackCount;
  final Widget Function(BuildContext, Widget)? wrapArtwork;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final count = trackCount ?? 0;
    final artwork = SocialImage(
      image,
      size: edge,
      person: false,
      radius: radius,
    );
    final borderRadius = BorderRadius.circular(radius);
    final step = edge < 140 ? 1.7 : 2.8;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (trackCount != null)
          for (final i in [2, 1])
            Positioned(
              top: -i * step,
              left: edge * .053 * i,
              right: edge * .053 * i,
              height: radius * 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  color: Color.lerp(
                    colors.paper,
                    colors.muted,
                    i == 1 ? .34 : .18,
                  ),
                ),
              ),
            ),
        Container(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x130d111c),
                blurRadius: 9,
                offset: Offset(0, 4),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: colors.rule, width: .75),
          ),
          child: wrapArtwork?.call(context, artwork) ?? artwork,
        ),
        if (count > 0 &&
            edge >= 84 &&
            edge >=
                44 +
                    MediaQuery.textScalerOf(context).scale(11) *
                        count.toString().length)
          Positioned(
            bottom: 7,
            right: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: const Color(0xbe0b101a),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      CupertinoIcons.music_note_list,
                      color: white,
                      size: 12,
                    ),
                    const SizedBox(width: 4),
                    Text('$count', style: mono(11, color: white), maxLines: 1),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CoverGridCell extends StatefulWidget {
  const _CoverGridCell({super.key, required this.grid, required this.child});
  final _CoverGridState grid;
  final Widget child;

  @override
  State<_CoverGridCell> createState() => _CoverGridCellState();
}

class _CoverGridCellState extends State<_CoverGridCell> {
  final _matrix = ValueNotifier<Matrix4>(Matrix4.identity());
  final _x = TiltSpring(), _y = TiltSpring(), _lift = TiltSpring();
  double _edge = 0;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    widget.grid._attach(this);
  }

  @override
  void didUpdateWidget(_CoverGridCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.grid != widget.grid) {
      oldWidget.grid._cells.remove(this);
      widget.grid._attach(this);
    }
  }

  void _reset() {
    _active = false;
    _x.reset();
    _y.reset();
    _lift.reset();
    _matrix.value = Matrix4.identity();
  }

  void _aim(Offset? cursor, double gap) {
    double u = 0, v = 0, weight = 0;
    if (cursor != null) {
      // The outer box never moves. Use its layout coordinates for hit testing
      // and force calculation so the transformed art cannot chase itself.
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.attached && box.hasSize && !box.size.isEmpty) {
        _edge = box.size.width;
        final delta = cursor - box.localToGlobal(box.size.center(Offset.zero));
        u = delta.dx / (box.size.width + gap);
        v = delta.dy / (box.size.height + gap);
        final d2 = u * u + v * v;
        // Work in cell pitches so large titles and narrow grids have the same
        // reach. The soft cutoff keeps even diagonal neighbors responsive.
        if (d2 < 9) {
          final rim = ((9 - d2) / 3).clamp(0.0, 1.0);
          weight = math.exp(-.49 * d2) * rim * rim * (3 - 2 * rim);
        }
      }
    }
    if (weight == 0 && !_active && _lift.value == 0) return;
    _x.target = weight == 0 ? 0 : u * weight;
    _y.target = weight == 0 ? 0 : v * weight;
    _lift.target = weight;
    _active = true;
  }

  bool _advance(double dt) {
    if (!_active) return false;
    final rate = 24 + _lift.target * 18;
    final xMoving = _x.advance(dt, rate);
    final yMoving = _y.advance(dt, rate);
    final lifting = _lift.advance(dt, rate);
    _active = xMoving || yMoving || lifting;
    if (!_active && _lift.value == 0) {
      _reset();
      return false;
    }
    final x = _x.value, y = _y.value;
    final lift = _lift.value;
    final pull = math.min(12.0, _edge * .068);
    final scale = 1 + lift * .033;
    _matrix.value = Matrix4.identity()
      ..translateByDouble(
        x * pull,
        y * pull * .86 - lift * math.min(10.0, _edge * .055),
        0,
        1,
      )
      ..setEntry(3, 2, .00155)
      ..rotateX(y * .325)
      ..rotateY(-x * .39)
      ..rotateZ(x * .052)
      ..scaleByDouble(scale, scale, 1, 1);
    return _active;
  }

  @override
  void dispose() {
    widget.grid._cells.remove(this);
    _matrix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ValueListenableBuilder<Matrix4>(
      valueListenable: _matrix,
      child: RepaintBoundary(child: widget.child),
      builder: (_, matrix, child) => Transform(
        alignment: Alignment.center,
        transform: matrix,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}

class CoverGrid extends StatefulWidget {
  const CoverGrid({super.key, required this.count, required this.item});
  final int count;
  final IndexedWidgetBuilder item;

  @override
  State<CoverGrid> createState() => _CoverGridState();
}

class _CoverGridState extends State<CoverGrid>
    with SingleTickerProviderStateMixin {
  final _cells = <_CoverGridCellState>{};
  late final Ticker _ticker = createTicker(_frame);
  Duration? _lastTick;
  Offset? _cursor;
  bool _dirty = false, _reduced = false;
  double _gap = 0;
  int? _activeRow;

  void _attach(_CoverGridCellState cell) {
    _cells.add(cell);
    if (_cursor != null) _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = quiet(context);
    if (_reduced) {
      _ticker.stop();
      _cursor = null;
      _activeRow = null;
      for (final cell in _cells) {
        cell._reset();
      }
    }
  }

  // Coalesce high-rate pointer samples and scroll notifications into one
  // geometry pass per rendered frame. At rest there is no scheduled ticker.
  void _schedule() {
    _dirty = true;
    if (!_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  void _frame(Duration elapsed) {
    final dt = _lastTick == null
        ? 1 / 120
        : (elapsed - _lastTick!).inMicroseconds / 1e6;
    _lastTick = elapsed;
    var moving = false;
    for (final cell in _cells) {
      if (_dirty) cell._aim(_cursor, _gap);
      if (cell._advance(dt)) moving = true;
    }
    _dirty = false;
    if (!moving) _ticker.stop();
  }

  void _follow(PointerEvent event, int row) {
    if (_reduced || event.kind != PointerDeviceKind.mouse) return;
    _activeRow = row;
    if (_cursor == event.position) return;
    _cursor = event.position;
    _schedule();
  }

  void _exit(PointerEvent event, int row) {
    if (event.kind != PointerDeviceKind.mouse || _activeRow != row) return;
    _activeRow = null;
    _cursor = null;
    _schedule();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, bounds) {
      final (:columns, :gap) = coverGridLayout(
        bounds.crossAxisExtent,
        MediaQuery.textScalerOf(context),
      );
      _gap = gap;
      if (_cursor != null) _schedule();
      return SliverList.builder(
        itemCount: (widget.count + columns - 1) ~/ columns,
        itemBuilder: (context, row) => MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.translucent,
          onEnter: (event) => _follow(event, row),
          onHover: (event) => _follow(event, row),
          onExit: (event) => _exit(event, row),
          child: Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: gap,
              children: [
                for (var column = 0; column < columns; column++)
                  Expanded(
                    child: row * columns + column < widget.count
                        ? _CoverGridCell(
                            key: ValueKey('cover-cell-$row-$column'),
                            grid: this,
                            child: widget.item(context, row * columns + column),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class CoverShelf<T> extends StatefulWidget {
  const CoverShelf({
    super.key,
    required this.read,
    required this.empty,
    required this.tile,
    required this.bottom,
    this.initialItems,
    this.onLoaded,
  });
  final Future<SocialPage<T>> Function() read;
  final Widget Function(T item, int index) tile;
  final String empty;
  final double bottom;
  final List<T>? initialItems;
  final ValueChanged<List<T>>? onLoaded;
  @override
  State<CoverShelf<T>> createState() => _CoverShelfState<T>();
}

class _CoverShelfState<T> extends State<CoverShelf<T>> {
  late Future<SocialPage<T>> data = _load();
  Future<SocialPage<T>> _load() async {
    final page = await widget.read();
    widget.onLoaded?.call(page.items);
    return page;
  }

  Future<void> refresh() async {
    setState(() => data = _load());
    await data.then<void>((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final side = pageInset(MediaQuery.sizeOf(context).width);
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        GlassRefresh(onRefresh: refresh),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 8, side, widget.bottom),
          sliver: FutureBuilder<SocialPage<T>>(
            future: data,
            initialData: widget.initialItems != null
                ? SocialPage<T>(widget.initialItems!)
                : null,
            builder: (context, result) {
              final items = result.data?.items;
              if (!result.hasError && items != null && items.isNotEmpty) {
                return CoverGrid(
                  count: items.length,
                  item: (_, index) => widget.tile(items[index], index),
                );
              }
              return SliverToBoxAdapter(
                child: result.hasError
                    ? SocialNotice(socialError(result.error), onAction: refresh)
                    : items == null
                    ? const CoverGridSkeleton(rows: 3, caption: true)
                    : SocialNotice(widget.empty),
              );
            },
          ),
        ),
      ],
    );
  }
}
