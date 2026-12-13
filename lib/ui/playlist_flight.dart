import 'dart:math' as math;
import 'dart:ui' as ui show Image;
import 'dart:ui' show lerpDouble;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../features/social.dart';
import '../studio/track.dart';
import 'cloud_art.dart';
import 'design.dart';

/// The desktop library and playlist share a route. Keep their transfer above
/// both panes so it can cross the sidebar's clip and the incoming page's fade.
class PlaylistWorkspace extends StatefulWidget {
  const PlaylistWorkspace({
    super.key,
    required this.selection,
    required this.children,
  });

  final SocialPlaylist? selection;
  final List<Widget> children;

  @override
  State<PlaylistWorkspace> createState() => _PlaylistWorkspaceState();
}

typedef _Pose = ({Rect rect, double radius});

class _Transfer {
  _Transfer(this.playlist, this.opening, this.start) : pose = start;
  final SocialPlaylist playlist;
  final bool opening;
  final _Pose start;
  _Pose pose;
}

class _PlaylistWorkspaceState extends State<PlaylistWorkspace>
    with SingleTickerProviderStateMixin {
  final _anchors = <_AnchorState>{};
  _Transfer? _transfer;
  bool _reduced = false;
  late final _motion = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _transfer = null);
    });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = quiet(context);
    if (_reduced && _transfer != null) {
      _motion.stop();
      _transfer = null;
    }
  }

  _Pose? _measure(String id, bool header) {
    final host = context.findRenderObject();
    final match = _anchors
        .where((a) => a.widget.id == id && a.widget.header == header)
        .lastOrNull;
    if (match == null || host is! RenderBox || !host.hasSize) return null;
    final box = match.context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final bounds = MatrixUtils.transformRect(
      box.getTransformTo(host),
      Offset.zero & box.size,
    );
    // A lazily cached row can be mounted while outside its scroll viewport.
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is RenderBox && viewport.hasSize) {
      final clip = MatrixUtils.transformRect(
        viewport.getTransformTo(host),
        Offset.zero & viewport.size,
      );
      if (!clip.contains(bounds.center)) return null;
    }
    if (!(Offset.zero & host.size).contains(bounds.center)) return null;
    return (rect: bounds, radius: match.widget.radius);
  }

  @override
  void didUpdateWidget(PlaylistWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = widget.selection;
    if (current?.id == oldWidget.selection?.id) return;
    final previous = _transfer;
    _motion.stop();
    _transfer = null;
    final list = current ?? oldWidget.selection;
    if (list == null || _reduced) return;
    final origin = previous?.playlist.id == list.id
        ? previous!.pose
        : _measure(list.id, current == null);
    if (origin == null ||
        (current == null && _measure(list.id, false) == null)) {
      return;
    }
    _transfer = _Transfer(list, current != null, origin);
    _motion.duration = Duration(milliseconds: current != null ? 445 : 365);
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FlightScope(
    owner: this,
    active: _transfer,
    child: Stack(
      children: [
        ...widget.children,
        if (_transfer case final flight?)
          AnimatedBuilder(
            key: ValueKey(flight),
            animation: _motion,
            child: RepaintBoundary(
              child: _PlaylistPixels(
                image: flight.playlist.cover,
                local: flight.playlist.isLocal,
                edge: 168,
              ),
            ),
            builder: (context, child) {
              final target = _measure(flight.playlist.id, flight.opening);
              final t = const Cubic(.23, .76, .22, 1).transform(_motion.value);
              final start = flight.start;
              if (target != null) {
                final line = Rect.lerp(start.rect, target.rect, t)!;
                final arc =
                    math.sin(math.pi * t) *
                    math.min(
                      44.0,
                      (target.rect.center - start.rect.center).distance * .11,
                    );
                flight.pose = (
                  rect: line.shift(Offset(-arc, -arc * .48)),
                  radius: lerpDouble(start.radius, target.radius, t)!,
                );
              }
              final radius = BorderRadius.circular(flight.pose.radius);
              return Positioned.fromRect(
                rect: flight.pose.rect,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: target == null ? 1 - t : 1,
                      child: DecoratedBox(
                        key: const ValueKey('playlist-flight'),
                        decoration: _shadow(radius, flight.pose.rect.width),
                        child: ClipRRect(
                          borderRadius: radius,
                          child: FittedBox(fit: BoxFit.cover, child: child),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}

class _FlightScope extends InheritedWidget {
  const _FlightScope({
    required this.owner,
    required this.active,
    required super.child,
  });
  final _PlaylistWorkspaceState owner;
  final _Transfer? active;
  @override
  bool updateShouldNotify(_FlightScope oldWidget) =>
      oldWidget.active != active || oldWidget.owner != owner;
}

class PlaylistAnchor extends StatefulWidget {
  const PlaylistAnchor({
    super.key,
    required this.id,
    required this.child,
    this.header = false,
    this.radius = 9,
  });
  final String id;
  final bool header;
  final Widget child;
  final double radius;
  @override
  State<PlaylistAnchor> createState() => _AnchorState();
}

class _AnchorState extends State<PlaylistAnchor> {
  _FlightScope? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope?.owner._anchors.remove(this);
    _scope = context.dependOnInheritedWidgetOfExactType<_FlightScope>();
    _scope?.owner._anchors.add(this);
  }

  @override
  void dispose() {
    _scope?.owner._anchors.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _scope?.active;
    final moving = active != null && active.playlist.id == widget.id;
    // Keep the actual art mounted while decoding its larger rendition.
    return FadeTransition(
      opacity: !moving
          ? kAlwaysCompleteAnimation
          : widget.header || !active.opening
          ? kAlwaysDismissedAnimation
          : _scope!.owner._motion.drive(
              CurveTween(
                curve: const Interval(.17, .56, curve: Curves.easeOut),
              ),
            ),
      child: widget.child,
    );
  }
}

BoxDecoration _shadow(BorderRadius radius, double width) => BoxDecoration(
  borderRadius: radius,
  boxShadow: [
    BoxShadow(
      color: const Color(0x250d1729),
      blurRadius: width * .16,
      spreadRadius: -width * .044,
      offset: Offset(0, width * .078),
    ),
  ],
);

class PlaylistHeaderArt extends StatelessWidget {
  const PlaylistHeaderArt({
    super.key,
    required this.list,
    required this.edge,
    this.fallback,
    this.heroTag,
    this.preview,
  });
  final SocialPlaylist list;
  final double edge;
  final String? fallback;
  final Object? heroTag;
  final ui.Image? preview;

  @override
  Widget build(BuildContext context) {
    final radius = edge >= 132 ? 26.0 : 18.0;
    final corners = BorderRadius.circular(radius);
    final art = DecoratedBox(
      key: const ValueKey('playlist-header-art'),
      decoration: _shadow(corners, edge),
      child: ClipRRect(
        borderRadius: corners,
        child: _PlaylistPixels(
          image: list.cover ?? fallback,
          local: list.isLocal,
          edge: edge,
          preview: preview,
        ),
      ),
    );
    if (heroTag != null) {
      return PlaylistRouteArt(tag: heroTag!, header: true, child: art);
    }
    return PlaylistAnchor(
      id: list.id,
      radius: radius,
      header: true,
      child: art,
    );
  }
}

/// For recommendation tiles the destination uses a separate page route.
class PlaylistRouteArt extends StatefulWidget {
  const PlaylistRouteArt({
    super.key,
    required this.tag,
    required this.child,
    this.header = false,
  });
  final Object tag;
  final Widget child;
  final bool header;

  // Resolve at tap time. The visible rendition may have come from the second
  // or third CDN, and often has a different cache width than the header.
  static ui.Image? capture(BuildContext tile) {
    ui.Image? pixels;
    void visit(Element node) {
      if (pixels != null) return;
      final child = node.widget;
      if (child is RawImage) {
        pixels = child.image?.clone();
      } else {
        node.visitChildElements(visit);
      }
    }

    tile.visitChildElements(visit);
    return pixels;
  }

  @override
  State<PlaylistRouteArt> createState() => _PlaylistRouteArtState();
}

class _PlaylistRouteArtState extends State<PlaylistRouteArt> {
  // Move each endpoint into its own hidden placeholder while the overlay
  // flies. This preserves resolved CDN fallbacks, including on a pop.
  final _endpoint = GlobalKey();

  @override
  Widget build(BuildContext context) => quiet(context)
      ? widget.child
      : Hero(
          tag: widget.tag,
          transitionOnUserGestures: true,
          placeholderBuilder: (_, size, child) => SizedBox.fromSize(
            size: size,
            child: Offstage(child: child),
          ),
          flightShuttleBuilder: widget.header
              ? (_, animation, direction, from, to) => FittedBox(
                  key: const ValueKey('playlist-route-flight'),
                  fit: BoxFit.cover,
                  child: widget.child,
                )
              : null,
          child: KeyedSubtree(key: _endpoint, child: widget.child),
        );
}

class _PlaylistPixels extends StatelessWidget {
  const _PlaylistPixels({
    required this.image,
    required this.local,
    required this.edge,
    this.preview,
  });
  final String? image;
  final bool local;
  final double edge;
  final ui.Image? preview;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final pixels = (168 * MediaQuery.devicePixelRatioOf(context)).ceil();
    final thumb = (32 * MediaQuery.devicePixelRatioOf(context)).ceil();
    final fallback = ColoredBox(
      color: local ? colors.accent.withValues(alpha: .14) : colors.fill,
      child: Center(
        child: Icon(
          local ? CupertinoIcons.music_note_list : CupertinoIcons.music_albums,
          color: colors.accent,
          size: edge * .48,
        ),
      ),
    );
    if (preview != null) {
      return SizedBox.square(
        dimension: edge,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RawImage(image: preview, fit: BoxFit.cover),
            if (image != null)
              CloudArt(
                cloudThumbnail(image, pixels),
                pixels: pixels,
                placeholder: const SizedBox.expand(),
              ),
          ],
        ),
      );
    }
    return SizedBox.square(
      dimension: edge,
      child: image == null
          ? fallback
          : CloudArt(
              cloudThumbnail(image, pixels),
              pixels: pixels,
              placeholder: CloudArt(
                cloudThumbnail(image, thumb),
                pixels: thumb,
                placeholder: fallback,
              ),
            ),
    );
  }
}
