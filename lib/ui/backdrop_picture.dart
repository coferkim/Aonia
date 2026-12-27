part of 'design.dart';

// Brighten midtones while preserving true black, white and saturated colors.
// A white overlay would flatten both the shadows and the cover's chroma.
Widget backdropTone(StudioPalette colors, Widget picture) =>
    colors.dark || colors.high
    ? picture
    : ColorFiltered(
        colorFilter: const ColorFilter.linearToSrgbGamma(),
        child: picture,
      );

// The detail removed by a strong blur need not be decoded at display DPR.
ImageProvider sizedBackdrop(ImageProvider source, double blur) {
  final bound = blur >= 24
      ? 256
      : blur >= 8
      ? 512
      : 1200;
  return ResizeImage(
    source,
    width: bound,
    height: bound,
    policy: ResizeImagePolicy.fit,
  );
}

/// Keep the outgoing picture fully painted until the incoming image has
/// decoded. Fading the cached layers avoids re-blurring their blend each frame.
class BackdropPicture extends StatefulWidget {
  const BackdropPicture({
    super.key,
    required this.image,
    required this.blur,
    required this.blurKey,
    this.fallbacks = const [],
    this.loading = false,
  });

  final ImageProvider? image;
  final bool loading;
  final List<ImageProvider> fallbacks;
  final double blur;
  final Key blurKey;

  @override
  State<BackdropPicture> createState() => _BackdropPictureState();
}

class _BackdropPictureState extends State<BackdropPicture>
    with SingleTickerProviderStateMixin {
  ImageProvider? _visible, _previous;
  int _request = 0;
  late final _fade = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _previous != null) {
        setState(() => _previous = null);
      }
    });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_request == 0 && !widget.loading) _load();
  }

  @override
  void didUpdateWidget(BackdropPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading) {
      _request++;
      return;
    }
    // A replaced private file can have the very same path.
    if (oldWidget.loading ||
        oldWidget.image != widget.image ||
        (widget.image is FileImage &&
            !identical(widget.image, oldWidget.image))) {
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    ImageProvider? ready;
    for (final provider in [?widget.image, ...widget.fallbacks]) {
      var failed = false;
      await precacheImage(provider, context, onError: (_, _) => failed = true);
      if (!mounted || request != _request) return;
      if (!failed) {
        ready = provider;
        break;
      }
    }
    if (!mounted || request != _request || identical(ready, _visible)) return;
    final duration = _visible == null
        ? Duration.zero
        : motionTime(context, 300);
    setState(() {
      if (_fade.value >= .5 || _previous == null) _previous = _visible;
      _visible = ready;
      if (duration == Duration.zero) _previous = null;
    });
    _fade.duration = duration;
    _fade.forward(from: 0);
  }

  Widget _layer(ImageProvider? source) {
    Widget photo = source == null
        ? ColoredBox(color: palette(context).paper)
        : Image(
            key: ObjectKey(source),
            image: source,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
            excludeFromSemantics: true,
            errorBuilder: (context, _, _) =>
                ColoredBox(color: palette(context).paper),
          );
    if (widget.blur > .1) {
      photo = ClipRect(
        child: ImageFiltered(
          key: widget.blurKey,
          imageFilter: ImageFilter.blur(
            sigmaX: widget.blur,
            sigmaY: widget.blur,
            tileMode: TileMode.clamp,
          ),
          child: photo,
        ),
      );
    }
    return RepaintBoundary(child: photo);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (_previous case final old?) _layer(old),
      FadeTransition(
        opacity: _fade.drive(CurveTween(curve: stateEase)),
        child: _layer(_visible),
      ),
    ],
  );

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }
}
