part of 'design.dart';

class GlassRefresh extends StatelessWidget {
  const GlassRefresh({super.key, required this.onRefresh});
  final Future<void> Function() onRefresh;
  @override
  Widget build(BuildContext context) => CupertinoSliverRefreshControl(
    onRefresh: onRefresh,
    builder: (context, mode, pull, trigger, extent) => Center(
      child: Opacity(
        opacity: (pull / extent).clamp(0.0, 1.0),
        child: const GlassActivity(),
      ),
    ),
  );
}

class GlassActivity extends StatefulWidget {
  const GlassActivity({super.key});
  @override
  State<GlassActivity> createState() => _GlassActivityState();
}

class _GlassActivityState extends State<GlassActivity>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (quiet(context)) {
      motion.stop();
    } else if (!motion.isAnimating) {
      motion.repeat();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '载入中',
    child: RotationTransition(
      turns: motion,
      child: SizedBox.square(
        dimension: 22,
        child: CustomPaint(painter: _ActivityPaint(palette(context).muted)),
      ),
    ),
  );
}

class _ActivityPaint extends CustomPainter {
  const _ActivityPaint(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(3);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .18);
    canvas.drawOval(bounds, paint);
    canvas.drawArc(bounds, -1.57, 3.9, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_ActivityPaint oldDelegate) => color != oldDelegate.color;
}

class GlassInput extends StatefulWidget {
  const GlassInput({
    super.key,
    this.controller,
    this.focusNode,
    this.initialValue,
    this.placeholder,
    this.prefix,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.decoration,
    this.padding = const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
    this.textAlign = TextAlign.start,
  });
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initialValue, placeholder;
  final Widget? prefix, suffix;
  final ValueChanged<String>? onChanged, onSubmitted;
  final TextInputAction? textInputAction;
  final bool enabled, readOnly, obscureText, enableSuggestions, autocorrect;
  final int minLines, maxLines;
  final BoxDecoration? decoration;
  final EdgeInsets padding;
  final TextAlign textAlign;
  @override
  State<GlassInput> createState() => _GlassInputState();
}

class _GlassInputState extends State<GlassInput> {
  late final ownFocus = FocusNode();
  FocusNode get focus => widget.focusNode ?? ownFocus;
  late final own = TextEditingController(text: widget.initialValue);
  TextEditingController get controller => widget.controller ?? own;
  @override
  void initState() {
    super.initState();
    focus.canRequestFocus = widget.enabled;
  }

  @override
  void didUpdateWidget(GlassInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled || oldWidget.focusNode != widget.focusNode) {
      focus.canRequestFocus = widget.enabled;
    }
  }

  @override
  void dispose() {
    ownFocus.dispose();
    own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context), style = type(16, color: colors.ink);
    return ListenableBuilder(
      listenable: focus,
      builder: (context, _) => AnimatedContainer(
        constraints: const BoxConstraints(minHeight: 44),
        duration: motionTime(context),
        curve: stateEase,
        decoration: widget.decoration?.copyWith(
          border: Border.all(
            color: focus.hasFocus
                ? colors.accent
                : colors.line.withValues(alpha: .7),
          ),
        ),
        child: Row(
          children: [
            ?widget.prefix,
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.text,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: widget.enabled ? focus.requestFocus : null,
                  child: Padding(
                    padding: widget.padding,
                    child: Stack(
                      alignment: widget.maxLines > 1
                          ? AlignmentDirectional.topStart
                          : AlignmentDirectional.centerStart,
                      children: [
                        if (widget.placeholder != null)
                          ValueListenableBuilder(
                            valueListenable: controller,
                            builder: (context, value, _) => IgnorePointer(
                              child: ExcludeSemantics(
                                child: AnimatedOpacity(
                                  opacity: value.text.isEmpty ? 1 : 0,
                                  duration: motionTime(context, 140),
                                  child: Text(
                                    widget.placeholder!,
                                    maxLines: widget.maxLines,
                                    textAlign: widget.textAlign,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(16, color: colors.muted),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Semantics(
                          label: widget.placeholder,
                          child: IgnorePointer(
                            ignoring: !widget.enabled,
                            child: EditableText(
                              controller: controller,
                              focusNode: focus,
                              style: style,
                              cursorColor: colors.accent,
                              backgroundCursorColor: colors.muted,
                              selectionColor: colors.accent.withValues(
                                alpha: .24,
                              ),
                              selectionControls:
                                  cupertinoTextSelectionHandleControls,
                              contextMenuBuilder: (context, editable) =>
                                  CupertinoAdaptiveTextSelectionToolbar.editableText(
                                    editableTextState: editable,
                                  ),
                              textAlign: widget.textAlign,
                              minLines: widget.minLines,
                              maxLines: widget.maxLines,
                              autocorrect: widget.autocorrect,
                              enableSuggestions: widget.enableSuggestions,
                              obscureText: widget.obscureText,
                              readOnly: !widget.enabled || widget.readOnly,
                              keyboardType: widget.maxLines > 1
                                  ? TextInputType.multiline
                                  : TextInputType.text,
                              textInputAction:
                                  widget.textInputAction ??
                                  (widget.maxLines > 1
                                      ? TextInputAction.newline
                                      : TextInputAction.done),
                              onChanged: widget.onChanged,
                              onSubmitted: widget.onSubmitted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ?widget.suffix,
          ],
        ),
      ),
    );
  }
}

class GlassPage extends StatelessWidget {
  const GlassPage({
    super.key,
    required this.child,
    required this.color,
    this.embedded = false,
    this.allowBackground = true,
  });
  final Widget child;
  final Color color;
  final bool embedded;
  final bool allowBackground;
  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    final colors = palette(context);
    final look = allowBackground ? AppearanceScope.of(context) : null;
    final wallpaper = look?.activeAppBackground;
    final blur = look?.appBackgroundBlur ?? 0.0;
    final captionOffset = BrandInCaption.of(context) ? windowCaptionHeight : 0.0;
    final body = Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: child,
      ),
    );
    if (wallpaper != null && !colors.high) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: AppWallpaperBackdrop(
                image: wallpaper,
                blur: blur,
                colors: colors,
                captionOffset: captionOffset,
              ),
            ),
          ),
          body,
        ],
      );
    }
    return AnimatedContainer(
      duration: motionTime(context, 260),
      decoration: BoxDecoration(color: color, gradient: colors.background),
      child: body,
    );
  }
}

/// Seamless cached wallpaper layer shared by the Windows titlebar, main
/// workspace, and pushed pages. Shifting by [captionOffset] below the titlebar
/// keeps the wallpaper unbroken from the very top edge of the window.
class AppWallpaperBackdrop extends StatelessWidget {
  const AppWallpaperBackdrop({
    super.key,
    required this.image,
    required this.blur,
    required this.colors,
    this.captionOffset = 0,
  });
  final ImageProvider image;
  final double blur;
  final StudioPalette colors;
  final double captionOffset;

  @override
  Widget build(BuildContext context) {
    final dark = colors.dark;
    final veil = colors.paper;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth;
          final h = bounds.maxHeight;
          if (w <= 0 || h <= 0) return ColoredBox(color: veil);
          final fullH = h + captionOffset;
          Widget picture = softSwap(
            context,
            millis: 360,
            expand: true,
            child: Image(
              key: ValueKey(image),
              image: image,
              fit: BoxFit.cover,
              width: w,
              height: fullH,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => DecoratedBox(
                decoration: BoxDecoration(
                  color: veil,
                  gradient: colors.background,
                ),
              ),
            ),
          );
          if (blur > .1) {
            picture = ClipRect(
              child: ImageFiltered(
                key: const ValueKey('app-background-blur'),
                imageFilter: ImageFilter.blur(
                  sigmaX: blur,
                  sigmaY: blur,
                  tileMode: TileMode.clamp,
                ),
                child: picture,
              ),
            );
          }
          final content = SizedBox(
            width: w,
            height: fullH,
            child: Stack(
              key: const ValueKey('app-background-layer'),
              fit: StackFit.expand,
              children: [
                ColoredBox(color: veil),
                picture,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(veil, colors.accent, dark ? .06 : .03)!
                            .withValues(alpha: dark ? .50 : .56),
                        veil.withValues(alpha: dark ? .60 : .64),
                        Color.lerp(veil, colors.accent, dark ? .09 : .05)!
                            .withValues(alpha: dark ? .56 : .60),
                      ],
                      stops: const [0, .52, 1],
                    ),
                  ),
                ),
              ],
            ),
          );
          if (captionOffset <= 0) return content;
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minWidth: w,
              maxWidth: w,
              minHeight: fullH,
              maxHeight: fullH,
              child: Transform.translate(
                offset: Offset(0, -captionOffset),
                child: content,
              ),
            ),
          );
        },
      ),
    );
  }
}
