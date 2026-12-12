import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';
import 'appearance.dart';
import 'glass_optics.dart';
import 'water_scene.dart';

class LiquidSurface extends StatefulWidget {
  const LiquidSurface({
    super.key,
    required this.child,
    this.radius = 32,
    this.density = .45,
    this.diffusion = 14,
    this.scene,
    this.panel = false,
    this.elevation = 1,
    this.movement,
    this.windowFrame = false,
    this.windowArtwork,
    this.windowBackdrop,
  });
  final Widget child;
  final double radius, density, diffusion;
  final WaterSceneLink? scene;
  final bool panel;
  final double elevation;
  final Listenable? movement;
  final bool windowFrame;
  final ImageProvider? windowArtwork;
  final ValueNotifier<ui.Image?>? windowBackdrop;
  @override
  State<LiquidSurface> createState() => _LiquidSurfaceState();
}

class _LiquidSurfaceState extends State<LiquidSurface> {
  final target = GlobalKey();
  final pixels = ValueNotifier<ui.Image?>(null);
  ui.FragmentShader? shader;
  Animation<double>? route;
  bool high = false, loading = false;
  double ratio = 1;
  ImageStream? artwork;
  late final artworkListener = ImageStreamListener((info, _) {
    final old = pixels.value;
    pixels.value = info.image.clone();
    info.dispose();
    old?.dispose();
  }, onError: (Object _, StackTrace? stack) {});

  void resolveArtwork() {
    if (widget.windowBackdrop != null) {
      if (shader == null && !loading) load();
      return;
    }
    final next = widget.windowArtwork?.resolve(
      createLocalImageConfiguration(context),
    );
    if (next?.key == artwork?.key) return;
    artwork?.removeListener(artworkListener);
    artwork = next;
    final old = pixels.value;
    pixels.value = null;
    old?.dispose();
    next?.addListener(artworkListener);
    if (next != null && shader == null && !loading) load();
  }

  void listen(WaterSceneLink? old) {
    old?.removeListener(captureSoon);
    widget.scene?.addListener(captureSoon);
    if (widget.scene != null && shader == null && !loading) load();
    captureSoon();
  }

  Future<void> load() async {
    loading = true;
    try {
      final program = await glassProgram;
      if (!mounted) return;
      shader = program.fragmentShader();
      setState(() {});
      captureSoon();
    } on Exception {
      return;
    } finally {
      loading = false;
    }
  }

  void captureSoon() {
    if (!mounted || high || shader == null) return;
    final scene = widget.scene;
    scene?.captureSoon(
      target: target,
      padding: glassCapturePad,
      ratio: (size) {
        final area =
            size + const Offset(glassCapturePad * 2, glassCapturePad * 2);
        return math.min(ratio, math.sqrt(200000 / (area.width * area.height)));
      },
      isCurrent: () => mounted && !high && widget.scene == scene,
      pixels: pixels,
    );
  }

  @override
  void initState() {
    super.initState();
    listen(null);
    widget.movement?.addListener(captureSoon);
  }

  @override
  void didUpdateWidget(LiquidSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scene != widget.scene) listen(oldWidget.scene);
    if (oldWidget.movement != widget.movement) {
      oldWidget.movement?.removeListener(captureSoon);
      widget.movement?.addListener(captureSoon);
    }
    if (oldWidget.windowArtwork != widget.windowArtwork ||
        oldWidget.windowBackdrop != widget.windowBackdrop) {
      resolveArtwork();
    }
    captureSoon();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    high = MediaQuery.highContrastOf(context);
    ratio = MediaQuery.devicePixelRatioOf(context);
    if (widget.windowFrame) resolveArtwork();
    final next = ModalRoute.of(context)?.animation;
    if (route != next) {
      route?.removeListener(captureSoon);
      route = next;
      route?.addListener(captureSoon);
    }
    captureSoon();
  }

  @override
  void dispose() {
    widget.scene?.removeListener(captureSoon);
    widget.movement?.removeListener(captureSoon);
    route?.removeListener(captureSoon);
    artwork?.removeListener(artworkListener);
    pixels.value?.dispose();
    pixels.dispose();
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context),
        corners = BorderRadius.circular(widget.radius);
    final offset = AppearanceScope.of(context)?.finish.densityOffset ?? 0;
    final fill = colors.surface.withValues(
      alpha: high
          ? 1
          : (widget.density + offset).clamp(
              widget.windowFrame ? .08 : .12,
              widget.windowFrame ? .72 : .98,
            ),
    );
    return CustomPaint(
      key: target,
      painter: high || widget.windowFrame
          ? null
          : _CastShadow(widget.radius, colors.dark, widget.elevation),
      child: ClipRRect(
        borderRadius: widget.windowFrame ? BorderRadius.zero : corners,
        child: Stack(
          children: [
            if (!high && widget.diffusion > 0)
              Positioned.fill(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: widget.diffusion,
                    sigmaY: widget.diffusion,
                    tileMode: TileMode.clamp,
                  ),
                  blendMode: BlendMode.src,
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned.fill(
              child: widget.windowFrame && widget.windowBackdrop != null
                  ? ValueListenableBuilder<ui.Image?>(
                      valueListenable: widget.windowBackdrop!,
                      builder: (context, live, fallback) =>
                          live != null && !high
                          ? const SizedBox.shrink()
                          : fallback!,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              high
                                  ? fill
                                  : Color.alphaBlend(
                                      white.withValues(
                                        alpha: colors.dark ? .048 : .14,
                                      ),
                                      fill,
                                    ),
                              fill,
                              high
                                  ? fill
                                  : Color.alphaBlend(
                                      colors.accent.withValues(
                                        alpha: colors.dark ? .045 : .027,
                                      ),
                                      fill,
                                    ),
                            ],
                            stops: const [0, .48, 1],
                          ),
                        ),
                      ),
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            high
                                ? fill
                                : Color.alphaBlend(
                                    white.withValues(
                                      alpha: colors.dark ? .048 : .14,
                                    ),
                                    fill,
                                  ),
                            fill,
                            high
                                ? fill
                                : Color.alphaBlend(
                                    colors.accent.withValues(
                                      alpha: colors.dark ? .045 : .027,
                                    ),
                                    fill,
                                  ),
                          ],
                          stops: const [0, .48, 1],
                        ),
                      ),
                    ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _OpticalEdge(
                    widget.windowBackdrop ?? pixels,
                    shader,
                    widget.radius,
                    colors,
                    widget.panel,
                    widget.windowFrame,
                    widget.windowBackdrop != null,
                  ),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _CastShadow extends CustomPainter {
  const _CastShadow(this.radius, this.dark, this.elevation);
  final double radius, elevation;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || elevation <= 0) return;
    final rect = Offset.zero & size;
    final clampedRadius = math.min(radius, size.shortestSide / 2);
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(clampedRadius),
    ).scaleRadii();
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(40))
        ..addRRect(shape),
    );
    canvas.drawRRect(
      shape.shift(Offset(0, 4 * elevation)),
      Paint()
        ..color = const Color(0xff242734)
            .withValues(alpha: (dark ? .30 : .14) * elevation)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + 6 * elevation),
    );
    canvas.drawRRect(
      shape.shift(Offset(0, elevation)),
      Paint()
        ..color = const Color(0xff20252f)
            .withValues(alpha: (dark ? .13 : .055) * elevation)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CastShadow old) =>
      old.radius != radius || dark != old.dark || old.elevation != elevation;
}

class _OpticalEdge extends CustomPainter {
  _OpticalEdge(
    this.image,
    this.shader,
    this.radius,
    this.colors,
    this.panel,
    this.windowFrame,
    this.liveBackdrop,
  ) : super(repaint: image);
  final ValueNotifier<ui.Image?> image;
  final ui.FragmentShader? shader;
  final double radius;
  final StudioPalette colors;
  final bool panel, windowFrame, liveBackdrop;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final clampedRadius = math.min(radius, size.shortestSide / 2);
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(clampedRadius),
    ).scaleRadii();
    final program = shader, pixels = image.value;
    if (program != null && pixels != null && !colors.high) {
      final useLiveWindow = windowFrame && liveBackdrop;
      final scale = math.max(
        size.width / pixels.width,
        size.height / pixels.height,
      );
      final capture = windowFrame && !useLiveWindow
          ? Size(pixels.width * scale, pixels.height * scale)
          : size;
      bindGlass(
        program,
        size: size,
        capture: capture,
        origin: windowFrame && !useLiveWindow
            ? Offset(
                (capture.width - size.width) / 2,
                (capture.height - size.height) / 2,
              )
            : Offset.zero,
        padding: useLiveWindow
            ? 48.0
            : windowFrame
            ? 0
            : glassCapturePad,
        corner: shape.tlRadiusX,
        dark: colors.dark,
        image: pixels,
        surface: windowFrame
            ? 3
            : panel
            ? 2
            : 1,
      );
      if (useLiveWindow) {
        // Full-capsule live optical liquid glass refraction over the real
        // captured Windows desktop backdrop.
        canvas.drawRRect(shape, Paint()..shader = program);
      } else {
        final band = Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(shape)
          ..addRRect(shape.deflate(windowFrame ? 16 : panel ? 14 : 9));
        canvas.drawPath(band, Paint()..shader = program);
      }
    }
    if (windowFrame) return;
    canvas.drawRRect(
      shape.deflate(.65),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.high
              ? [colors.ink, colors.ink]
              : [
                  white.withValues(alpha: colors.dark ? .40 : .92),
                  white.withValues(alpha: .18),
                  white.withValues(alpha: colors.dark ? .10 : .25),
                  white.withValues(alpha: colors.dark ? .25 : .70),
                ],
          stops: colors.high ? null : const [0, .29, .70, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_OpticalEdge old) =>
      old.image != image ||
      old.shader != shader ||
      old.radius != radius ||
      old.colors.dark != colors.dark ||
      old.colors.high != colors.high ||
      old.panel != panel ||
      old.windowFrame != windowFrame ||
      old.liveBackdrop != liveBackdrop;
}
