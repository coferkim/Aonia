part of 'design.dart';

class _SkeletonTone extends InheritedWidget {
  const _SkeletonTone({required this.animated, required super.child});
  final bool animated;

  static bool animatedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonTone>()?.animated ??
      false;

  @override
  bool updateShouldNotify(_SkeletonTone oldWidget) =>
      animated != oldWidget.animated;
}

class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({
    super.key,
    required this.child,
    this.padding,
    this.scrollable = false,
  });
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool scrollable;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

ui.FragmentProgram? _waterSkeletonProgram;
bool _loadingWaterSkeleton = false;

Future<ui.FragmentProgram?> _ensureWaterSkeletonProgram() async {
  if (_waterSkeletonProgram != null) return _waterSkeletonProgram;
  if (_loadingWaterSkeleton) return null;
  _loadingWaterSkeleton = true;
  try {
    return _waterSkeletonProgram = await ui.FragmentProgram.fromAsset(
      'shaders/water_skeleton.frag',
    );
  } on Exception {
    return null;
  } finally {
    _loadingWaterSkeleton = false;
  }
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _shader = _waterSkeletonProgram?.fragmentShader();
    if (_shader == null) {
      unawaited(
        _ensureWaterSkeletonProgram().then((program) {
          if (mounted && program != null && _shader == null) {
            setState(() => _shader = program.fragmentShader());
          }
        }),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context)) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final animated = !quiet(context);
    final base = colors.ink.withValues(
      alpha: colors.high
          ? (colors.dark ? .18 : .16)
          : (colors.dark ? .075 : .068),
    );
    // Keep base and highlight on the exact same neutral hue (colors.ink) so
    // gradient interpolation never creates muddy dark-grey metallic bands on
    // either side of the highlight.
    final highlight = colors.dark
        ? colors.ink.withValues(alpha: colors.high ? .28 : .145)
        : colors.ink.withValues(alpha: colors.high ? .07 : .022);

    Widget content = widget.scrollable
        ? SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            primary: false,
            padding: widget.padding,
            child: widget.child,
          )
        : widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    content = _SkeletonTone(animated: animated, child: content);

    if (animated) {
      final shader = _shader;
      content = RepaintBoundary(
        child: AnimatedBuilder(
          animation: _motion,
          builder: (context, child) {
            final phase = _motion.value;
            return ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) {
                if (shader != null && !bounds.isEmpty) {
                  shader
                    ..setFloat(0, bounds.left)
                    ..setFloat(1, bounds.top)
                    ..setFloat(2, bounds.width)
                    ..setFloat(3, bounds.height)
                    ..setFloat(4, phase)
                    ..setFloat(5, base.r)
                    ..setFloat(6, base.g)
                    ..setFloat(7, base.b)
                    ..setFloat(8, base.a)
                    ..setFloat(9, highlight.r)
                    ..setFloat(10, highlight.g)
                    ..setFloat(11, highlight.b)
                    ..setFloat(12, highlight.a);
                  return shader;
                }
                final t = Curves.easeInOut.transform(phase);
                final cx = -1.2 + t * 2.4;
                final cy = math.sin(phase * math.pi * 2) * .28;
                return RadialGradient(
                  center: Alignment(cx, cy),
                  radius: 1.15,
                  colors: [highlight, base],
                  stops: const [0, 1],
                ).createShader(bounds);
              },
              child: child,
            );
          },
          child: content,
        ),
      );
    }

    return Semantics(
      label: '载入中',
      excludeSemantics: true,
      child: IgnorePointer(child: ExcludeFocus(child: content)),
    );
  }
}

class SkeletonBone extends StatelessWidget {
  const SkeletonBone({
    super.key,
    this.width,
    this.height,
    this.radius = 8,
    this.circle = false,
    this.opacity = 1,
  });
  final double? width, height;
  final double radius, opacity;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final animated = _SkeletonTone.animatedOf(context);
    final baseAlpha = colors.high
        ? (colors.dark ? .18 : .16)
        : (colors.dark ? .09 : .072);
    final fill = animated
        ? white.withValues(alpha: opacity)
        : colors.ink.withValues(alpha: baseAlpha * opacity);
    return SizedBox(
      width: circle ? height : (width ?? double.infinity),
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

const _titleWidths = [.54, .68, .44, .62, .56, .48, .66, .42];
const _detailWidths = [.30, .38, .26, .34, .28, .36, .32, .24];

Widget _trackSkeletonTile({
  required int index,
  required bool compact,
  required bool numbered,
  required bool avatarCircle,
  required bool showActions,
  required bool narrow,
}) {
  final art = avatarCircle ? 46.0 : (compact ? 42.0 : 50.0);
  final radius = compact ? 11.0 : 13.0;
  final titleFactor = _titleWidths[index % _titleWidths.length];
  final detailFactor = _detailWidths[index % _detailWidths.length];
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 7 : 11),
    child: Row(
      children: [
        if (numbered) ...[
          const SizedBox(
            width: 30,
            child: Center(
              child: SkeletonBone(
                width: 16,
                height: 12,
                radius: 5,
                opacity: .72,
              ),
            ),
          ),
        ],
        SkeletonBone(
          width: art,
          height: art,
          radius: radius,
          circle: avatarCircle,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: titleFactor,
                child: SkeletonBone(
                  height: compact ? 14 : 15,
                  radius: 6,
                ),
              ),
              const SizedBox(height: 7),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: detailFactor,
                child: const SkeletonBone(
                  height: 11,
                  radius: 5,
                  opacity: .72,
                ),
              ),
            ],
          ),
        ),
        if (showActions && !narrow) ...[
          const SizedBox(width: 12),
          if (!compact) ...[
            const SkeletonBone(width: 32, height: 11, radius: 5, opacity: .65),
            const SizedBox(width: 12),
          ],
          const SkeletonBone(height: 24, circle: true, opacity: .70),
          const SizedBox(width: 14),
          const SkeletonBone(height: 24, circle: true, opacity: .70),
        ],
      ],
    ),
  );
}

Widget _trackSkeletonBody({
  required int count,
  required bool compact,
  required bool numbered,
  required bool split,
  required bool avatarCircle,
  required bool showActions,
}) => LayoutBuilder(
  builder: (context, bounds) {
    final narrow = bounds.maxWidth < 470;
    final twoCol =
        split &&
        bounds.maxWidth >= 710 &&
        MediaQuery.textScalerOf(context).scale(16) <= 21;
    if (!twoCol) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            _trackSkeletonTile(
              index: i,
              compact: compact,
              numbered: numbered,
              avatarCircle: avatarCircle,
              showActions: showActions,
              narrow: narrow,
            ),
        ],
      );
    }
    final rows = (count + 1) ~/ 2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              Expanded(
                child: _trackSkeletonTile(
                  index: r * 2,
                  compact: compact,
                  numbered: numbered,
                  avatarCircle: avatarCircle,
                  showActions: showActions,
                  narrow: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: r * 2 + 1 < count
                    ? _trackSkeletonTile(
                        index: r * 2 + 1,
                        compact: compact,
                        numbered: numbered,
                        avatarCircle: avatarCircle,
                        showActions: showActions,
                        narrow: true,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ],
    );
  },
);

class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({
    super.key,
    this.count = 8,
    this.compact = false,
    this.numbered = false,
    this.split = false,
    this.avatarCircle = false,
    this.showActions = true,
    this.padding = EdgeInsets.zero,
    this.scrollable = false,
  });
  final int count;
  final bool compact, numbered, split, avatarCircle, showActions, scrollable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    padding: padding,
    scrollable: scrollable,
    child: _trackSkeletonBody(
      count: count,
      compact: compact,
      numbered: numbered,
      split: split,
      avatarCircle: avatarCircle,
      showActions: showActions,
    ),
  );
}

Widget _coverSkeletonGrid({required int rows, required bool caption}) =>
    LayoutBuilder(
      builder: (context, bounds) {
        final scaler = MediaQuery.textScalerOf(context);
        final (:columns, :gap) = coverGridLayout(bounds.maxWidth, scaler);
        final tile = CoverTileLayout.forWidth(
          (bounds.maxWidth - (columns - 1) * gap) / columns,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var row = 0; row < rows; row++)
              Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap,
                  children: [
                    for (var col = 0; col < columns; col++)
                      Expanded(
                        child: Padding(
                          padding: tile.padding,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: SkeletonBone(radius: tile.artRadius),
                              ),
                              SizedBox(height: tile.titleGap),
                              SizedBox(
                                height: tile.titleHeight(scaler),
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: const [
                                      .84,
                                      .68,
                                      .76,
                                      .62,
                                      .80,
                                    ][(row * columns + col) % 5],
                                    child: SkeletonBone(
                                      height: scaler.scale(tile.titleSize) * .8,
                                      radius: 6,
                                    ),
                                  ),
                                ),
                              ),
                              if (caption) ...[
                                const SizedBox(height: 6),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: const [
                                    .46,
                                    .38,
                                    .52,
                                    .42,
                                  ][(row * columns + col) % 4],
                                  child: const SkeletonBone(
                                    height: 11,
                                    radius: 5,
                                    opacity: .7,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );

class CoverGridSkeleton extends StatelessWidget {
  const CoverGridSkeleton({
    super.key,
    this.rows = 2,
    this.caption = false,
    this.padding = EdgeInsets.zero,
    this.scrollable = false,
  });
  final int rows;
  final bool caption, scrollable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    padding: padding,
    scrollable: scrollable,
    child: _coverSkeletonGrid(rows: rows, caption: caption),
  );
}

class SidebarPlaylistsSkeleton extends StatelessWidget {
  const SidebarPlaylistsSkeleton({super.key, this.count = 7});
  final int count;

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    scrollable: true,
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Row(
              children: [
                const SkeletonBone(width: 32, height: 32, radius: 9),
                const SizedBox(width: 9),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: const [.74, .56, .82, .64, .48, .70, .60][i %
                        7],
                    child: const SkeletonBone(height: 12, radius: 5),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class WorkspaceSkeleton extends StatelessWidget {
  const WorkspaceSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final side = pageInset(width);
    final wide = width >= 630;
    return SkeletonShimmer(
      scrollable: true,
      padding: EdgeInsets.fromLTRB(side, 10, side, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonBone(height: wide ? 184 : 152, radius: 28),
          const SizedBox(height: 24),
          const SkeletonBone(width: 92, height: 20, radius: 8),
          const SizedBox(height: 10),
          _trackSkeletonBody(
            count: wide ? 6 : 4,
            compact: true,
            numbered: false,
            split: true,
            avatarCircle: false,
            showActions: true,
          ),
          const SizedBox(height: 22),
          const SkeletonBone(width: 92, height: 20, radius: 8),
          const SizedBox(height: 12),
          _coverSkeletonGrid(rows: 2, caption: false),
        ],
      ),
    );
  }
}

class FmCardSkeleton extends StatelessWidget {
  const FmCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final side = pageInset(MediaQuery.sizeOf(context).width);
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      primary: false,
      padding: EdgeInsets.fromLTRB(side, 18, side, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 302),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: .84),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: colors.line.withValues(alpha: .55)),
              boxShadow: [
                BoxShadow(
                  color: colors.ink.withValues(alpha: .06),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const SkeletonShimmer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: SkeletonBone(radius: 20),
                  ),
                  SizedBox(height: 14),
                  FractionallySizedBox(
                    widthFactor: .72,
                    child: SkeletonBone(height: 18, radius: 7),
                  ),
                  SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: .46,
                    child: SkeletonBone(height: 13, radius: 6, opacity: .72),
                  ),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      SkeletonBone(width: 64, height: 14, radius: 6, opacity: .7),
                      Spacer(),
                      SkeletonBone(height: 36, circle: true),
                      SizedBox(width: 6),
                      SkeletonBone(height: 36, circle: true, opacity: .78),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LyricsSkeleton extends StatelessWidget {
  const LyricsSkeleton({super.key, this.centered = false});
  final bool centered;

  @override
  Widget build(BuildContext context) {
    const widths = [.56, .74, .46, .82, .62, .48, .66];
    const opacities = [.46, .72, 1.0, .92, .74, .56, .40];
    return SkeletonShimmer(
      scrollable: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widths.length; i++) ...[
            if (i > 0) const SizedBox(height: 18),
            FractionallySizedBox(
              widthFactor: widths[i],
              child: SkeletonBone(
                height: i == 2 ? 22 : 18,
                radius: 9,
                opacity: opacities[i],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final side = pageInset(MediaQuery.sizeOf(context).width);
    return SkeletonShimmer(
      scrollable: true,
      padding: EdgeInsets.fromLTRB(side, 12, side, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SkeletonBone(height: 184, radius: 26),
          const SizedBox(height: 18),
          const Row(
            children: [
              SkeletonBone(width: 152, height: 42, radius: 22),
              Spacer(),
              SkeletonBone(height: 36, circle: true, opacity: .75),
              SizedBox(width: 8),
              SkeletonBone(height: 36, circle: true, opacity: .75),
            ],
          ),
          const SizedBox(height: 14),
          _trackSkeletonBody(
            count: 6,
            compact: false,
            numbered: false,
            split: false,
            avatarCircle: false,
            showActions: false,
          ),
        ],
      ),
    );
  }
}

class ConversationSkeleton extends StatelessWidget {
  const ConversationSkeleton({
    super.key,
    this.count = 6,
    this.scrollable = true,
  });
  final int count;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    const widths = [210.0, 156.0, 240.0, 178.0, 132.0, 224.0];
    const heights = [48.0, 40.0, 62.0, 44.0, 40.0, 54.0];
    return SkeletonShimmer(
      scrollable: scrollable,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: i.isEven
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widths[i % widths.length]),
                  child: SkeletonBone(
                    width: double.infinity,
                    height: heights[i % heights.length],
                    radius: 20,
                    opacity: i.isEven ? .92 : .78,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget _postSkeletonCards(int count) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < count; i++)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SkeletonBone(height: 40, circle: true),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FractionallySizedBox(
                        widthFactor: const [.34, .42, .28][i % 3],
                        child: const SkeletonBone(height: 14, radius: 6),
                      ),
                      const SizedBox(height: 6),
                      const SkeletonBone(
                        width: 72,
                        height: 10,
                        radius: 5,
                        opacity: .68,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FractionallySizedBox(
              widthFactor: const [.88, .76, .92][i % 3],
              child: const SkeletonBone(height: 14, radius: 6),
            ),
            const SizedBox(height: 8),
            FractionallySizedBox(
              widthFactor: const [.62, .54, .70][i % 3],
              child: const SkeletonBone(height: 14, radius: 6, opacity: .82),
            ),
            const SizedBox(height: 12),
            const SkeletonBone(height: 62, radius: 16, opacity: .74),
          ],
        ),
      ),
  ],
);

class PostFeedSkeleton extends StatelessWidget {
  const PostFeedSkeleton({
    super.key,
    this.count = 3,
    this.padding = EdgeInsets.zero,
    this.scrollable = false,
  });
  final int count;
  final EdgeInsetsGeometry padding;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    padding: padding,
    scrollable: scrollable,
    child: _postSkeletonCards(count),
  );
}

class CommentListSkeleton extends StatelessWidget {
  const CommentListSkeleton({
    super.key,
    this.count = 5,
    this.compact = false,
    this.padding = EdgeInsets.zero,
    this.scrollable = false,
  });
  final int count;
  final bool compact, scrollable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    padding: padding,
    scrollable: scrollable,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? 8 : 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBone(height: compact ? 28 : 38, circle: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FractionallySizedBox(
                        widthFactor: const [.32, .40, .28, .36, .30][i % 5],
                        child: SkeletonBone(
                          height: compact ? 12 : 13,
                          radius: 5,
                          opacity: .84,
                        ),
                      ),
                      const SizedBox(height: 7),
                      FractionallySizedBox(
                        widthFactor: const [.90, .78, .84, .70, .94][i % 5],
                        child: SkeletonBone(
                          height: compact ? 13 : 14,
                          radius: 6,
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 6),
                        FractionallySizedBox(
                          widthFactor: const [.56, .48, .64, .42, .58][i % 5],
                          child: const SkeletonBone(
                            height: 13,
                            radius: 6,
                            opacity: .78,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class WikiSkeleton extends StatelessWidget {
  const WikiSkeleton({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return SkeletonShimmer(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: colors.line.withValues(alpha: .45)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SkeletonBone(
                    width: const [64.0, 82.0, 56.0, 74.0][i % 4],
                    height: 12,
                    radius: 5,
                    opacity: .72,
                  ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: const [.72, .86, .58, .78][i % 4],
                    child: const SkeletonBone(height: 16, radius: 6),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
