import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'design.dart';

class SearchControl extends StatefulWidget {
  const SearchControl({
    super.key,
    required this.id,
    required this.hint,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.openSignal = 0,
    this.compact = false,
    this.collapsedLabel,
  });
  final String id, hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged, onSubmitted;
  final int openSignal;
  final bool compact;
  final String? collapsedLabel;
  @override
  State<SearchControl> createState() => _SearchControlState();
}

class _SearchControlState extends State<SearchControl>
    with SingleTickerProviderStateMixin {
  late final spring = AnimationController.unbounded(vsync: this);
  late final own = TextEditingController();
  final focus = FocusNode(), trigger = FocusNode();
  TextEditingController get input => widget.controller ?? own;
  bool open = false;
  @override
  void initState() {
    super.initState();
    if (widget.openSignal > 0 || input.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toggle(true);
      });
    }
  }

  @override
  void didUpdateWidget(SearchControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openSignal > 0 && widget.openSignal != oldWidget.openSignal) {
      toggle(true);
    }
  }

  void toggle(bool next) {
    if (!next) {
      focus.unfocus();
      if (input.text.isNotEmpty) {
        input.clear();
        widget.onChanged?.call('');
      }
    }
    setState(() => open = next);
    if (quiet(context)) {
      spring.value = next ? 1 : 0;
    } else {
      spring.animateWith(
        SpringSimulation(
          SpringDescription.withDurationAndBounce(
            duration: const Duration(milliseconds: 330),
            bounce: next ? .16 : .04,
          ),
          spring.value,
          next ? 1 : 0,
          spring.velocity,
          snapToEnd: true,
        ),
      );
    }
    if (next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && open) focus.requestFocus();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !open) trigger.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    spring.dispose();
    focus.dispose();
    trigger.dispose();
    own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return LayoutBuilder(
      builder: (context, space) {
        final width = math.min(space.maxWidth, 420.0);
        final edge = math.min(widget.compact ? 28.0 : 44.0, width);
        return Align(
          alignment: Alignment.centerLeft,
          child: AnimatedBuilder(
            animation: spring,
            builder: (context, _) {
              final progress = spring.value.clamp(0.0, 1.0);
              final overshoot = (spring.value - 1).clamp(0.0, .16);
              final field = Transform.scale(
                alignment: Alignment.centerLeft,
                scaleY: 1 + overshoot * .38,
                child: Container(
                  width: edge + (width - edge) * progress,
                  height: edge,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      colors.fill.withValues(alpha: .46),
                      colors.surface.withValues(alpha: .92),
                      progress,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Color.lerp(
                        colors.line,
                        colors.lyricInk,
                        progress * .22,
                      )!.withValues(alpha: .67),
                    ),
                  ),
                  child: Stack(
                    children: [
                      if (open || progress > .001)
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: math.max(width - 2, 0),
                          child: IgnorePointer(
                            ignoring: !open,
                            child: ExcludeSemantics(
                              excluding: !open,
                              child: Opacity(
                                opacity: progress,
                                child: Focus(
                                  onKeyEvent: (_, event) {
                                    if (event is KeyDownEvent &&
                                        event.logicalKey ==
                                            LogicalKeyboardKey.escape) {
                                      toggle(false);
                                      return KeyEventResult.handled;
                                    }
                                    return KeyEventResult.ignored;
                                  },
                                  child: GlassInput(
                                    key: ValueKey(widget.id),
                                    controller: input,
                                    focusNode: focus,
                                    enabled: open,
                                    placeholder: widget.hint,
                                    onChanged: widget.onChanged,
                                    onSubmitted: widget.onSubmitted,
                                    textInputAction: TextInputAction.search,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 8,
                                    ),
                                    prefix: Padding(
                                      padding: const EdgeInsets.only(left: 13),
                                      child: Icon(
                                        CupertinoIcons.search,
                                        size: 18,
                                        color: colors.accent,
                                      ),
                                    ),
                                    suffix: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: 4,
                                      children: [
                                        if (widget.onSubmitted != null)
                                          ValueListenableBuilder(
                                            valueListenable: input,
                                            builder: (context, value, _) =>
                                                value.text.trim().isEmpty
                                                ? const SizedBox.shrink()
                                                : RoundTool(
                                                    label: '提交搜索',
                                                    icon: CupertinoIcons
                                                        .arrow_right,
                                                    size: 32,
                                                    iconSize: 16,
                                                    onTap: () =>
                                                        widget.onSubmitted!(
                                                          input.text,
                                                        ),
                                                  ),
                                          ),
                                        RoundTool(
                                          key: ValueKey('${widget.id}-close'),
                                          label: '收起搜索',
                                          icon: CupertinoIcons.xmark,
                                          size: 32,
                                          iconSize: 13,
                                          onTap: () => toggle(false),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!open)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: RoundTool(
                            focusNode: trigger,
                            key: ValueKey('${widget.id}-open'),
                            label: widget.hint,
                            icon: CupertinoIcons.search,
                            color: colors.accent,
                            size: math.max(0, edge - 2),
                            iconSize: widget.compact ? 14.5 : 19,
                            onTap: () => toggle(true),
                          ),
                        ),
                    ],
                  ),
                ),
              );
              if (widget.collapsedLabel == null) return field;
              return Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: (1 - progress) * 8),
                      child: ExcludeSemantics(
                        excluding: open,
                        child: Opacity(
                          opacity: 1 - progress,
                          child: Text(
                            widget.collapsedLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: type(
                              12,
                              weight: FontWeight.w600,
                              color: colors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  field,
                ],
              );
            },
          ),
        );
      },
    );
  }
}
