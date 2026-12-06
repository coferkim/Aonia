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
      canvas.restore();
    }
    final fill = colors.surface.withValues(
      alpha: colors.dark ? (rail ? .48 : .43) : (rail ? .46 : .58),
    );
    if (!colors.high && pixels != null && program != null) {
      canvas.drawRRect(capsule, Paint()..color = fill);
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
              : fill,
      );
    }
    if (!colors.high) {
      canvas.drawRRect(
        capsule,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              white.withValues(
                alpha: (rail ? .085 : .20) + .07 * contact.clamp(0.0, 1.0),
              ),
              white.withValues(alpha: .018),
              (rail ? colors.ink : colors.accent).withValues(
                alpha: rail ? .035 : .075,
              ),
            ],
            stops: const [0, .48, 1],
          ).createShader(rect),
      );
    }
    canvas.drawRRect(
      capsule,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = colors.high ? 1.7 : (rail ? 1 : 1.45)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.high
              ? [
                  rail ? colors.ink : colors.accent,
                  rail ? colors.ink : colors.accent,
                ]
              : [
                  white.withValues(alpha: colors.dark ? .44 : .90),
                  white.withValues(alpha: rail ? .14 : .28),
                  colors.ink.withValues(alpha: rail ? .08 : .12),
                  white.withValues(alpha: colors.dark ? .22 : .64),
                ],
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
      old.colors.accent != colors.accent ||
      old.colors.dark != colors.dark ||
      old.colors.high != colors.high ||
      old.contact != contact;
}
