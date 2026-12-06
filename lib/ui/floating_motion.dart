import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/physics.dart';

import 'design.dart';
import 'player_presence.dart';

class FloatSpring extends StatefulWidget {
  const FloatSpring({
    super.key,
    required this.target,
    required this.builder,
    this.child,
  });
  final double target;
  final Widget? child;
  final ValueWidgetBuilder<double> builder;
  @override
  State<FloatSpring> createState() => _FloatSpringState();
}

class _FloatSpringState extends State<FloatSpring>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController.unbounded(
    vsync: this,
    value: widget.target,
  );
  bool reduced = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = quiet(context);
    if (reduced) motion.value = widget.target;
  }

  @override
  void didUpdateWidget(FloatSpring oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == widget.target) return;
    if (reduced) {
      motion.value = widget.target;
    } else {
      motion.animateWith(
        SpringSimulation(
          SpringDescription.withDurationAndBounce(
            duration: const Duration(milliseconds: 370),
            bounce: .18,
          ),
          motion.value,
          widget.target,
          motion.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: motion,
    child: widget.child,
    builder: (context, child) => widget.builder(context, motion.value, child),
  );
}

class FloatingChrome extends StatelessWidget {
  const FloatingChrome({
    super.key,
    required this.idle,
    required this.playing,
    required this.previous,
    required this.toggle,
    required this.next,
    required this.dock,
    required this.close,
    required this.drag,
    required this.resize,
    required this.transport,
  });
  final bool idle, playing;
  final VoidCallback? previous, toggle, next;
  final VoidCallback dock, close, drag, resize;
  final Rect transport;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: idle,
    child: ExcludeSemantics(
      excluding: idle,
      child: ExcludeFocus(
        excluding: idle,
        child: FloatSpring(
          target: idle ? 0 : 1,
          builder: (context, amount, _) {
            final visible = amount.clamp(0.0, 1.0);
            final colors = palette(context);
            Widget movement(Widget child, Offset start, {double scale = 1}) =>
                Transform.translate(
                  offset: start * (1 - amount),
                  child: Transform.scale(
                    scale: scale + (1 - scale) * amount,
                    child: child,
                  ),
                );
            Widget skip(bool forward, {bool micro = false}) => movement(
              _HoverKey(
                label: forward ? '下一首' : '上一首',
                icon: forward
                    ? CupertinoIcons.forward_end_fill
                    : CupertinoIcons.backward_end_fill,
                onTap: forward ? next : previous,
                size: micro ? 34 : 38,
                iconSize: micro ? 15 : 17,
              ),
              Offset(forward ? -29 : 29, 0),
              scale: .80,
            );
            return Opacity(
              opacity: visible,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final micro = bounds.maxHeight < 140;
                  final actionSize = micro ? 28.0 : 32.0;
                  final pillSpan = micro ? 96.0 : 110.0;
                  final pillBaseHeight = micro ? 22.0 : 25.0;
                  final pillDeltaHeight = micro ? 16.0 : 19.0;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Align(
                        alignment: Alignment.topCenter,
                        child: movement(
                          PlayerGrip(resize: false, onStart: (_) => drag()),
                          const Offset(0, -8),
                          scale: .78,
                        ),
                      ),
                      Positioned(
                        right: micro ? 18 : 22,
                        top: micro ? 7 : 10,
                        child: movement(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: micro ? 4 : 6,
                            children: [
                              _HoverKey(
                                label: '返回主窗口',
                                icon: CupertinoIcons.rectangle_on_rectangle,
                                onTap: dock,
                                size: actionSize,
                                iconSize: micro ? 14 : 16,
                              ),
                              _HoverKey(
                                label: '关闭悬浮窗',
                                icon: CupertinoIcons.xmark,
                                onTap: close,
                                size: actionSize,
                                iconSize: micro ? 13 : 14,
                              ),
                            ],
                          ),
                          const Offset(12, -4),
                        ),
                      ),
                      Positioned(
                        left: micro ? 14 : 16,
                        bottom: micro ? 6 : 10,
                        child: movement(
                          PlayerGrip(resize: true, onStart: (_) => resize()),
                          const Offset(-6, 7),
                        ),
                      ),
                      Positioned.fromRect(
                        rect: transport,
                        child: Transform.translate(
                          key: const ValueKey('float-transport-lift'),
                          offset: Offset(0, 14 * (1 - amount)),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(25),
                                child: BackdropFilter(
                                  filter: colors.high
                                      ? ui.ImageFilter.blur()
                                      : ui.ImageFilter.blur(
                                          sigmaX: 18,
                                          sigmaY: 18,
                                        ),
                                  child: Container(
                                    key: const ValueKey('float-transport-glass'),
                                    width:
                                        40 +
                                        pillSpan * amount.clamp(-.08, 1.08),
                                    height:
                                        pillBaseHeight +
                                        pillDeltaHeight * visible,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(25),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          colors.surface.withValues(
                                            alpha: colors.high
                                                ? 1
                                                : colors.dark
                                                ? .58
                                                : .66,
                                          ),
                                          colors.surface.withValues(
                                            alpha: colors.high
                                                ? 1
                                                : colors.dark
                                                ? .44
                                                : .48,
                                          ),
                                        ],
                                      ),
                                      border: Border.all(
                                        color: white.withValues(
                                          alpha: colors.dark ? .28 : .78,
                                        ),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xff161a21)
                                              .withValues(
                                                alpha: .16 * visible,
                                              ),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  skip(false, micro: micro),
                                  SizedBox(width: micro ? 4 : 6),
                                  movement(
                                    _HoverKey(
                                      label: playing ? '暂停' : '继续播放',
                                      icon: playing
                                          ? CupertinoIcons.pause_fill
                                          : CupertinoIcons.play_fill,
                                      size: micro ? 32 : 36,
                                      iconSize: micro ? 15 : 16,
                                      primary: true,
                                      onTap: toggle,
                                    ),
                                    const Offset(0, 4),
                                    scale: .85,
                                  ),
                                  SizedBox(width: micro ? 4 : 6),
                                  skip(true, micro: micro),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _HoverKey extends StatefulWidget {
  const _HoverKey({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.size,
    required this.iconSize,
    this.primary = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final double size, iconSize;
  final bool primary;
  @override
  State<_HoverKey> createState() => _HoverKeyState();
}

class _HoverKeyState extends State<_HoverKey> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: FloatSpring(
        target: hover && widget.onTap != null && !quiet(context) ? 1 : 0,
        builder: (_, amount, child) => Transform.translate(
          transformHitTests: false,
          offset: Offset(0, -2.4 * amount),
          child: Transform.scale(
            scale: 1 + .095 * amount,
            transformHitTests: false,
            child: child,
          ),
        ),
        child: RoundTool(
          label: widget.label,
          icon: widget.icon,
          onTap: widget.onTap,
          size: widget.size,
          iconSize: widget.iconSize,
          hint: widget.size == 32,
          fill: widget.primary ? colors.ink : null,
          color: widget.primary ? colors.paper : null,
        ),
      ),
    );
  }
}
