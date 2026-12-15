import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

import '../features/service.dart';
import '../features/social.dart';
import '../studio/track.dart';
import 'design.dart';
import 'cloud_art.dart';
import 'feature_layout.dart';

Future<void> openSocial(BuildContext context, Widget page) =>
    Navigator.of(context).push(featureRoute(context, page));

class SocialImage extends StatelessWidget {
  const SocialImage(
    this.url, {
    super.key,
    this.size = 46,
    this.person = true,
    this.radius,
  });
  final String? url;
  final double size;
  final bool person;
  final double? radius;
  @override
  Widget build(BuildContext context) {
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    final thumbnail = cloudThumbnail(url, pixels);
    final fallback = ColoredBox(
      color: palette(context).fill,
      child: Center(
        child: Icon(
          person ? CupertinoIcons.person : CupertinoIcons.music_albums,
          color: palette(context).accent,
          size: size * .48,
        ),
      ),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius ?? (person ? size : 17)),
        child: SizedBox.square(
          dimension: size,
          child: thumbnail == null
              ? fallback
              : CloudArt(thumbnail, pixels: pixels, placeholder: fallback),
        ),
      ),
    );
  }
}

class SocialNotice extends StatelessWidget {
  const SocialNotice(
    this.message, {
    super.key,
    this.onAction,
    this.label = '重试',
    this.icon = CupertinoIcons.bubble_left_bubble_right,
  });
  final String message, label;
  final VoidCallback? onAction;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: palette(context).muted, size: 30),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: type(15, color: palette(context).muted),
        ),
        if (onAction != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ActionPill(label, onTap: onAction),
          ),
      ],
    ),
  );
}

String socialError(Object? error) =>
    error is FeatureFailure ? error.message : '暂时无法连接网易云';

/// Keep the same [child] mounted as selection mode opens and closes. Swapping
/// parents would dispose each cover and restart its asynchronous artwork load.
class TrackSelection extends StatelessWidget {
  const TrackSelection({
    super.key,
    required this.editing,
    required this.checked,
    required this.title,
    required this.onSelect,
    required this.child,
    this.selectionKey,
  });
  final bool editing, checked;
  final String title;
  final VoidCallback? onSelect;
  final Widget child;
  final Key? selectionKey;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerLeft,
    children: [
      AnimatedPadding(
        padding: EdgeInsets.only(left: editing ? 30 : 0),
        duration: motionTime(context, 190),
        curve: cleanEase,
        child: ExcludeFocus(
          excluding: editing,
          child: IgnorePointer(
            ignoring: editing,
            child: ExcludeSemantics(excluding: editing, child: child),
          ),
        ),
      ),
      if (editing)
        Positioned.fill(
          top: 3,
          bottom: 3,
          child: SpringTap(
            key: selectionKey,
            label: '选择 $title',
            selected: checked,
            hint: false,
            radius: 15,
            pressedScale: .997,
            onTap: onSelect,
            child: Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                duration: motionTime(context, 170),
                curve: cleanEase,
                tween: Tween(begin: 0, end: 1),
                builder: (context, t, child) => Transform.scale(
                  scale: quiet(context) ? 1 : t,
                  child: child,
                ),
                child: softSwap(
                  context,
                  millis: feedbackTime,
                  child: Icon(
                    checked
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                    key: ValueKey(checked),
                    size: 21,
                    color: checked
                        ? palette(context).lyricInk
                        : palette(context).muted,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Owned by a page, so a temporary empty search, retry or refresh cannot
/// replay the opening cascade. The ticker lives only on the mounted sliver.
class TrackListEntrance {
  TrackListEntrance() : _unfoldAt = null;

  // Count from the click, not from the network response. On a fast response
  // let the incoming page settle into view before revealing the first track.
  // On a slow one the first track can start as soon as the data is ready.
  TrackListEntrance.playlist({required bool embedded})
    : _unfoldAt =
          SchedulerBinding.instance.currentFrameTimeStamp +
          Duration(milliseconds: embedded ? 205 : 350);

  final Duration? _unfoldAt;
  bool _played = false;

  Widget sliver({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
  }) => _TrackSliver(
    entrance: this,
    itemCount: itemCount,
    itemBuilder: itemBuilder,
  );
}

class _TrackSliver extends StatefulWidget {
  const _TrackSliver({
    required this.entrance,
    required this.itemCount,
    required this.itemBuilder,
  });

  final TrackListEntrance entrance;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<_TrackSliver> createState() => _TrackSliverState();
}

class _TrackSliverState extends State<_TrackSliver>
    with SingleTickerProviderStateMixin {
  AnimationController? _clock;
  ScrollPosition? _scroll;
  final _fades = <Animation<double>>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context)) _finish();
    if (widget.entrance._played || widget.itemCount == 0) return;
    widget.entrance._played = true;
    final position = Scrollable.maybeOf(context)?.position;
    if (quiet(context) ||
        position == null ||
        position.isScrollingNotifier.value ||
        position.hasPixels && position.pixels > 0) {
      return;
    }

    final unfoldAt = widget.entrance._unfoldAt;
    final unfold = unfoldAt != null;
    final lead = unfold
        ? (unfoldAt - SchedulerBinding.instance.currentFrameTimeStamp)
              .inMilliseconds
              .clamp(0, 350)
        : 0;
    final fade = unfold ? 380 : 215;
    final rows = widget.itemCount.clamp(
      1,
      (MediaQuery.sizeOf(context).height / (unfold ? 66 : 56)).ceil().clamp(
        1,
        48,
      ),
    );
    final step = rows <= 1
        ? 0
        : unfold
        ? (810 / (rows - 1)).floor().clamp(1, 82)
        : (255 / (rows - 1)).floor().clamp(1, 29);
    final total = lead + fade + step * (rows - 1);
    final clock = _clock = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    for (var index = 0; index < rows; index++) {
      final start = lead + step * index;
      _fades.add(
        Tween(begin: unfold ? 0.0 : .10, end: 1.0)
            .chain(
              CurveTween(
                curve: Interval(
                  start / total,
                  (start + fade) / total,
                  curve: unfold
                      ? const Cubic(.24, .55, .23, 1)
                      : Curves.easeOutCubic,
                ),
              ),
            )
            .animate(clock),
      );
    }
    _scroll = position..addListener(_finish);
    clock.forward().whenCompleteOrCancel(_detach);
  }

  void _detach() {
    _scroll?.removeListener(_finish);
    _scroll = null;
  }

  void _finish() {
    final clock = _clock;
    if (clock != null && clock.isAnimating) clock.value = 1;
  }

  @override
  void dispose() {
    _detach();
    _clock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: widget.itemCount,
    itemBuilder: (context, index) {
      final row = widget.itemBuilder(context, index);
      if (index >= _fades.length) return row;
      final progress = _fades[index];
      final unfold = widget.entrance._unfoldAt != null;
      return FadeTransition(
        key: ValueKey('track-entrance-$index'),
        opacity: progress,
        child: unfold
            ? ClipRect(
                key: ValueKey('playlist-unfold-$index'),
                clipper: _TrackOpening(progress),
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, -.52),
                    end: Offset.zero,
                  ).animate(progress),
                  child: row,
                ),
              )
            : row,
      );
    },
  );
}

// Reserve the final scroll extent from frame one. The moving lower edge
// exposes each song from the top and clips its hit region to the visible part.
// Reclip during paint without laying out the sliver or rebuilding the artwork.
class _TrackOpening extends CustomClipper<Rect> {
  _TrackOpening(this.progress) : super(reclip: progress);

  final Animation<double> progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * progress.value);

  @override
  bool shouldReclip(_TrackOpening oldClipper) =>
      oldClipper.progress != progress;
}

class SocialFeed<T> extends StatefulWidget {
  const SocialFeed({
    super.key,
    required this.load,
    required this.identity,
    required this.row,
    required this.empty,
    this.header,
    this.sliver = false,
    this.start = 0,
    this.bottom = 28,
    this.order,
    this.loading,
    this.loadingMore,
    this.trackEntrance,
    this.emptyActionLabel,
    this.onEmptyAction,
  });
  final Future<SocialPage<T>> Function(int page, String cursor) load;
  final String Function(T item) identity;
  final Widget Function(T item, List<T> items) row;
  final int start;
  final double bottom;
  final String empty;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  final Widget? header, loading, loadingMore;
  final List<T> Function(List<T>)? order;
  final bool sliver;
  final TrackListEntrance? trackEntrance;
  @override
  State<SocialFeed<T>> createState() => _SocialFeedState<T>();
}

class _SocialFeedState<T> extends State<SocialFeed<T>> {
  final _items = <T>[], _known = <String>{};
  late int? _next = widget.start;
  String _cursor = '';
  Object? _error;
  bool _busy = false, _refreshing = false, _retryReset = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read({bool reset = false}) async {
    if (!reset && (_busy || _next == null)) return;
    final generation = ++_generation,
        page = reset ? widget.start : _next!,
        cursor = reset ? '' : _cursor;
    setState(() {
      _busy = true;
      _refreshing = reset && _items.isNotEmpty;
      _error = null;
    });
    try {
      final chunk = await widget.load(page, cursor);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (reset) {
          _items.clear();
          _known.clear();
        }
        _items.addAll(
          chunk.items.where((entry) => _known.add(widget.identity(entry))),
        );
        _next = chunk.next == page && chunk.cursor == cursor
            ? null
            : chunk.next;
        _cursor = chunk.cursor;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _retryReset = reset;
          _error = error;
        });
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Widget _status() {
    if (_busy) {
      // The pull-to-refresh control already shows progress above the rows.
      if (_refreshing) return const SizedBox.shrink();
      if (_items.isEmpty) {
        return widget.loading ??
            const TrackListSkeleton(count: 6, showActions: false);
      }
      return widget.loadingMore ??
          const TrackListSkeleton(count: 2, showActions: false);
    }
    if (_error != null) {
      return SocialNotice(
        socialError(_error),
        onAction: () => _read(reset: _retryReset),
      );
    }
    if (_next != null) {
      return Center(child: ActionPill('加载更多', onTap: _read));
    }
    if (_items.isEmpty) {
      return SocialNotice(
        widget.empty,
        label: widget.emptyActionLabel ?? '重试',
        onAction: widget.onEmptyAction,
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.order?.call(_items) ?? _items;
    final side = pageInset(MediaQuery.sizeOf(context).width);
    Widget row(BuildContext context, int index) {
      final item = visible[index];
      return softSwap(
        context,
        alignment: Alignment.topLeft,
        child: KeyedSubtree(
          key: ValueKey(widget.identity(item)),
          child: widget.row(item, visible),
        ),
      );
    }

    final list = SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 12, side, widget.bottom),
      // A status can span many rows. Sharing its list slot with a real item
      // keeps the outgoing skeleton's full height until a crossfade finishes.
      sliver: SliverMainAxisGroup(
        slivers: [
          if (widget.header != null) SliverToBoxAdapter(child: widget.header),
          if (visible.isNotEmpty)
            widget.trackEntrance?.sliver(
                  itemCount: visible.length,
                  itemBuilder: row,
                ) ??
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: .32, end: 1),
                  duration: motionTime(context, 185),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) =>
                      SliverOpacity(opacity: value, sliver: child),
                  child: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: row,
                  ),
                ),
          SliverToBoxAdapter(child: _status()),
        ],
      ),
    );
    if (widget.sliver) return list;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        GlassRefresh(onRefresh: () => _read(reset: true)),
        list,
      ],
    );
  }
}
