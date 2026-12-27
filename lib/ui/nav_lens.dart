import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';
import 'glass_optics.dart';
import 'nav_geometry.dart';

class NavLens extends CustomPainter {
  NavLens(
    this.shader,
    this.image,
    this.frame,
    this.width,
    this.colors,
    this.contact, {
    this.rail = false,
    this.origin,
    this.captureSize,
    this.corner,
  }) : super(repaint: image);
  static const capturePad = glassCapturePad;
  final ui.FragmentShader? shader;
  final ValueNotifier<ui.Image?> image;
  final NavGeometry frame;
  final double width, contact;
  final bool rail;
  final Offset? origin;
  final Size? captureSize;
  final double? corner;
  final StudioPalette colors;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size,
        capsule = RRect.fromRectAndRadius(
          rect.deflate(.8),
          Radius.circular(corner ?? size.height / 2),
        );
    final program = shader, pixels = image.value;
    final path = Path()..addRRect(capsule);
    if (!colors.high) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(24))
          ..addRRect(capsule),
      );
      canvas.drawShadow(
        path,
        const Color(0xff202334).withValues(alpha: rail ? .16 : .20),
        rail ? 6 : 3,
        true,
      );
      if (rail) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x22203149)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
      }
      // Subtle Fresnel outer catchlight around both the rail and active lens.
      canvas.drawRRect(
        capsule,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rail ? 1.8 : 2.2
          ..color = white.withValues(
            alpha: colors.dark ? (rail ? .10 : .16) : (rail ? .32 : .42),
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.outer, rail ? 6 : 8),
      );
      canvas.restore();
    }
    final fallbackFill = colors.surface.withValues(
      alpha: colors.dark ? (rail ? .34 : .32) : (rail ? .14 : .22),
    );
    if (!colors.high && pixels != null && program != null) {
      final sampleOrigin =
          origin ??
          (rail ? NavGeometry.rail(width) : frame.lens).topLeft +
              Offset(frame.barShift, 0);
      bindGlass(
        program,
        size: size,
        capture: captureSize ?? Size(width, NavGeometry.height),
        origin: sampleOrigin,
        corner: corner ?? size.height / 2,
        dark: colors.dark,
        image: pixels,
        rail: rail,
      );
      canvas.drawRRect(capsule, Paint()..shader = program);
    } else {
      canvas.drawRRect(
        capsule,
        Paint()
          ..color = colors.high
              ? (rail ? colors.surface : colors.accentWash)
              : fallbackFill,
      );
    }
    if (!colors.high) {
      if (colors.lensTint > 0) {
        canvas.drawRRect(
          capsule,
          Paint()..color = colors.navWash.withValues(alpha: colors.lensTint),
        );
      }
      // Crystal-clear specular highlight & subtle bottom caustic glow (zero white wash).
      canvas.drawRRect(
        capsule,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              white.withValues(
                alpha: (rail ? .14 : .24) + .08 * contact.clamp(0.0, 1.0),
              ),
              white.withValues(alpha: 0),
              white.withValues(alpha: 0),
              (rail ? white : colors.accent).withValues(
                alpha: rail ? (colors.dark ? .08 : .14) : .11,
              ),
            ],
            stops: const [0, .28, .72, 1],
          ).createShader(rect),
      );
    }
    // Clean Fresnel glass rim (real spectral dispersion comes from the refracted scene).
    canvas.drawRRect(
      capsule,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = colors.high ? 1.7 : (rail ? 1.05 : 1.25)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.high
              ? [
                  rail ? colors.ink : colors.accent,
                  rail ? colors.ink : colors.accent,
                ]
              : [
                  white.withValues(alpha: colors.dark ? .46 : .92),
                  white.withValues(alpha: colors.dark ? .08 : .22),
                  white.withValues(alpha: colors.dark ? .05 : .14),
                  white.withValues(alpha: colors.dark ? .28 : .74),
                ],
          stops: colors.high ? null : const [0, .32, .68, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(NavLens old) =>
      old.shader != shader ||
      old.image != image ||
      old.rail != rail ||
      (!rail && old.frame.lens != frame.lens) ||
      old.frame.barShift != frame.barShift ||
      old.width != width ||
      old.origin != origin ||
      old.captureSize != captureSize ||
      old.corner != corner ||
      old.colors.finish != colors.finish ||
      old.colors.accent != colors.accent ||
      old.colors.dark != colors.dark ||
      old.colors.high != colors.high ||
      old.contact != contact;
}
