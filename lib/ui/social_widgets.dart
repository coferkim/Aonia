import 'package:cupertino_ui/cupertino_ui.dart';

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
  });
  final Future<SocialPage<T>> Function(int page, String cursor) load;
  final String Function(T item) identity;
  final Widget Function(T item, List<T> items) row;
  final int start;
  final double bottom;
  final String empty;
  final Widget? header, loading, loadingMore;
  final List<T> Function(List<T>)? order;
  final bool sliver;
  @override
  State<SocialFeed<T>> createState() => _SocialFeedState<T>();
}

class _SocialFeedState<T> extends State<SocialFeed<T>> {
  final _items = <T>[], _known = <String>{};
  late int? _next = widget.start;
  String _cursor = '';
  Object? _error;
  bool _busy = false, _retryReset = false;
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

  @override
  Widget build(BuildContext context) {
    final visible = widget.order?.call(_items) ?? _items;
    final list = SliverPadding(
      padding: EdgeInsets.fromLTRB(
        pageInset(MediaQuery.sizeOf(context).width),
        12,
        pageInset(MediaQuery.sizeOf(context).width),
        widget.bottom,
      ),
      sliver: SliverList.builder(
        itemCount: _items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return widget.header ?? const SizedBox.shrink();
          if (index <= _items.length) {
            final item = visible[index - 1];
            return softSwap(
              context,
              alignment: Alignment.centerLeft,
              child: KeyedSubtree(
                key: ValueKey(widget.identity(item)),
                child: widget.row(item, visible),
              ),
            );
          }
          if (_busy) {
            return softSwap(
              context,
              child: KeyedSubtree(
                key: ValueKey(_items.isEmpty ? 'feed-loading' : 'feed-more'),
                child: _items.isEmpty
                    ? (widget.loading ??
                          const TrackListSkeleton(count: 6, showActions: false))
                    : (widget.loadingMore ??
                          const TrackListSkeleton(
                            count: 2,
                            showActions: false,
                          )),
              ),
            );
          }
          if (_error != null) {
            return softSwap(
              context,
              child: SocialNotice(
                key: const ValueKey('error'),
                socialError(_error),
                onAction: () => _read(reset: _retryReset),
              ),
            );
          }
          if (_items.isEmpty && _next == null) {
            return softSwap(context, child: SocialNotice(widget.empty));
          }
          return softSwap(
            context,
            child: _next == null
                ? const SizedBox.shrink()
                : Center(child: ActionPill('加载更多', onTap: _read)),
          );
        },
      ),
    );
    if (widget.sliver) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motionTime(context, stateDuration),
        curve: stateEase,
        builder: (context, value, child) =>
            SliverOpacity(opacity: value, sliver: child),
        child: list,
      );
    }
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
