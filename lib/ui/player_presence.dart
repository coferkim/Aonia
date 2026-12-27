import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'design.dart';

class PlayerPresence extends StatefulWidget {
  const PlayerPresence({
    super.key,
    required this.enabled,
    required this.builder,
    this.initiallyIdle = false,
    this.hideDelay = const Duration(seconds: 2),
    this.holdVisible = false,
  });
  final bool enabled;
  final bool initiallyIdle;
  final Duration hideDelay;
  final bool holdVisible;
  final Widget Function(BuildContext, bool) builder;
  @override
  State<PlayerPresence> createState() => _PlayerPresenceState();
}

class _PlayerPresenceState extends State<PlayerPresence> {
  Timer? timer;
  late bool idle = widget.initiallyIdle;
  bool inside = false, keyboard = false, currentRoute = true, assistive = false;
  final pointers = <int>{};
  void arm() {
    timer?.cancel();
    if (!widget.enabled ||
        widget.holdVisible ||
        assistive ||
        inside ||
        keyboard ||
        pointers.isNotEmpty ||
        !currentRoute) {
      return;
    }
    timer = Timer(widget.hideDelay, () {
      if (mounted && !idle) setState(() => idle = true);
    });
  }

  void wake() {
    timer?.cancel();
    if (idle) setState(() => idle = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.isCurrentOf(context) ?? true;
    assistive = MediaQuery.accessibleNavigationOf(context);
    if (!next || assistive) wake();
    currentRoute = next;
    arm();
  }

  @override
  void didUpdateWidget(PlayerPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      wake();
      arm();
    }
    if (widget.holdVisible != oldWidget.holdVisible) {
      if (widget.holdVisible) {
        wake();
        pointers
            .clear(); // The native move loop owns pointer-up during the drag.
      } else {
        arm();
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(context, idle && widget.enabled);
    if (!widget.enabled) return child;
    void pointerIn(PointerEvent event) {
      if (event.kind != PointerDeviceKind.mouse) return;
      keyboard = false;
      inside = true;
      wake();
    }

    void release(PointerEvent event) {
      pointers.remove(event.pointer);
      arm();
    }

    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (focused &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional) {
          keyboard = true;
          wake();
        } else {
          keyboard = false;
          arm();
        }
      },
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) {
          keyboard = true;
          wake();
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        onEnter: pointerIn,
        onHover: pointerIn,
        onExit: (event) {
          if (event.kind == PointerDeviceKind.mouse) {
            inside = false;
            arm();
          }
        },
        child: Listener(
          onPointerDown: (event) {
            pointers.add(event.pointer);
            keyboard = false;
            wake();
          },
          onPointerUp: release,
          onPointerCancel: release,
          child: child,
        ),
      ),
    );
  }
}

class PlayerGrip extends StatelessWidget {
  const PlayerGrip({
    super.key,
    required this.resize,
    this.onStart,
    this.onUpdate,
    this.onEnd,
  });
  final bool resize;
  final GestureDragStartCallback? onStart;
  final GestureDragUpdateCallback? onUpdate;
  final VoidCallback? onEnd;
  @override
  Widget build(BuildContext context) => Semantics(
    label: resize ? '调整播放器大小' : '移动播放器',
    child: MouseRegion(
      cursor: resize
          ? SystemMouseCursors.resizeDownLeft
          : SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: onStart,
        onPanUpdate: onUpdate,
        onPanEnd: (_) => onEnd?.call(),
        onPanCancel: onEnd,
        child: SizedBox(
          width: resize ? 44 : 136,
          height: resize ? 44 : 24,
          child: Center(
            child: resize
                ? CustomPaint(
                    size: const Size(22, 22),
                    painter: _Corner(
                      palette(context).ink.withValues(alpha: .66),
                    ),
                  )
                : Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: palette(context).muted.withValues(alpha: .58),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
          ),
        ),
      ),
    ),
  );
}

class _Corner extends CustomPainter {
  const _Corner(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(3, 5)
      ..quadraticBezierTo(4, 17.5, 17, 19),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.1
      ..strokeCap = StrokeCap.round,
  );
  @override
  bool shouldRepaint(_Corner old) => old.color != color;
}
