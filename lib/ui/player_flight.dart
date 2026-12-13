part of 'sheets.dart';

/// Resolve the painted dock at the moment of the tap, including responsive
/// sizing, the caption inset, the user's text scale and the pressed transform.
class PlayerSource {
  PlayerSource._(
    this.bounds,
    this.trackId,
    this.angle,
    this.discScale,
    this.pixels,
  );

  final Map<String, Rect> bounds;
  final String? trackId;
  final double angle, discScale;
  final ui.Image? pixels;

  Widget? preview(String id) => pixels != null && id == trackId
      ? RawImage(
          image: pixels,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        )
      : null;

  factory PlayerSource.capture(BuildContext dock) {
    final host = dock.findRenderObject()! as RenderBox;
    final result = <String, Rect>{};
    double angle = 0, scale = 1;
    ui.Image? artwork;
    void readPixels(Element node) {
      final child = node.widget;
      if (child is Transform && child.key == const ValueKey('disc-angle')) {
        final matrix = child.transform;
        angle = math.atan2(matrix[1], matrix[0]);
        final box = node.findRenderObject();
        if (box is RenderBox && box.attached) {
          final pose = box.getTransformTo(host);
          final ratio = math.sqrt(pose[0] * pose[0] + pose[1] * pose[1]);
          final dockScale = result['cover']!.width / box.size.width;
          if (ratio.isFinite && dockScale > 0) {
            scale = (ratio / dockScale).clamp(.75, 1);
          }
        }
      }
      if (child is RawImage && child.image != null) {
        artwork?.dispose();
        artwork = child.image!.clone();
      } else {
        node.visitChildElements(readPixels);
      }
    }

    void collect(Element node) {
      final key = node.widget.key;
      if (key is ValueKey<String> && key.value.startsWith('mini-')) {
        final box = node.findRenderObject();
        if (box is RenderBox &&
            box.attached &&
            box.hasSize &&
            !box.size.isEmpty) {
          final name = key.value.substring(5);
          result[name] = MatrixUtils.transformRect(
            box.getTransformTo(host),
            Offset.zero & box.size,
          );
          if (name == 'cover' && box is RenderRepaintBoundary) {
            node.visitChildElements(readPixels);
          }
        }
      }
      node.visitChildElements(collect);
    }

    dock.visitChildElements(collect);
    // Use the painted rail, excluding the flexible gesture target on both sides.
    final rail = result.remove('rail');
    if (rail != null) result['progress'] = rail;
    return PlayerSource._(
      result,
      dock.findAncestorWidgetOfExactType<MiniPlayer>()?.studio.current?.id,
      angle,
      scale,
      artwork,
    );
  }

  void dispose() {
    pixels?.dispose();
  }
}

class _PlayerTargets {
  final plane = GlobalKey();
  final nodes = <_PartState>{};
  _PartState? _part(String name) => nodes
      .where((slot) => slot.mounted && slot.widget.name == name)
      .lastOrNull;

  GlassTrackPaint? get track {
    final widget = _part('progress')?.widget.child;
    final paint = widget is CustomPaint ? widget.painter : null;
    return paint is GlassTrackPaint ? paint : null;
  }

  Rect? measure(String name) {
    final host = plane.currentContext?.findRenderObject();
    if (host is! RenderBox || !host.hasSize) return null;
    final box = _part(name)?.context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(host),
      Offset.zero & box.size,
    );
    if (!rect.isFinite ||
        rect.isEmpty ||
        !rect.overlaps(Offset.zero & host.size)) {
      return null;
    }
    return rect;
  }
}

class _TransferScope extends InheritedWidget {
  const _TransferScope({
    required this.targets,
    required this.flight,
    required this.parts,
    required super.child,
  });
  final _PlayerTargets targets;
  final Animation<double> flight;
  final PlayerSource parts;

  @override
  bool updateShouldNotify(_TransferScope oldWidget) =>
      oldWidget.targets != targets ||
      oldWidget.flight != flight ||
      oldWidget.parts != parts;
}

Widget _slot(BuildContext context, String name, Widget child) =>
    _Part(name: name, child: child);

class _Part extends StatefulWidget {
  const _Part({required this.name, required this.child});
  final String name;
  final Widget child;
  @override
  State<_Part> createState() => _PartState();
}

class _PartState extends State<_Part> {
  _TransferScope? scope;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    scope?.targets.nodes.remove(this);
    scope = context.dependOnInheritedWidgetOfExactType<_TransferScope>();
    scope?.targets.nodes.add(this);
  }

  @override
  void dispose() {
    scope?.targets.nodes.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layer = scope;
    if (layer == null || !layer.parts.bounds.containsKey(widget.name)) {
      return widget.child;
    }
    return FadeTransition(
      key: ValueKey('arrival-${widget.name}'),
      opacity: layer.flight.drive(CurveTween(curve: _handoff)),
      child: widget.child,
    );
  }
}

// Finish every moving layer before transferring paint ownership. Crossfading
// two copies of the same translucent rail or glyph would dim it in the middle.
const _handoff = Threshold(.98);

double _settled(double t) {
  final tail = const Interval(.76, .97).transform(t);
  return t + (1 - t) * tail * tail * (3 - 2 * tail);
}

class _PlayerTransfer extends StatelessWidget {
  const _PlayerTransfer({
    required this.animation,
    required this.target,
    required this.source,
    required this.parts,
    required this.destinations,
    required this.studio,
    required this.desktop,
    required this.child,
  });

  final Animation<double> animation;
  final Rect target;
  final Rect? source;
  final PlayerSource? parts;
  final _PlayerTargets destinations;
  final StudioController studio;
  final bool desktop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final origin =
        source ??
        Rect.fromCenter(
          center: target.center + const Offset(0, 38),
          width: target.width * .97,
          height: target.height * .90,
        );
    final shot = quiet(context) ? null : parts;
    final canvas = RepaintBoundary(key: destinations.plane, child: child);
    final sheet = shot == null
        ? canvas
        : _TransferScope(
            targets: destinations,
            flight: animation,
            parts: shot,
            child: canvas,
          );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: target,
          child: AnimatedBuilder(
            animation: animation,
            child: sheet,
            builder: (context, sheet) {
              final t = quiet(context) ? 1.0 : _settled(animation.value);
              final rect = Rect.lerp(origin, target, t)!;
              final offset = rect.center - target.center;
              final local = rect.shift(-target.topLeft - offset);
              final radius = ui.lerpDouble(
                source == null ? 32 : origin.shortestSide / 2,
                40,
                t,
              )!;
              return Transform.translate(
                key: const ValueKey('player-arrival'),
                offset: offset,
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    // The shell paints outside the aperture so that the
                    // dock shadow keeps moving, even for a very wide dock.
                    if (t < 1)
                      Positioned.fromRect(
                        rect: local,
                        child: LiquidSurface.player(
                          key: const ValueKey('flight-surface'),
                          radius: radius,
                          expansion: t,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ClipPath(
                      key: const ValueKey('player-reveal'),
                      clipBehavior: t == 1 ? Clip.none : Clip.antiAlias,
                      clipper: _PlayerAperture(local, radius),
                      child: IgnorePointer(
                        ignoring: shot == null
                            ? t < .94
                            : _handoff.transform(animation.value) == 0,
                        child: Opacity(
                          opacity: const Interval(
                            .38,
                            1,
                            curve: Curves.easeInOut,
                          ).transform(t),
                          child: sheet,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (shot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: Listenable.merge([animation, studio]),
                  builder: (context, _) {
                    final time = animation.value;
                    final t = _settled(time);
                    final song = studio.current;
                    if (song == null || time >= 1) {
                      return const SizedBox.shrink();
                    }
                    final colors = palette(context);
                    final frames = <Widget>[];
                    Rect? progress;
                    for (final name in const [
                      'progress',
                      'volume',
                      'artist',
                      'title',
                      'previous',
                      'next',
                      'play',
                      'cover',
                      'queue',
                      'fullscreen',
                      'more',
                      'elapsed',
                      'duration',
                      'mv',
                    ]) {
                      final start = shot.bounds[name]?.shift(origin.topLeft);
                      if (start == null) continue;
                      final dest = destinations
                          .measure(name)
                          ?.shift(target.topLeft);
                      final p = switch (name) {
                        'cover' ||
                        'title' ||
                        'artist' ||
                        'queue' ||
                        'fullscreen' => t,
                        'volume' => const Cubic(.36, .26, .41, 1).transform(t),
                        _ => const Interval(
                          0,
                          .985,
                          curve: Cubic(.32, .16, .42, 1),
                        ).transform(t),
                      };
                      // Non-shared labels travel with the bottom edge as
                      // they fade, never floating below the moving shell.
                      final end =
                          dest ??
                          start.shift(
                            Offset(
                              (start.center.dx - origin.center.dx) *
                                  (target.width / origin.width - 1),
                              target.bottom - origin.bottom,
                            ),
                          );
                      final opacity = dest == null
                          ? 1 -
                                const Interval(
                                  .02,
                                  .30,
                                  curve: stateEase,
                                ).transform(t)
                          : 1 - _handoff.transform(time);
                      if (dest == null && opacity == 0) continue;
                      final arc =
                          math.sin(p * math.pi) *
                          math.min(
                            1.0,
                            (end.center - start.center).distance / 240,
                          );
                      final offset = switch (name) {
                        'cover' => Offset(-8 * arc, -31 * arc),
                        'artist' || 'title' => Offset(
                          desktop ? 122 * arc * (1 - p) * (1 - p) : 0,
                          (desktop ? 15 : 7) * arc,
                        ),
                        'play' ||
                        'next' ||
                        'previous' => Offset(16 * arc, 6 * arc),
                        'volume' => Offset(0, -44 * arc),
                        'queue' => Offset(desktop ? 0 : 32 * arc, -6 * arc),
                        'fullscreen' => Offset(0, 52 * arc),
                        'progress' => Offset.zero,
                        _ => Offset(0, -9 * arc),
                      };
                      var rect = Rect.lerp(start, end, p)!.shift(offset);
                      if (name == 'progress') {
                        // The rail starts below the transport and ends above
                        // it. Fold it into a short line, guide it around the
                        // outermost button, then unfurl above the controls.
                        // On desktop pass on the right to clear the byline.
                        final playStart = shot.bounds['play']?.shift(
                          origin.topLeft,
                        );
                        final playEnd = destinations
                            .measure('play')
                            ?.shift(target.topLeft);
                        final pinch = p < .5
                            ? const Interval(
                                0,
                                .38,
                                curve: Curves.easeOutSine,
                              ).transform(p)
                            : 1 -
                                  const Interval(
                                    .80,
                                    .99,
                                    curve: stateEase,
                                  ).transform(p);
                        var center = rect.center;
                        if (playStart != null &&
                            playEnd != null &&
                            dest != null) {
                          final playArc =
                              math.sin(p * math.pi) *
                              math.min(
                                1.0,
                                (playEnd.center - playStart.center).distance /
                                    240,
                              );
                          final play =
                              Offset.lerp(
                                playStart.center,
                                playEnd.center,
                                p,
                              )! +
                              Offset(16, 6) * playArc;
                          final bypass = shot.bounds.containsKey('previous')
                              ? 121.0
                              : 75.0;
                          final left =
                              ui.lerpDouble(origin.left, target.left, p)! + 24;
                          center = Offset(
                            ui.lerpDouble(
                              center.dx,
                              desktop
                                  ? math.min(
                                      ui.lerpDouble(
                                            origin.right,
                                            target.right,
                                            p,
                                          )! -
                                          24,
                                      play.dx + bypass,
                                    )
                                  : math.max(left, play.dx - bypass),
                              pinch,
                            )!,
                            play.dy +
                                ui.lerpDouble(
                                  start.center.dy - playStart.center.dy,
                                  end.center.dy - playEnd.center.dy,
                                  const Interval(
                                    .26,
                                    .70,
                                    curve: stateEase,
                                  ).transform(p),
                                )!,
                          );
                        }
                        rect = Rect.fromCenter(
                          center: center,
                          height: 2.6,
                          width: ui.lerpDouble(rect.width, 32, pinch)!,
                        );
                      }
                      Widget content;
                      if (name == 'progress') progress = rect;
                      if (name == 'elapsed' || name == 'duration') {
                        final elapsed = name == 'elapsed';
                        if (progress != null) {
                          rect = Rect.fromCenter(
                            center: Offset(
                              elapsed
                                  ? progress.left - 12 - rect.width / 2
                                  : progress.right + 12 + rect.width / 2,
                              progress.center.dy,
                            ),
                            width: rect.width,
                            height: rect.height,
                          );
                        }
                        final time = studio.timeline.value;
                        content = FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: elapsed
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Text(
                            clockText(elapsed ? time.position : time.total),
                            style: mono(11, color: colors.muted),
                          ),
                        );
                      } else if (name == 'mv') {
                        content = MvBadge(
                          track: song,
                          compact: true,
                          onTap: () {},
                        );
                      } else if (name == 'cover') {
                        final radius = desktop
                            ? (rect.width * .12).clamp(11.0, 30.0)
                            : 26.0;
                        final r = ui.lerpDouble(rect.width * .5, radius, p)!;
                        final same = song.id == shot.trackId;
                        // atan2 captures the visible signed angle, even after
                        // many turns. Reorient the real image beneath the mask.
                        final angle = same
                            ? shot.angle * (1 - Curves.easeInOut.transform(p))
                            : 0.0;
                        final inset = (1 - 2 * r / rect.width).clamp(0.0, 1.0);
                        final bleed =
                            1 +
                            inset *
                                (math.sin(angle).abs() +
                                    math.cos(angle).abs() -
                                    1);
                        final disc =
                            same && animation.status != AnimationStatus.reverse
                            ? shot.discScale
                            : (studio.playing ? 1.0 : .86);
                        final scale = ui.lerpDouble(
                          disc,
                          studio.playing ? 1.0 : .93,
                          p,
                        )!;
                        final art = RecordArt(
                          song,
                          backend: studio.backend,
                          placeholder: shot.preview(song.id),
                          online: true,
                          size: 420,
                          radius: 0,
                        );
                        content = Transform.scale(
                          scale: scale,
                          child: Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              if (desktop && p > .25)
                                Opacity(
                                  opacity: const Interval(
                                    .25,
                                    .92,
                                  ).transform(p),
                                  child: Transform.translate(
                                    offset: Offset(
                                      rect.width *
                                          (studio.playing ? .29 : .205) *
                                          p,
                                      0,
                                    ),
                                    child: Transform.scale(
                                      scale: .92,
                                      child: const CustomPaint(
                                        painter: VinylPainter(),
                                      ),
                                    ),
                                  ),
                                ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(r),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xff12151c).withValues(
                                        alpha: desktop ? 73 / 255 * p : 0,
                                      ),
                                      blurRadius: (rect.width * .095).clamp(
                                        5.0,
                                        27.0,
                                      ),
                                      offset: Offset(0, rect.width * .036),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(r),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Transform.rotate(
                                        key: const ValueKey(
                                          'flight-disc-angle',
                                        ),
                                        angle: angle,
                                        child: Transform.scale(
                                          scale: bleed,
                                          child: art,
                                        ),
                                      ),
                                      if (p < .34)
                                        Center(
                                          child: Opacity(
                                            opacity:
                                                1 -
                                                const Interval(
                                                  0,
                                                  .34,
                                                ).transform(p),
                                            child: Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: colors.paper,
                                                border: Border.all(
                                                  width: 1.2,
                                                  color: const Color(
                                                    0xaaffffff,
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
                            ],
                          ),
                        );
                      } else if (name == 'title' || name == 'artist') {
                        final title = name == 'title';
                        // Shape once at the destination font size. Scaling the
                        // text layer avoids per-frame glyph rounding and reflow.
                        final fullSize = title ? 22.0 : 13.0;
                        final startSize = title
                            ? (shot.bounds.containsKey('volume') ? 15.0 : 14.5)
                            : 12.0;
                        final scale = ui.lerpDouble(
                          startSize / fullSize,
                          1,
                          p,
                        )!;
                        final pad =
                            !title &&
                                !desktop &&
                                song.credits.any((artist) => artist.linked)
                            ? 7 * p
                            : 0.0;
                        final width = math.max(
                          1.0,
                          (rect.width - 2 * pad) / scale + 1.5 * (1 - p),
                        );
                        content = Padding(
                          padding: EdgeInsets.only(left: pad),
                          child: OverflowBox(
                            alignment: Alignment.centerLeft,
                            minWidth: width,
                            maxWidth: width,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: Transform.scale(
                              scale: scale,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title
                                    ? (studio.trial
                                          ? '试听 · ${song.title}'
                                          : song.title)
                                    : song.credit,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: type(
                                  fullSize,
                                  weight: title
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: title ? colors.ink : colors.muted,
                                ),
                              ),
                            ),
                          ),
                        );
                      } else if (name == 'progress') {
                        final time = studio.timeline.value;
                        final fraction =
                            time.position.inMilliseconds /
                            math.max(1, time.total.inMilliseconds);
                        content = Center(
                          child: SizedBox(
                            height: 2.6,
                            child: CustomPaint(
                              size: Size(rect.width, 2.6),
                              painter:
                                  destinations.track ??
                                  GlassTrackPaint(
                                    fraction.clamp(0, 1),
                                    colors,
                                    0,
                                    0,
                                    false,
                                  ),
                            ),
                          ),
                        );
                      } else {
                        final play = name == 'play';
                        final transport = name == 'previous' || name == 'next';
                        final disabled =
                            transport &&
                            !studio.canSkip(name == 'next' ? 1 : -1);
                        final icon = switch (name) {
                          'play' =>
                            studio.playing
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_fill,
                          'previous' => CupertinoIcons.backward_end_fill,
                          'next' => CupertinoIcons.forward_end_fill,
                          'queue' => CupertinoIcons.music_note_list,
                          'more' => CupertinoIcons.ellipsis,
                          'volume' =>
                            studio.volume.value == 0
                                ? CupertinoIcons.speaker_slash_fill
                                : studio.volume.value < .5
                                ? CupertinoIcons.speaker_1_fill
                                : CupertinoIcons.speaker_2_fill,
                          _ => CupertinoIcons.fullscreen,
                        };
                        content = DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: play ? colors.ink : null,
                          ),
                          child: Center(
                            child: Icon(
                              icon,
                              size: play
                                  ? 19 + 13 * p
                                  : transport
                                  ? 16 + 12 * p
                                  : name == 'volume'
                                  ? 18
                                  : 18 + 3 * p,
                              color: play
                                  ? Color.lerp(colors.paper, colors.surface, p)
                                  : disabled
                                  ? colors.muted.withValues(alpha: .56)
                                  : colors.ink,
                            ),
                          ),
                        );
                      }
                      frames.add(
                        Positioned.fromRect(
                          key: ValueKey('flight-$name'),
                          rect: rect,
                          child: Opacity(opacity: opacity, child: content),
                        ),
                      );
                    }
                    return Stack(clipBehavior: Clip.none, children: frames);
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}
