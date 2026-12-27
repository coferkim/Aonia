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
  }) : opaque = false,
       expansion = null,
       bottomFlat = false;

  /// Compact player glass and its expansion into the solid record sleeve.
  /// Only the stationary dock samples the route for refraction.
  const LiquidSurface.player({
    super.key,
    required this.radius,
    required this.child,
    this.scene,
    this.expansion = 0,
    this.bottomFlat = false,
  }) : opaque = false,
       panel = false,
       density = .62,
       diffusion = 9,
       elevation = 1,
       windowFrame = false,
       windowArtwork = null,
       movement = null;

  final double? expansion;
  final bool bottomFlat;

  /// An opaque player never samples the list or inherits the glass setting.
  const LiquidSurface.opaque({
    super.key,
    required this.child,
    required this.radius,
    this.panel = false,
  }) : opaque = true,
       expansion = null,
       bottomFlat = false,
       density = 1,
       diffusion = 0,
       scene = null,
       elevation = 1,
       windowFrame = false,
       windowArtwork = null,
       movement = null;

  final bool opaque;
  final Widget child;
  final double radius, density, diffusion;
  final WaterSceneLink? scene;
  final bool panel;
  final double elevation;
  final Listenable? movement;
  final bool windowFrame;
  final ImageProvider? windowArtwork;

  /// Keep the base and its two shadows identical through the entire morph,
  /// including the first and last frame when the sheet takes over painting.
  static BoxDecoration playerFinish(
    StudioPalette colors,
    double radius,
    double expansion, {
    bool bottomFlat = false,
  }) {
    final dark = colors.dark;
    final base = colors.surface;
    final tint = colors.accent;
    final shade = dark ? const Color(0xff04050b) : const Color(0xff1d293e);
    final borderColor = colors.high
        ? colors.ink
        : colors.ink.withValues(alpha: dark ? .145 : .09);
    final borderWidth = colors.high ? 1.5 : .85;
    final borderSide = BorderSide(color: borderColor, width: borderWidth);
    return BoxDecoration(
      borderRadius: bottomFlat
          ? BorderRadius.vertical(top: Radius.circular(radius))
          : BorderRadius.circular(radius),
      color: base,
      gradient: colors.high
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(base, tint, dark ? .094 : .052)!,
                Color.lerp(base, white, dark ? .035 : 0)!,
                Color.lerp(base, colors.paper, dark ? .15 : .32)!,
                Color.lerp(base, tint, dark ? .038 : .022)!,
              ],
              stops: const [0, .34, .68, 1],
            ),
      border: bottomFlat
          ? Border(top: borderSide, left: borderSide, right: borderSide)
          : Border.all(color: borderColor, width: borderWidth),
      boxShadow: colors.high
          ? null
          : [
              BoxShadow(
                color: shade.withValues(alpha: dark ? .39 : .135),
                offset: Offset(0, 7 + 7 * expansion),
                blurRadius: 24 + 18 * expansion,
                spreadRadius: -4,
              ),
              BoxShadow(
                color: shade.withValues(alpha: dark ? .22 : .075),
                offset: const Offset(0, 2),
                blurRadius: 6,
                spreadRadius: -1,
              ),
            ],
    );
  }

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
    if (oldWidget.windowArtwork != widget.windowArtwork) resolveArtwork();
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
        corners = widget.bottomFlat
            ? BorderRadius.vertical(top: Radius.circular(widget.radius))
            : BorderRadius.circular(widget.radius);
    final opening = widget.expansion;
    if (opening != null && !colors.high) {
      final glassFinish = colors.finish;
      final isLiquid = glassFinish.liquid;
      final depth = glassFinish.densityOffset;
      final density = (widget.density + depth + (colors.dark ? .06 : 0)).clamp(
        .40,
        .86,
      );
      final opacity = const Interval(
        0,
        .62,
        curve: Curves.easeOut,
      ).transform(opening);
      final antiGhost = colors.antiGhosting;
      final fill = colors.surface.withValues(
        alpha: antiGhost ? .92 : density,
      );
      final glass = BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              white.withValues(alpha: colors.dark ? .14 : .46),
              fill,
            ),
            Color.alphaBlend(colors.accent.withValues(alpha: .035), fill),
            fill,
            Color.alphaBlend(
              colors.accent.withValues(alpha: colors.dark ? .08 : .055),
              fill,
            ),
            Color.alphaBlend(
              white.withValues(alpha: colors.dark ? .105 : .39),
              fill,
            ),
          ],
          stops: const [0, .14, .37, .84, 1],
        ),
      );
      final useLiquid = (isLiquid || widget.bottomFlat) && !antiGhost;
      final finish = LiquidSurface.playerFinish(
        colors,
        widget.radius,
        opening,
        bottomFlat: widget.bottomFlat,
      );
      return CustomPaint(
        key: target,
        // Match the panel shadow before its aperture opens, including
        // spread, blur and vertical offset. The dock keeps the lighter cast.
        painter: opacity == 1
            ? null
            : _CastShadow(
                widget.radius,
                colors.dark,
                1 + .42 * opening,
                1 - opacity,
                widget.bottomFlat,
              ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: opacity <= 0 || finish.boxShadow == null
                ? null
                : [
                    for (final shadow in finish.boxShadow!)
                      shadow.copyWith(
                        color: shadow.color.withValues(
                          alpha: shadow.color.a * opacity,
                        ),
                      ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: corners,
            child: Stack(
              children: [
                if (opacity < 1 && useLiquid) ...[
                  if (!(widget.bottomFlat && widget.scene != null))
                    Positioned.fill(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: widget.scene == null ? 8 : 1.5,
                          sigmaY: widget.scene == null ? 8 : 1.5,
                          tileMode: TileMode.clamp,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        key: const ValueKey('player-liquid-glass'),
                        painter: _PlayerLiquidLens(
                          pixels,
                          shader,
                          widget.radius,
                          colors,
                          bottomFlat: widget.bottomFlat,
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  if (opacity < 1 && !antiGhost)
                    Positioned.fill(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: widget.diffusion,
                          sigmaY: widget.diffusion,
                          tileMode: TileMode.clamp,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  Positioned.fill(child: DecoratedBox(decoration: glass)),
                  if (opacity < 1 && !antiGhost)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _OpticalEdge(
                            pixels,
                            shader,
                            widget.radius,
                            colors,
                            false,
                            false,
                            refract: false,
                            bottomFlat: widget.bottomFlat,
                          ),
                        ),
                      ),
                    ),
                ],
                if (opacity > 0)
                  Positioned.fill(
                    child: Opacity(
                      opacity: opacity,
                      child: DecoratedBox(
                        decoration: finish.copyWith(boxShadow: const []),
                      ),
                    ),
                  ),
                widget.child,
              ],
            ),
          ),
        ),
      );
    }
    if (widget.opaque || opening != null) {
      return DecoratedBox(
        decoration: LiquidSurface.playerFinish(
          colors,
          widget.radius,
          opening ?? (widget.panel ? 1 : 0),
          bottomFlat: widget.bottomFlat,
        ),
        child: ClipRRect(borderRadius: corners, child: widget.child),
      );
    }
    final offset = colors.finish.densityOffset;
    final fill = colors.surface.withValues(
      alpha: high
          ? 1
          : colors.antiGhosting
          ? .92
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
            if (!high && !colors.antiGhosting && widget.diffusion > 0)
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
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      high
                          ? fill
                          : Color.alphaBlend(
                              white.withValues(alpha: colors.dark ? .048 : .14),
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
                    pixels,
                    shader,
                    widget.radius,
                    colors,
                    widget.panel,
                    widget.windowFrame,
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

Path _topOpenRimPath(Rect rect, double radius, double inset) {
  final r = math.min(radius, math.min(rect.width / 2, rect.height));
  final left = rect.left + inset;
  final right = rect.right - inset;
  final top = rect.top + inset;
  final bottom = rect.bottom;
  final cr = math.max(0.0, r - inset);
  return Path()
    ..moveTo(left, bottom)
    ..lineTo(left, top + cr)
    ..arcToPoint(Offset(left + cr, top), radius: Radius.circular(cr))
    ..lineTo(right - cr, top)
    ..arcToPoint(Offset(right, top + cr), radius: Radius.circular(cr))
    ..lineTo(right, bottom);
}

class _CastShadow extends CustomPainter {
  const _CastShadow(
    this.radius,
    this.dark,
    this.elevation, [
    this.opacity = 1,
    this.bottomFlat = false,
  ]);
  final double radius, elevation, opacity;
  final bool dark, bottomFlat;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || elevation <= 0) return;
    final rect = Offset.zero & size;
    final clampedRadius = bottomFlat
        ? math.min(radius, math.min(size.width / 2, size.height))
        : math.min(radius, size.shortestSide / 2);
    final shape = (bottomFlat
            ? RRect.fromRectAndCorners(
                rect,
                topLeft: Radius.circular(clampedRadius),
                topRight: Radius.circular(clampedRadius),
              )
            : RRect.fromRectAndRadius(rect, Radius.circular(clampedRadius)))
        .scaleRadii();
    canvas.save();
    if (bottomFlat) {
      canvas.clipRect(Rect.fromLTRB(-40, -40, size.width + 40, size.height));
    }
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
            .withValues(alpha: (dark ? .30 : .14) * elevation * opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + 6 * elevation),
    );
    canvas.drawRRect(
      shape.shift(Offset(0, elevation)),
      Paint()
        ..color = const Color(0xff20252f)
            .withValues(alpha: (dark ? .13 : .055) * elevation * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CastShadow old) =>
      old.radius != radius ||
      dark != old.dark ||
      old.elevation != elevation ||
      old.opacity != opacity ||
      old.bottomFlat != bottomFlat;
}

class _OpticalEdge extends CustomPainter {
  _OpticalEdge(
    this.image,
    this.shader,
    this.radius,
    this.colors,
    this.panel,
    this.windowFrame, {
    this.refract = true,
    this.bottomFlat = false,
  }) : super(repaint: image);
  final ValueNotifier<ui.Image?> image;
  final ui.FragmentShader? shader;
  final double radius;
  final StudioPalette colors;
  final bool panel, windowFrame, refract, bottomFlat;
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
    if (refract && program != null && pixels != null && !colors.high) {
      final scale = math.max(
        size.width / pixels.width,
        size.height / pixels.height,
      );
      final capture = windowFrame
          ? Size(pixels.width * scale, pixels.height * scale)
          : size;
      bindGlass(
        program,
        size: size,
        capture: capture,
        origin: windowFrame
            ? Offset(
                (capture.width - size.width) / 2,
                (capture.height - size.height) / 2,
              )
            : Offset.zero,
        padding: windowFrame ? 0 : glassCapturePad,
        corner: shape.tlRadiusX,
        dark: colors.dark,
        image: pixels,
        surface: windowFrame
            ? 3
            : panel
            ? 2
            : 1,
      );
      final band = Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(shape)
        ..addRRect(
          shape.deflate(
            windowFrame
                ? 22
                : panel
                ? 14
                : 9,
          ),
        );
      canvas.drawPath(band, Paint()..shader = program);
    }
    if (windowFrame) return;
    final rimPaint = Paint()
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
      ).createShader(rect);
    if (bottomFlat) {
      canvas.drawPath(_topOpenRimPath(rect, radius, .65), rimPaint);
    } else {
      canvas.drawRRect(shape.deflate(.65), rimPaint);
    }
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
      old.refract != refract ||
      old.bottomFlat != bottomFlat;
}

/// Full-capsule optical liquid glass lens matching [NavLens], giving the
/// floating mini-player crystal-clear refraction, chromatic edge dispersion,
/// and luminous specular highlights in [GlassFinish.airy] ("通透") mode.
class _PlayerLiquidLens extends CustomPainter {
  _PlayerLiquidLens(
    this.image,
    this.shader,
    this.radius,
    this.colors, {
    this.bottomFlat = false,
  }) : super(repaint: image);
  final ValueNotifier<ui.Image?> image;
  final ui.FragmentShader? shader;
  final double radius;
  final StudioPalette colors;
  final bool bottomFlat;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final clampedRadius = bottomFlat
        ? math.min(radius, math.min(size.width / 2, size.height))
        : math.min(radius, size.shortestSide / 2);
    final capsule = (bottomFlat
            ? RRect.fromRectAndCorners(
                Rect.fromLTRB(.6, .6, size.width - .6, size.height),
                topLeft: Radius.circular(clampedRadius),
                topRight: Radius.circular(clampedRadius),
              )
            : RRect.fromRectAndRadius(
                rect.deflate(.6),
                Radius.circular(clampedRadius),
              ))
        .scaleRadii();
    final program = shader, pixels = image.value;
    // Keep the top-left / top-right optical dome matched to the outer clip
    // and open the bottom edge so docked glass meets the nav rail cleanly.
    final shaderCorner = bottomFlat ? clampedRadius : capsule.tlRadiusX;
    if (!colors.high && pixels != null && program != null) {
      bindGlass(
        program,
        size: size,
        capture: size,
        origin: Offset.zero,
        padding: glassCapturePad,
        corner: shaderCorner,
        dark: colors.dark,
        image: pixels,
        rail: true,
        surface: 0,
        flatBottom: bottomFlat,
      );
      canvas.drawRRect(capsule, Paint()..shader = program);
    } else {
      canvas.drawRRect(
        capsule,
        Paint()
          ..color = colors.surface.withValues(alpha: colors.dark ? .34 : .20),
      );
    }
    if (bottomFlat && colors.lensTint > 0) {
      canvas.drawRRect(
        capsule,
        Paint()..color = colors.navWash.withValues(alpha: colors.lensTint),
      );
    }
    // Delicate specular glaze + bottom caustic accent without milky wash.
    canvas.drawRRect(
      capsule,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            white.withValues(
              alpha: bottomFlat ? .14 : (colors.dark ? .11 : .20),
            ),
            white.withValues(alpha: 0),
            white.withValues(alpha: 0),
            (bottomFlat
                    ? white
                    : (colors.dark ? colors.accent : white))
                .withValues(
                  alpha: bottomFlat
                      ? (colors.dark ? .08 : .14)
                      : (colors.dark ? .10 : .15),
                ),
          ],
          stops: const [0, .28, .72, 1],
        ).createShader(rect),
    );
    // Clean Fresnel glass rim matching the navigation bar.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          white.withValues(alpha: colors.dark ? .46 : .92),
          white.withValues(alpha: colors.dark ? .08 : .22),
          white.withValues(alpha: colors.dark ? .05 : .14),
          white.withValues(alpha: colors.dark ? .28 : .74),
        ],
        stops: const [0, .32, .68, 1],
      ).createShader(rect);
    if (bottomFlat) {
      canvas.drawPath(_topOpenRimPath(rect, radius, .6), rimPaint);
    } else {
      canvas.drawRRect(capsule, rimPaint);
    }
  }

  @override
  bool shouldRepaint(_PlayerLiquidLens old) =>
      old.colors.finish != colors.finish ||
      old.image != image ||
      old.shader != shader ||
      old.radius != radius ||
      old.colors.dark != colors.dark ||
      old.colors.high != colors.high ||
      old.colors.accent != colors.accent ||
      old.bottomFlat != bottomFlat;
}
