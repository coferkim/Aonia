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
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.focusNode != widget.focusNode) {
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
  });
  final Widget child;
  final Color color;
  final bool embedded;
  @override
  Widget build(BuildContext context) => embedded
      ? child
      : AnimatedContainer(
          duration: motionTime(context, 260),
          decoration: BoxDecoration(
            color: color,
            gradient: palette(context).background,
          ),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: MediaQuery.removeViewInsets(
              context: context,
              removeBottom: true,
              child: child,
            ),
          ),
        );
}
