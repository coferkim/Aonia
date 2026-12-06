import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart' show Ticker;

import '../features/social.dart';
import 'design.dart';
import 'social_widgets.dart';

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
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: SpringTap(
      label: widget.title,
      hint: false,
      hoverTint: false,
      selected: widget.selected,
      onTap: widget.onOpen,
      child: widget.layout(
        TweenAnimationBuilder<double>(
          duration: motionTime(context, 220),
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
  });
  final String name, caption;
  final String? image;
  final VoidCallback onOpen;

  @override
  State<ShelfTile> createState() => _ShelfTileState();
}

class _ShelfTileState extends State<ShelfTile>
    with SingleTickerProviderStateMixin {
  late final _sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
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
            label: widget.name,
            hint: false,
            hoverTint: false,
            radius: radius,
            onTap: widget.onOpen,
            child: TweenAnimationBuilder<double>(
              duration: motionTime(context, 220),
              curve: cleanEase,
              tween: Tween(end: _hovered && !reduced ? 1 : 0),
              builder: (_, lift, child) => Transform.scale(
                scale: 1 + .042 * lift,
                transformHitTests: false,
                child: child,
              ),
              child: AnimatedContainer(
                key: const ValueKey('shelf-hover-card'),
                duration: motionTime(context, 220),
                curve: cleanEase,
                decoration: BoxDecoration(
                  color: _hovered
                      ? colors.surface.withValues(alpha: colors.dark ? .80 : .94)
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
                    width: 1.8,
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
                              duration: motionTime(context, 220),
                              curve: cleanEase,
                              tween: Tween(end: _hovered && !reduced ? 1 : 0),
                              builder: (_, value, child) => Transform.scale(
                                scale: 1 + .024 * value,
                                transformHitTests: false,
                                child: child,
                              ),
                              child: SocialImage(
                                widget.image,
                                size: artEdge,
                                person: false,
                                radius: tile.artRadius,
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
                              duration: motionTime(context, 160),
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
                                    final peak = colors.dark ? .26 : .54;
                                    final edge = colors.dark ? .06 : .12;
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

class _CoverGridCell extends StatefulWidget {
  const _CoverGridCell({
    super.key,
    required this.pointer,
    required this.child,
  });
  final ValueNotifier<Offset?> pointer;
  final Widget child;

  @override
  State<_CoverGridCell> createState() => _CoverGridCellState();
}

class _CoverGridCellState extends State<_CoverGridCell>
    with SingleTickerProviderStateMixin {
  final _matrix = ValueNotifier<Matrix4>(Matrix4.identity());
  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  double _rx = 0, _ry = 0, _sx = 0, _sy = 0;
  double _targetRx = 0, _targetRy = 0, _targetSx = 0, _targetSy = 0;

  @override
  void initState() {
    super.initState();
    widget.pointer.addListener(_updateTarget);
  }

  @override
  void didUpdateWidget(_CoverGridCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pointer != widget.pointer) {
      oldWidget.pointer.removeListener(_updateTarget);
      widget.pointer.addListener(_updateTarget);
      _updateTarget();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateTarget();
  }

  void _updateTarget() {
    if (!mounted) return;
    final reduced = quiet(context);
    final cursor = reduced ? null : widget.pointer.value;
    if (cursor == null) {
      _targetRx = 0;
      _targetRy = 0;
      _targetSx = 0;
      _targetSy = 0;
    } else {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.attached && box.hasSize) {
        final center = box.localToGlobal(box.size.center(Offset.zero));
        final radius = math.max(1.0, math.max(box.size.width, box.size.height) * .55);
        final u = (cursor.dx - center.dx) / radius;
        final v = (cursor.dy - center.dy) / radius;
        final d2 = u * u + v * v;
        if (d2 > 22) {
          _targetRx = 0;
          _targetRy = 0;
          _targetSx = 0;
          _targetSy = 0;
        } else {
          final falloff = math.exp(-.18 * d2);
          final tx = u * falloff;
          final ty = v * falloff;
          _targetRy = -tx * .175;
          _targetRx = ty * .175;
          _targetSx = tx * 3.0;
          _targetSy = ty * 3.0;
        }
      }
    }
    if (reduced) {
      _stopTicking();
      _rx = _ry = _sx = _sy = 0;
      _publish();
      return;
    }
    if ((_rx - _targetRx).abs() > .0004 ||
        (_ry - _targetRy).abs() > .0004 ||
        (_sx - _targetSx).abs() > .02 ||
        (_sy - _targetSy).abs() > .02) {
      _ensureTicking();
    }
  }

  void _ensureTicking() {
    _ticker ??= createTicker(_onTick);
    if (!_ticker!.isActive) {
      _lastTick = Duration.zero;
      _ticker!.start();
    }
  }

  void _stopTicking() {
    if (_ticker?.isActive == true) _ticker!.stop();
    _lastTick = Duration.zero;
  }

  void _publish() {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, .0014)
      ..translateByDouble(_sx, _sy, 0, 1)
      ..rotateX(_rx)
      ..rotateY(_ry);
    _matrix.value = matrix;
  }

  void _onTick(Duration elapsed) {
    if (!mounted) {
      _stopTicking();
      return;
    }
    final dt = _lastTick == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, .05);
    _lastTick = elapsed;
    final factor = 1 - math.exp(-dt * 18.0);
    _rx += (_targetRx - _rx) * factor;
    _ry += (_targetRy - _ry) * factor;
    _sx += (_targetSx - _sx) * factor;
    _sy += (_targetSy - _sy) * factor;
    if ((_rx - _targetRx).abs() <= .0004 &&
        (_ry - _targetRy).abs() <= .0004 &&
        (_sx - _targetSx).abs() <= .02 &&
        (_sy - _targetSy).abs() <= .02) {
      _rx = _targetRx;
      _ry = _targetRy;
      _sx = _targetSx;
      _sy = _targetSy;
      _stopTicking();
    }
    _publish();
  }

  @override
  void dispose() {
    widget.pointer.removeListener(_updateTarget);
    _ticker?.dispose();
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

class _CoverGridState extends State<CoverGrid> {
  final _pointer = ValueNotifier<Offset?>(null);
  int _activeRows = 0;

  void _enterRow(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    _activeRows++;
    _pointer.value = event.position;
  }

  void _hoverRow(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (_activeRows == 0) _activeRows = 1;
    _pointer.value = event.position;
  }

  void _exitRow() {
    _activeRows = math.max(0, _activeRows - 1);
    if (_activeRows == 0) {
      scheduleMicrotask(() {
        if (mounted && _activeRows == 0) _pointer.value = null;
      });
    }
  }

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, bounds) {
      final (:columns, :gap) = coverGridLayout(
        bounds.crossAxisExtent,
        MediaQuery.textScalerOf(context),
      );
      return SliverList.builder(
        itemCount: (widget.count + columns - 1) ~/ columns,
        itemBuilder: (context, row) => MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.translucent,
          onEnter: _enterRow,
          onHover: _hoverRow,
          onExit: (event) {
            if (event.kind == PointerDeviceKind.mouse) _exitRow();
          },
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
                            pointer: _pointer,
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
  });
  final Future<SocialPage<T>> Function() read;
  final Widget Function(T item, int index) tile;
  final String empty;
  final double bottom;
  @override
  State<CoverShelf<T>> createState() => _CoverShelfState<T>();
}

class _CoverShelfState<T> extends State<CoverShelf<T>> {
  late Future<SocialPage<T>> data = widget.read();
  Future<void> refresh() async {
    setState(() => data = widget.read());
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
