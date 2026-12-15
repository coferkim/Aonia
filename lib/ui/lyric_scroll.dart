part of 'lyric_view.dart';

typedef _LineSpec = ({
  double width,
  TextStyle style,
  TextStyle translationStyle,
  double translationGap,
  bool showTranslation,
  TextScaler scaler,
  TextDirection direction,
  Locale? locale,
  TextHeightBehavior? behavior,
  double padding,
});

class _LineMap {
  _LineMap(this.lines, this.spec) {
    final painter = TextPainter(
      textDirection: spec.direction,
      textScaler: spec.scaler,
      locale: spec.locale,
      textHeightBehavior: spec.behavior,
    );
    final repeated = <(String, String?), double>{};
    try {
      for (final line in lines) {
        final translation = spec.showTranslation ? line.translation : null;
        final key = (line.text, translation);
        final height = repeated.putIfAbsent(key, () {
          painter.text = TextSpan(style: spec.style, text: line.text);
          painter.layout(maxWidth: spec.width);
          var total = painter.height.ceilToDouble();
          if (translation != null && translation.isNotEmpty) {
            painter.text = TextSpan(
              style: spec.translationStyle,
              text: translation,
            );
            painter.layout(maxWidth: spec.width);
            total += spec.translationGap + painter.height.ceilToDouble();
          }
          return total + 2 * spec.padding;
        });
        starts.add(starts.last + height);
      }
    } finally {
      painter.dispose();
    }
  }
  final List<LyricLine> lines;
  final _LineSpec spec;
  final starts = <double>[0];
  double extent(int index) => starts[index + 1] - starts[index];
}

class _ScoreController extends ScrollController {
  _ScoreController() : super(keepScrollOffset: false);
  bool reduceMotion = false;
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ScorePosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    reduced: () => reduceMotion,
  );
  void follow(double offset, {required bool animate}) =>
      (position as _ScorePosition).glide(
        offset,
        animate: animate,
        wheel: false,
      );
}

class _ScoreRows extends SliverChildBuilderDelegate {
  _ScoreRows(this.map, NullableIndexedWidgetBuilder builder)
    : super(
        builder,
        childCount: map.lines.length,
        addAutomaticKeepAlives: false,
      );
  final _LineMap map;
  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => map.starts.last;
}

class _ScoreEdgeFade extends SingleChildRenderObjectWidget {
  const _ScoreEdgeFade({required this.strength, required super.child});

  final double strength;

  @override
  _RenderScoreEdgeFade createRenderObject(BuildContext context) =>
      _RenderScoreEdgeFade(strength);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScoreEdgeFade renderObject,
  ) {
    renderObject.strength = strength;
  }
}

class _RenderScoreEdgeFade extends RenderProxyBox {
  _RenderScoreEdgeFade(this._strength);

  double _strength;

  set strength(double value) {
    if (_strength == value) return;
    final wasComposited = alwaysNeedsCompositing;
    _strength = value;
    if (alwaysNeedsCompositing != wasComposited) {
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _strength > 0;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!alwaysNeedsCompositing || size.isEmpty) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    final edge = white.withValues(alpha: 1 - _strength);
    final mid = white.withValues(alpha: 1 - _strength * .42);
    final fraction = math.min(.16, 56 / size.height);
    final half = fraction * .45;
    final mask = (layer as ShaderMaskLayer? ?? ShaderMaskLayer())
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [edge, mid, white, white, mid, edge],
        stops: [0, half, fraction, 1 - fraction, 1 - half, 1],
      ).createShader(Offset.zero & size)
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}

class _ScoreGlide extends BallisticScrollActivity {
  _ScoreGlide(
    ScrollActivityDelegate delegate,
    Simulation simulation,
    TickerProvider vsync,
    this.target,
    this.wheel,
  ) : super(delegate, simulation, vsync, false);
  final double target;
  final bool wheel;

  @override
  void applyNewDimensions() {
    final position = delegate as ScrollPosition;
    if (target < position.minScrollExtent ||
        target > position.maxScrollExtent) {
      delegate.goIdle();
    }
  }
}

class _ScorePosition extends ScrollPositionWithSingleContext {
  _ScorePosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.reduced,
  }) : super(keepScrollOffset: false);
  final bool Function() reduced;

  void glide(double target, {required bool animate, required bool wheel}) {
    final end = target.clamp(minScrollExtent, maxScrollExtent);
    final previous = activity;
    // Seeking across many screens should not spin the entire lyric list.
    if (!animate || (!wheel && (end - pixels).abs() > viewportDimension * 2)) {
      if ((pixels - end).abs() > .1 || previous is _ScoreGlide) jumpTo(end);
      return;
    }
    if (previous is _ScoreGlide &&
        previous.target == end &&
        previous.wheel == wheel) {
      return;
    }
    final distance = end - pixels;
    if (distance.abs() < .1) {
      jumpTo(end);
      return;
    }
    final speed = previous?.velocity ?? 0;
    final inherited = speed.sign == distance.sign
        ? speed.clamp(-distance.abs() * 14, distance.abs() * 14)
        : 0.0;
    final spring = SpringDescription.withDurationAndBounce(
      duration: Duration(milliseconds: wheel ? 210 : 580),
      bounce: 0,
    );
    beginActivity(
      _ScoreGlide(
        this,
        ScrollSpringSimulation(
          spring,
          pixels,
          end,
          inherited,
          tolerance: const Tolerance(distance: .18, velocity: 2),
        ),
        context.vsync,
        end,
        wheel,
      ),
    );
  }

  @override
  void pointerScroll(double delta) {
    if (reduced() || delta == 0) {
      super.pointerScroll(delta);
      return;
    }
    final previous = activity;
    final pending = previous is _ScoreGlide && previous.wheel
        ? previous.target
        : pixels;
    final base = (pending - pixels) * delta < 0 ? pixels : pending;
    glide(base + delta, animate: true, wheel: true);
  }
}
