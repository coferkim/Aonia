import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

import '../studio/track.dart';
import 'design.dart';
import 'player_ambience.dart';

class AlbumBackdrop extends StatelessWidget {
  const AlbumBackdrop({
    super.key,
    required this.art,
    this.path,
    this.panel = false,
    this.focus = false,
    this.playing = false,
    this.illustrated = false,
    this.blurArtwork = false,
    this.classicOrbit = false,
    this.artwork,
    this.sampledPalette,
  });

  final String? art, path;
  final bool panel, focus, playing, illustrated, blurArtwork, classicOrbit;
  final Widget? artwork;
  final (Color, Color)? sampledPalette;

  @override
  Widget build(BuildContext context) =>
      (illustrated && artwork != null) || sampledPalette != null
      ? _paintBackdrop(context, sampledPalette)
      : AlbumPalette(art: art, path: path, builder: _paintBackdrop);

  Widget _paintBackdrop(BuildContext context, (Color, Color)? light) {
    final colors = palette(context);
    if (colors.high) {
      return ColoredBox(color: panel ? clear : colors.paper);
    }
    final first = light?.$1 ?? colors.accent;
    final second = light?.$2 ?? const Color(0xff8c9ca2);
    final dark = colors.dark;
    final base = focus && dark
        ? (colors.antiGhosting
              ? const Color(0xff1c202c)
              : defaultTargetPlatform == TargetPlatform.android
              ? const Color(0xff151926)
              : const Color(0xff0c1022))
        : colors.paper;
    final primary = focus ? Color.lerp(first, colors.accent, .52)! : first;
    final secondary = focus ? Color.lerp(second, colors.accent, .31)! : second;
    final strength = focus ? (dark ? .53 : .26) : (dark ? .33 : .24);
    final motion = motionTime(context, 490);
    final hasArtwork = illustrated && artwork != null;
    final stack = Stack(
      fit: StackFit.expand,
      children: [
        if (hasArtwork)
          ColoredBox(color: base)
        else ...[
          AnimatedContainer(
            duration: motion,
            curve: stateEase,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(
                    base,
                    primary,
                    strength * .58,
                  )!.withValues(alpha: panel ? .72 : 1),
                  Color.lerp(
                    base,
                    secondary,
                    strength * .13,
                  )!.withValues(alpha: panel ? .22 : 1),
                  Color.lerp(
                    base,
                    primary,
                    strength * .32,
                  )!.withValues(alpha: panel ? .55 : 1),
                ],
                stops: const [0, .56, 1],
              ),
            ),
          ),
          for (final (shade, origin) in [
            (primary, const Alignment(-.85, -.75)),
            (secondary, const Alignment(.76, .80)),
          ])
            AnimatedContainer(
              duration: motion,
              curve: stateEase,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: origin,
                  radius: focus ? .93 : .75,
                  colors: [
                    shade.withValues(alpha: strength * (panel ? .48 : .72)),
                    shade.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
        ],
        if (hasArtwork) ...[
          AmbientMotion(
            enabled: true,
            period: const Duration(seconds: 24),
            builder: (context, phase) => ClipRect(
              child: AnimatedBuilder(
                animation: phase,
                child: RepaintBoundary(
                  child: classicOrbit
                      ? artwork!
                      : backdropTone(
                          colors,
                          blurArtwork
                              ? ImageFiltered(
                                  key: const ValueKey(
                                    'lyric-cover-backdrop-blur',
                                  ),
                                  imageFilter: ui.ImageFilter.blur(
                                    sigmaX: 34,
                                    sigmaY: 34,
                                    tileMode: TileMode.clamp,
                                  ),
                                  child: artwork!,
                                )
                              : artwork!,
                        ),
                ),
                builder: (context, child) {
                  if (quiet(context) || colors.antiGhosting) return child!;
                  final t = phase.value * 2 * math.pi;
                  return FractionalTranslation(
                    key: const ValueKey('dynamic-backdrop-motion'),
                    translation: Offset(
                      .012 * math.sin(t) + .004 * math.sin(3 * t),
                      .011 * math.cos(2 * t + .8) + .005 * math.sin(t),
                    ),
                    child: Transform.scale(
                      scale: 1.046 + .006 * math.sin(2 * t),
                      child: child,
                    ),
                  );
                },
              ),
            ),
          ),
          if (classicOrbit || dark)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(
                      colors.paper,
                      colors.accent,
                      dark ? .06 : .04,
                    )!.withValues(alpha: dark ? .51 : .60),
                    colors.paper.withValues(alpha: dark ? .72 : .78),
                    Color.lerp(
                      colors.paper,
                      colors.accent,
                      .10,
                    )!.withValues(alpha: dark ? .80 : .65),
                  ],
                ),
              ),
            ),
        ] else if (focus) ...[
          if (dark)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.08),
                  radius: .77,
                  colors: [Color(0x800a1022), Color(0x000a1022)],
                ),
              ),
            ),
          AmbientMotion(
            enabled: playing,
            period: const Duration(seconds: 29),
            builder: (context, phase) => ClipRect(
              child: AnimatedBuilder(
                animation: phase,
                child: const RepaintBoundary(
                  child: CustomPaint(painter: _Harmonics()),
                ),
                builder: (context, child) {
                  final t = phase.value * math.pi * 2;
                  return FractionalTranslation(
                    translation: Offset(.027 * math.sin(t), .032 * math.cos(t)),
                    child: Transform.scale(scale: 1.10, child: child),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
    // Avoid wrapping animating AmbientMotion layers in an outer RepaintBoundary,
    // which would force Skia to flatten the entire 1080p backdrop into an
    // offscreen FBO on every vsync tick.
    return IgnorePointer(
      child: hasArtwork || focus ? stack : RepaintBoundary(child: stack),
    );
  }
}

/// Resolve both sides of the cover once per artwork change, independently
/// of hover, scrolling, or any movement of the resulting gradient.
class AlbumPalette extends StatefulWidget {
  const AlbumPalette({super.key, this.art, this.path, required this.builder});
  final String? art, path;
  final Widget Function(BuildContext, (Color, Color)?) builder;

  @override
  State<AlbumPalette> createState() => _AlbumPaletteState();
}

class _AlbumPaletteState extends State<AlbumPalette> {
  ImageStream? stream;
  ImageStreamListener? listener;
  (Color, Color)? light;
  int revision = 0;

  void resolve() {
    if (listener case final active?) {
      stream?.removeListener(active);
    }
    final request = ++revision;
    final thumbnail = cloudImageCandidates(cloudThumbnail(widget.art, 96))
        .firstOrNull;
    final ImageProvider<Object>? provider = widget.path != null
        ? FileImage(File(widget.path!))
        : thumbnail == null
        ? null
        : NetworkImage(thumbnail, headers: cloudImageHeaders);
    listener = null;
    stream = null;
    if (provider == null) {
      light = null;
      return;
    }
    stream = ResizeImage(
      provider,
      width: 48,
      height: 48,
      policy: ResizeImagePolicy.fit,
    ).resolve(createLocalImageConfiguration(context));
    listener = ImageStreamListener(
      (info, _) async {
        try {
          final image = info.image;
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawStraightRgba,
          );
          if (!mounted || request != revision || bytes == null) return;
          final pixels = bytes.buffer.asUint8List(
            bytes.offsetInBytes,
            bytes.lengthInBytes,
          );
          Color sample({required bool left}) {
            double red = 0, green = 0, blue = 0, total = 0;
            for (var y = 0; y < image.height; y += 2) {
              for (var x = 0; x < image.width; x += 2) {
                if ((x < image.width / 2) != left) continue;
                final index = (x + y * image.width) * 4;
                final color = Color.fromARGB(
                  255,
                  pixels[index],
                  pixels[index + 1],
                  pixels[index + 2],
                );
                final hsl = HSLColor.fromColor(color);
                final weight =
                    (pixels[index + 3] / 255) *
                    (.15 + hsl.saturation) *
                    (1 - (hsl.lightness - .51).abs());
                red += color.r * weight;
                green += color.g * weight;
                blue += color.b * weight;
                total += weight;
              }
            }
            if (total == 0) return const Color(0xff85828a);
            return Color.from(
              alpha: 1,
              red: red / total,
              green: green / total,
              blue: blue / total,
            );
          }

          setState(() => light = (sample(left: true), sample(left: false)));
        } finally {
          info.dispose();
        }
      },
      onError: (Object _, StackTrace? _) {
        if (mounted && request == revision && light != null) {
          setState(() => light = null);
        }
      },
    );
    stream!.addListener(listener!);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (stream == null) resolve();
  }

  @override
  void didUpdateWidget(AlbumPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.art != widget.art || oldWidget.path != widget.path) resolve();
  }

  @override
  void dispose() {
    if (listener case final active?) stream?.removeListener(active);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, light);
}

/// The linework is rasterized once. Only its compositor transform changes.
class _Harmonics extends CustomPainter {
  const _Harmonics();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final strand = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (var i = 0; i < 17; i++) {
      final v = i / 16;
      strand.color = const Color(0xffc9e7ff).withValues(alpha: .10 - .075 * v);
      canvas.drawPath(
        Path()
          ..moveTo(-.1 * w, (.25 - .22 * v) * h)
          ..cubicTo(
            .12 * w,
            (.40 + v * .28) * h,
            .33 * w,
            (-.12 + v * .16) * h,
            .82 * w,
            -.08 * h,
          ),
        strand,
      );
      canvas.drawPath(
        Path()
          ..moveTo(.20 * w, 1.10 * h)
          ..cubicTo(
            .53 * w,
            (.88 - v * .19) * h,
            .79 * w,
            (1.01 - v * .26) * h,
            1.08 * w,
            (.46 + .25 * v) * h,
          ),
        strand,
      );
    }
    final dust = Paint();
    final random = math.Random(37);
    for (var i = 0; i < 130; i++) {
      final x = random.nextDouble(), y = random.nextDouble();
      if (x > .12 && x < .88 && y > .33 && y < .66) continue;
      dust.color = const Color(0xfff1f8ff)
          .withValues(alpha: .06 + .23 * random.nextDouble());
      canvas.drawCircle(
        Offset(x * w, y * h),
        .42 + random.nextDouble() * .91,
        dust,
      );
    }
  }

  @override
  bool shouldRepaint(_Harmonics oldDelegate) => false;
}
