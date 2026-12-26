import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';
import 'nav_geometry.dart';

class NavTabFace extends StatelessWidget {
  const NavTabFace({
    super.key,
    required this.index,
    required this.item,
    required this.proximity,
    this.lensOffset = 0,
    required this.hovered,
    required this.focused,
    required this.colors,
    this.side = 0,
  });

  final int index;
  final (IconData, IconData, String) item;
  final double proximity, lensOffset;
  final bool hovered, focused;
  final StudioPalette colors;
  final double side;

  @override
  Widget build(BuildContext context) {
    final reduce = quiet(context);
    final focus = (proximity * proximity * (3.0 - 2.0 * proximity)).clamp(
      0.0,
      1.0,
    );
    final pullX = reduce ? 0.0 : lensOffset * focus * 4.5;
    final tabScale = reduce ? 1.0 : 1.0 + 0.08 * focus;
    final glyphScale = reduce ? 1.0 : 1.0 + 0.07 * focus;
    final glyphLift = reduce ? 0.0 : -1.5 * focus;
    final labelWeight = FontWeight.lerp(
      FontWeight.w500,
      FontWeight.w700,
      focus,
    )!;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: hovered ? 1 : 0),
      duration: motionTime(context, 250),
      curve: stateEase,
      builder: (context, hover, child) {
        final inactive = colors.high
            ? colors.ink
            : colors.ink.withValues(alpha: colors.dark ? .58 : .54);
        final active = colors.lyricInk;
        final color = Color.lerp(
          inactive,
          active,
          (focus + (1 - focus) * hover * .78).clamp(0.0, 1.0),
        )!;
        return Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                width: double.infinity,
                height: NavGeometry.railHeight,
                child: Opacity(
                  key: ValueKey('nav-hover-$index'),
                  opacity: hover,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        NavGeometry.railHeight / 2,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          white.withValues(
                            alpha: colors.high
                                ? .25
                                : colors.dark
                                ? .095
                                : .18,
                          ),
                          colors.accent.withValues(
                            alpha: colors.high ? .24 : .095,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: focused ? 1 : 0,
              duration: motionTime(context, stateDuration),
              curve: stateEase,
              child: SizedBox(
                width: double.infinity,
                height: NavGeometry.railHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.accent, width: 2),
                    borderRadius: BorderRadius.circular(32),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12 + side * 2),
              child: SizedBox(
                height: NavGeometry.railHeight - 18,
                child: side >= .5
                    ? Opacity(
                        opacity: ((side - .5) * 2).clamp(0, 1),
                        child: Row(
                          children: [
                            SizedBox.square(
                              key: ValueKey('nav-glyph-$index'),
                              dimension: 20,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Opacity(
                                    opacity: 1 - proximity,
                                    child: Icon(
                                      item.$1,
                                      size: 19,
                                      color: color,
                                    ),
                                  ),
                                  Opacity(
                                    opacity: proximity,
                                    child: Icon(
                                      item.$2,
                                      size: 19,
                                      color: color,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(
                                  14,
                                  weight: FontWeight.lerp(
                                    FontWeight.w500,
                                    FontWeight.w700,
                                    proximity,
                                  )!,
                                  color: color,
                                ),
                              ),
                            ),
                            if (item.$3 == '个人心动')
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.accentWash,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'FM',
                                    style: mono(
                                      10,
                                      color: colors.lyricInk,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      )
                    : Opacity(
                        opacity: (1 - side * 2).clamp(0, 1),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Transform.translate(
                            offset: Offset(pullX, reduce ? 0 : -hover),
                            child: Transform.scale(
                              scale: tabScale,
                              child: SizedBox(
                                width: 48 + 68 * side,
                                height: 40,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Transform.translate(
                                      offset: Offset(
                                        -34 * side,
                                        -9 * (1 - side) + glyphLift,
                                      ),
                                      child: Transform.scale(
                                        scale: glyphScale,
                                        child: SizedBox.square(
                                          key: ValueKey('nav-glyph-$index'),
                                          dimension: 20,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Opacity(
                                                opacity: 1 - focus,
                                                child: Icon(
                                                  item.$1,
                                                  size: 20,
                                                  color: color,
                                                ),
                                              ),
                                              Opacity(
                                                opacity: focus,
                                                child: Icon(
                                                  item.$2,
                                                  size: 20,
                                                  color: color,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Transform.translate(
                                      offset: Offset(
                                        4 * side,
                                        12 * (1 - side),
                                      ),
                                      child: Text(
                                        item.$3,
                                        style: type(
                                          12 + 3 * side,
                                          height: 1.17,
                                          weight: labelWeight,
                                          color: color,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
