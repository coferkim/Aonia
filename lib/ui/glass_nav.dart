import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'glass_optics.dart';
import 'nav_follower.dart';
import 'nav_geometry.dart';
import 'nav_lens.dart';
import 'nav_tab_face.dart';
import 'room_destination.dart';
import 'sidebar_chrome.dart';
import 'water_scene.dart';
import 'workspace_geometry.dart';

class GlassNav extends StatefulWidget {
  const GlassNav({
    super.key,
    required this.index,
    required this.onSelect,
    required this.scene,
    this.side = 0,
    this.onReselect,
    this.desktopItems = false,
    this.showSelection = true,
  }) : assert(
         index >= 0 &&
             index <
                 (desktopItems
                     ? RoomDestination.desktop.length
                     : RoomDestination.mobile.length),
       );
  final int index;
  final ValueChanged<int> onSelect;
  final WaterSceneLink scene;
  final double side;
  final bool desktopItems, showSelection;
  final VoidCallback? onReselect;
  @override
  State<GlassNav> createState() => _GlassNavState();
}

class _GlassNavState extends State<GlassNav> with TickerProviderStateMixin {
  List<RoomDestination> get items =>
      widget.desktopItems ? RoomDestination.desktop : RoomDestination.mobile;
  final _target = GlobalKey(), _image = ValueNotifier<ui.Image?>(null);
  late final _position = NavFollower(this, widget.index.toDouble());
  late final _contact = AnimationController.unbounded(vsync: this);
  late final _motion = Listenable.merge([_position, _contact]);
  final _nodes = List.generate(
    RoomDestination.desktop.length,
    (_) => FocusNode(),
  );
  ui.FragmentShader? _shader, _railShader;
  int? _finger, _pending, _focus, _hover;
  VelocityTracker? _tracker;
  bool _dragging = false;
  late int _destination = widget.index;
  double _width = 0, _ratio = 1, _start = 0, _dragTarget = 0;
  Offset _down = Offset.zero;
  late DockPath path;

  @override
  void initState() {
    super.initState();
    widget.scene.addListener(_captureSoon);
    _load();
  }

  Future<void> _load() async {
    try {
      final program = await glassProgram;
      if (!mounted) return;
      setState(() {
        _shader = program.fragmentShader();
        _railShader = program.fragmentShader();
      });
      _captureSoon();
    } on Exception {
      return;
    }
  }

  void _captureSoon() {
    if (!mounted || _shader == null || widget.side >= 1) return;
    final scene = widget.scene;
    scene.captureSoon(
      target: _target,
      padding: NavLens.capturePad,
      ratio: (_) => _ratio,
      isCurrent: () =>
          mounted &&
          widget.scene == scene &&
          widget.side < 1 &&
          !MediaQuery.highContrastOf(context),
      pixels: _image,
    );
  }

  void _inflate(double end, {bool pop = false}) {
    if (quiet(context)) {
      _contact.value = 0;
      return;
    }
    final velocity = pop
        ? math.max(_contact.velocity, 22 * (1 - _contact.value.clamp(0.0, 1.0)))
        : _contact.velocity;
    if (_contact.value == end && velocity == 0) {
      _contact.stop();
      return;
    }
    _contact.animateWith(
      SpringSimulation(
        SpringDescription.withDurationAndBounce(
          duration: Duration(milliseconds: end == 0 ? 320 : 220),
          bounce: end == 0 ? .32 : .18,
        ),
        _contact.value,
        end,
        velocity,
        snapToEnd: true,
      ),
    );
  }

  void _finish(int index, {bool commit = true, bool keyboard = false}) {
    _finger = null;
    _pending = null;
    _tracker = null;
    _dragging = false;
    _destination = index;
    if (quiet(context)) {
      _position.jumpTo(index.toDouble());
      _contact.value = 0;
    } else {
      _inflate(0, pop: !keyboard && commit && index != widget.index);
      _position.aim(index.toDouble(), tracking: false);
    }
    if (commit) {
      if (widget.index != index) {
        widget.onSelect(index);
      } else {
        widget.onReselect?.call();
      }
    }
  }

  void _onDown(PointerDownEvent event) {
    if (_finger != null || event.buttons != kPrimaryButton) return;
    _finger = event.pointer;
    if (_hover != null) setState(() => _hover = null);
    _down = event.localPosition;
    _dragging = false;
    final geometry = _frame(_width, quiet(context));
    final at = path.index(_down - path.unit * geometry.barShift);
    _pending = at.round().clamp(0, items.length - 1);
    _start =
        path
            .lens(geometry)
            .shift(path.unit * geometry.barShift)
            .inflate(2)
            .contains(_down)
        ? _position.value
        : at;
    _dragTarget = _start;
    _tracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    _position.aim(_position.value, tracking: true);
    _inflate(1);
  }

  void _onMove(PointerMoveEvent event) {
    if (_finger != event.pointer) return;
    _tracker?.addPosition(event.timeStamp, event.position);
    final distance = event.localPosition - _down;
    final travel = path.along(distance),
        across = (distance - path.unit * travel).distance;
    if (!_dragging) {
      if (across > 10 && across > travel.abs()) {
        _finish(widget.index, commit: false);
        return;
      }
      if (travel.abs() < 5) return;
      _dragging = true;
    }
    _dragTarget = _start + travel / NavGeometry.slot(_width, items.length);
    if (quiet(context)) {
      _position.jumpTo(_dragTarget.clamp(0.0, items.length - 1.0));
    } else {
      _position.aim(_dragTarget, tracking: true);
    }
  }

  void _onUp(PointerUpEvent event) {
    if (_finger != event.pointer) return;
    if (!_dragging) {
      _finish(_pending ?? widget.index);
      return;
    }
    _tracker?.addPosition(event.timeStamp, event.position);
    final velocity =
        (path.along(_tracker?.getVelocity().pixelsPerSecond ?? Offset.zero) /
                NavGeometry.slot(_width, items.length))
            .clamp(-9.0, 9.0);
    final released =
        _start +
        path.along(event.localPosition - _down) /
            NavGeometry.slot(_width, items.length);
    final projected =
        released + (quiet(context) ? 0.0 : (velocity * .035).clamp(-.30, .30));
    _finish(projected.round().clamp(0, items.length - 1));
  }

  void _updateHover(Offset? pointer) {
    int? next;
    if (pointer != null && _finger == null && _width > 0) {
      final shift = _frame(_width, quiet(context)).barShift;
      final local = pointer - path.unit * shift;
      if (path.rail.contains(local)) {
        next = path.index(local).round().clamp(0, items.length - 1);
      }
    }
    if (_hover != next) setState(() => _hover = next);
  }

  @override
  void didUpdateWidget(GlassNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scene != widget.scene) {
      oldWidget.scene.removeListener(_captureSoon);
      widget.scene.addListener(_captureSoon);
      _captureSoon();
    }
    if (oldWidget.desktopItems != widget.desktopItems) {
      _finger = _pending = _hover = null;
      _dragging = false;
      _tracker = null;
      _destination = widget.index;
      _position.jumpTo(widget.index.toDouble());
      _contact.value = 0;
    } else if (oldWidget.index != widget.index &&
        (_finger != null || _destination != widget.index)) {
      _finish(widget.index, commit: false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 4.0);
    if (quiet(context)) {
      _position.jumpTo(
        _dragging
            ? _dragTarget.clamp(0.0, items.length - 1.0)
            : widget.index.toDouble(),
      );
      _contact.value = 0;
    }
    _captureSoon();
  }

  @override
  void dispose() {
    widget.scene.removeListener(_captureSoon);
    for (final node in _nodes) {
      node.dispose();
    }
    _position.dispose();
    _contact.dispose();
    _image.value?.dispose();
    _image.dispose();
    _shader?.dispose();
    _railShader?.dispose();
    super.dispose();
  }

  void _keyboard(int index) {
    _nodes[index].requestFocus();
    _finish(index, keyboard: true);
  }

  NavGeometry _frame(double width, bool reduced) => NavGeometry.measure(
    width,
    _position.value,
    contact: _contact.value,
    speed: _position.velocity,
    reduced: reduced,
    slots: items.length,
  );

  Widget _tab(int index, NavGeometry frame, StudioPalette colors) {
    final item = items[index].item,
        active = widget.showSelection || _finger != null,
        signedDelta = active ? (frame.position - index).clamp(-1.0, 1.0) : 0.0,
        proximity = active
            ? (1.0 - (frame.position - index).abs()).clamp(0.0, 1.0)
            : 0.0;
    return Positioned.fromRect(
      rect: path.face(index),
      child: Semantics(
        key: ValueKey('nav-$index'),
        label: item.$3,
        button: true,
        selected: widget.showSelection && index == widget.index,
        inMutuallyExclusiveGroup: true,
        onTap: () => _finish(index),
        excludeSemantics: true,
        child: FocusableActionDetector(
          focusNode: _nodes[index],
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (show) => setState(() {
            if (show) {
              _focus = index;
            } else if (_focus == index) {
              _focus = null;
            }
          }),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.arrowRight): _Step(1),
            SingleActivator(LogicalKeyboardKey.arrowLeft): _Step(-1),
            SingleActivator(LogicalKeyboardKey.arrowDown): _Step(1),
            SingleActivator(LogicalKeyboardKey.arrowUp): _Step(-1),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _keyboard(index);
                return null;
              },
            ),
            _Step: CallbackAction<_Step>(
              onInvoke: (intent) {
                _keyboard((index + intent.delta).clamp(0, items.length - 1));
                return null;
              },
            ),
          },
          child: NavTabFace(
            index: index,
            item: item,
            proximity: proximity,
            lensOffset: signedDelta,
            hovered:
                _hover == index &&
                (!widget.showSelection || index != widget.index),
            focused: _focus == index,
            colors: colors,
            side: widget.side,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context), reduce = quiet(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final height = bounds.hasTightHeight
            ? bounds.maxHeight
            : NavGeometry.height;
        path = DockPath(
          Size(bounds.maxWidth, height),
          widget.side,
          verticalCount: RoomDestination.desktop.length,
          slots: items.length,
        );
        if (_width != path.length) {
          _width = path.length;
          _captureSoon();
        }
        return SizedBox(
          key: _target,
          height: height,
          child: ClipPath(
            clipper: _DockHitPath(_motion, path, () => _frame(_width, reduce)),
            clipBehavior: Clip.none,
            child: MouseRegion(
              onEnter: (event) => _updateHover(event.localPosition),
              onHover: (event) => _updateHover(event.localPosition),
              onExit: (_) => _updateHover(null),
              child: Listener(
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: (event) {
                  _onUp(event);
                  if (event.kind == PointerDeviceKind.mouse) {
                    _updateHover(event.localPosition);
                  }
                },
                onPointerCancel: (event) {
                  if (event.pointer == _finger) {
                    _finish(widget.index, commit: false);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, _) {
                    final frame = _frame(_width, reduce);
                    final shift = path.unit * frame.barShift,
                        rail = path.rail,
                        lens = path.lens(frame);
                    return Transform.translate(
                      key: const ValueKey('dock-offset'),
                      offset: shift,
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fromRect(
                            rect: rail,
                            child: Opacity(
                              opacity: 1 - widget.side,
                              child: CustomPaint(
                                key: const ValueKey('glass-rail'),
                                painter: NavLens(
                                  _railShader,
                                  _image,
                                  frame,
                                  _width,
                                  colors,
                                  0,
                                  rail: true,
                                  origin: rail.topLeft + shift,
                                  captureSize: path.size,
                                  corner: path.radius(rail),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fromRect(
                            rect: lens,
                            child: AnimatedOpacity(
                              opacity: widget.showSelection || _finger != null
                                  ? 1
                                  : 0,
                              duration: motionTime(context, 160),
                              child: Stack(
                                key: const ValueKey('glass-lens'),
                                fit: StackFit.expand,
                                clipBehavior: Clip.none,
                                children: [
                                  if (widget.side > 0)
                                    Opacity(
                                      opacity: widget.side,
                                      child: RailSelection(
                                        scene:
                                            widget.showSelection ||
                                                _finger != null
                                            ? widget.scene
                                            : null,
                                        movement: _motion,
                                      ),
                                    ),
                                  Opacity(
                                    opacity: 1 - widget.side,
                                    child: CustomPaint(
                                      painter: NavLens(
                                        _shader,
                                        _image,
                                        frame,
                                        _width,
                                        colors,
                                        _contact.value,
                                        origin: lens.topLeft + shift,
                                        captureSize: path.size,
                                        corner: path.radius(lens),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          for (var index = 0; index < items.length; index++)
                            _tab(index, frame, colors),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DockHitPath extends CustomClipper<Path> {
  _DockHitPath(Listenable motion, this.layout, this.frame)
    : super(reclip: motion);
  final DockPath layout;
  final NavGeometry Function() frame;

  @override
  Path getClip(Size size) {
    final current = frame();
    final offset = layout.unit * current.barShift;
    final path = Path();
    for (final bounds in [layout.rail, layout.lens(current)]) {
      path.addRRect(
        RRect.fromRectAndRadius(
          bounds.shift(offset),
          Radius.circular(layout.radius(bounds)),
        ),
      );
    }
    return path;
  }

  @override
  bool shouldReclip(_DockHitPath oldClipper) => oldClipper.frame != frame;
}

class _Step extends Intent {
  const _Step(this.delta);
  final int delta;
}
