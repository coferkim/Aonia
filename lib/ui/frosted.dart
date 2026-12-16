import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';

class FrostedSurface extends StatelessWidget {
  const FrostedSurface({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(32)),
    this.strength = .72,
  });
  final Widget child;
  final BorderRadius radius;
  final double strength;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final noBlur = colors.high || colors.antiGhosting;
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface.withValues(
          alpha: colors.high
              ? 1
              : colors.antiGhosting
              ? .94
              : strength,
        ),
        borderRadius: radius,
        border: Border.all(
          color: colors.high
              ? colors.ink
              : white.withValues(alpha: colors.dark ? .22 : .84),
          width: .9,
        ),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: radius,
      child: noBlur
          ? panel
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 19, sigmaY: 19),
              child: panel,
            ),
    );
  }
}
