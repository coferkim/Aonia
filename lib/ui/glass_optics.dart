import 'dart:ui' as ui;

const glassCapturePad = 36.0;
Future<ui.FragmentProgram> get glassProgram =>
    ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');

void bindGlass(
  ui.FragmentShader shader, {
  required ui.Size size,
  required ui.Size capture,
  required ui.Offset origin,
  required double corner,
  required bool dark,
  required ui.Image image,
  bool rail = false,
  double surface = 0,
  double padding = glassCapturePad,
  bool flatBottom = false,
}) {
  shader
    ..setFloat(0, size.width)
    ..setFloat(1, size.height)
    ..setFloat(2, capture.width)
    ..setFloat(3, capture.height)
    ..setFloat(4, origin.dx)
    ..setFloat(5, origin.dy)
    ..setFloat(6, padding)
    ..setFloat(7, dark ? 1 : 0)
    ..setFloat(8, rail ? 1 : 0)
    ..setFloat(9, corner)
    ..setFloat(10, surface)
    ..setFloat(11, flatBottom ? 1 : 0)
    ..setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
}
