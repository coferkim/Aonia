import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/physics.dart';

import 'design.dart';
import 'player_presence.dart';

// Finish making room for the controls before they become visible.
const floatingContentSwitch = .45;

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
            duration: const Duration(milliseconds: 280),
            bounce: .10,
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
    required this.coverRight,
    required this.compact,
    required this.amount,
    this.moving = false,
  });
  final bool idle, playing, compact, moving;
  final VoidCallback? previous, toggle, next;
  final VoidCallback dock, close, drag, resize;
  final Rect transport;
  final double coverRight, amount;

  @override
  Widget build(BuildContext context) {
    final progress = amount.clamp(0.0, 1.0);
    final visible = const Interval(
      floatingContentSwitch,
      1,
    ).transform(progress);
    final inactive = idle || visible == 0;
    final colors = palette(context);
    final actionSize = compact ? 28.0 : 32.0;
    final resizeGrip = PlayerGrip(
      key: const ValueKey('float-resize-grip'),
      resize: true,
      onStart: (_) => resize(),
    );
    Widget movement(Widget child, Offset start, {double scale = 1}) =>
        Transform.translate(
          offset: start * (1 - amount),
          child: Transform.scale(
            scale: scale + (1 - scale) * amount,
            child: child,
          ),
        );
    Widget skip(bool forward) => movement(
      _HoverKey(
        label: forward ? '下一首' : '上一首',
        icon: forward
            ? CupertinoIcons.forward_end_fill
            : CupertinoIcons.backward_end_fill,
        onTap: forward ? next : previous,
        size: compact ? 30 : 38,
        iconSize: compact ? 14 : 17,
      ),
      Offset((forward ? -1 : 1) * (compact ? 12 : 29), 0),
      scale: .80,
    );
    return IgnorePointer(
      ignoring: inactive,
      child: ExcludeSemantics(
        excluding: inactive,
        child: ExcludeFocus(
          excluding: inactive,
          child: Opacity(
            opacity: visible,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: compact ? 6 : 0,
                  left: compact ? transport.left - 4 : 90,
                  right: compact ? 84 : 90,
                  child: Center(
                    child: movement(
                      PlayerGrip(resize: false, onStart: (_) => drag()),
                      const Offset(0, -8),
                      scale: .78,
                    ),
                  ),
                ),
                Positioned(
                  right: 18,
                  top: compact ? 7 : 8,
                  child: movement(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: compact ? 4 : 6,
                      children: [
                        _HoverKey(
                          label: '返回主窗口',
                          icon: CupertinoIcons.rectangle_on_rectangle,
                          onTap: dock,
                          size: actionSize,
                          iconSize: compact ? 14 : 16,
                        ),
                        _HoverKey(
                          label: '关闭悬浮窗',
                          icon: CupertinoIcons.xmark,
                          onTap: close,
                          size: actionSize,
                          iconSize: compact ? 13 : 14,
                        ),
                      ],
                    ),
                    const Offset(12, -4),
                  ),
                ),
                Positioned(
                  left: compact ? transport.left - 30 : 12,
                  bottom: 10,
                  child: movement(
                    compact || transport.left < 60
                        ? SizedBox.square(
                            dimension: compact ? 24 : 26,
                            child: FittedBox(child: resizeGrip),
                          )
                        : resizeGrip,
                    compact ? const Offset(0, 4) : const Offset(-6, 7),
                  ),
                ),
                Positioned.fromRect(
                  rect: transport,
                  child: Transform.translate(
                    key: const ValueKey('float-transport-lift'),
                    offset: Offset(0, (compact ? 4 : 14) * (1 - amount)),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        _transportGlass(colors, visible),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: compact ? 4 : 6,
                          children: [
                            skip(false),
                            movement(
                              _HoverKey(
                                label: playing ? '暂停' : '继续播放',
                                icon: playing
                                    ? CupertinoIcons.pause_fill
                                    : CupertinoIcons.play_fill,
                                size: compact ? 32 : 37,
                                iconSize: compact ? 15 : 17,
                                primary: true,
                                onTap: toggle,
                              ),
                              const Offset(0, 4),
                              scale: .85,
                            ),
                            skip(true),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transportGlass(StudioPalette colors, double visible) {
    final pill = Container(
      key: const ValueKey('float-transport-glass'),
      width: compact
          ? 40 + (transport.width - 40) * amount.clamp(0.0, 1.0)
          : 40 + 110 * amount.clamp(0.0, 1.0),
      height: compact ? 22 + 16 * visible : 25 + 19 * visible,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.surface.withValues(
              alpha: colors.high ? 1 : (colors.dark ? .84 : .92),
            ),
            colors.surface.withValues(
              alpha: colors.high ? 1 : (colors.dark ? .56 : .64),
            ),
          ],
        ),
        border: Border.all(
          color: colors.high
              ? colors.ink
              : white.withValues(alpha: colors.dark ? .16 : .68),
          width: .75,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xff161a21).withValues(alpha: .11 * visible),
            blurRadius: 9,
            offset: const Offset(0, 2),
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: colors.high || moving
          ? pill
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: pill,
            ),
    );
  }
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
