import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'liquid_surface.dart';
import 'water_scene.dart';

Rect anchorRect(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

Future<T?> glassPopover<T>(
  BuildContext context,
  Rect anchor, {
  required String title,
  required WidgetBuilder builder,
  double width = 286,
  double maxHeight = 450,
  bool compact = false,
  bool showTitle = true,
  bool scrollContent = true,
}) {
  final navigator = Navigator.of(context),
      sourceScene = SceneScope.maybeOf(context),
      overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final rect = overlay.globalToLocal(anchor.topLeft) & anchor.size;
  return navigator.push(
    RawDialogRoute<T>(
      barrierLabel: '关闭$title',
      barrierColor: const Color(0x2408101a),
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
      requestFocus: true,
      transitionDuration: motionTime(context, 185),
      transitionBuilder: (_, animation, secondary, child) => child,
      pageBuilder: (context, animation, secondary) => LayoutBuilder(
        builder: (context, constraints) {
          final safe = MediaQuery.paddingOf(context),
              keyboard = MediaQuery.viewInsetsOf(context).bottom;
          final usableWidth = constraints.maxWidth - safe.horizontal - 20;
          final topLimit = safe.top + 10;
          final bottomLimit =
              constraints.maxHeight - safe.bottom - keyboard - 10;
          if (usableWidth <= 0 || bottomLimit <= topLimit) {
            return const SizedBox.shrink();
          }
          final panelWidth = math.min(width, usableWidth);
          final left = (rect.center.dx - panelWidth / 2).clamp(
            safe.left + 10,
            safe.left + 10 + (usableWidth - panelWidth),
          );
          final above = rect.top - topLimit > bottomLimit - rect.bottom;
          final edge = (above ? rect.top - 8 : rect.bottom + 8).clamp(
            topLimit,
            bottomLimit,
          );
          // In landscape or above a keyboard, the trigger may straddle nearly
          // all remaining space. Allow overlap to keep the menu usable.
          final room = above ? edge - topLimit : bottomLimit - edge;
          final overlap = room < math.min(150, maxHeight);
          final panelHeight = math.min(
            maxHeight,
            overlap ? bottomLimit - topLimit : room,
          );
          final padding = EdgeInsets.all(compact ? 8 : 12);
          final colors = palette(context);
          final contents = builder(context);
          return Stack(
            children: [
              Positioned(
                left: left,
                width: panelWidth,
                top: above ? null : (overlap ? topLimit : edge),
                bottom: above
                    ? constraints.maxHeight - (overlap ? bottomLimit : edge)
                    : null,
                child: _PopoverTransition(
                  animation: animation,
                  alignment: Alignment(
                    ((rect.center.dx - left) / panelWidth * 2 - 1).clamp(-1, 1),
                    above ? 1 : -1,
                  ),
                  child: LiquidSurface(
                    key: const ValueKey('glass-popover-card'),
                    radius: compact ? 22 : 26,
                    scene: sourceScene,
                    diffusion: 28,
                    density: colors.dark ? .64 : .68,
                    elevation: 1.15,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: panelHeight),
                      child: Focus(
                        autofocus: true,
                        skipTraversal: true,
                        onKeyEvent: _navigateMenu,
                        child: !scrollContent
                            ? Padding(padding: padding, child: contents)
                            : SingleChildScrollView(
                                padding: padding,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (showTitle)
                                      Padding(
                                        padding: EdgeInsets.fromLTRB(
                                          10,
                                          5,
                                          10,
                                          compact ? 6 : 10,
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            border: Border(
                                              bottom: BorderSide(
                                                color: colors.rule,
                                                width: .75,
                                              ),
                                            ),
                                          ),
                                          child: Padding(
                                            padding: EdgeInsets.only(
                                              bottom: compact ? 8 : 10,
                                            ),
                                            child: Semantics(
                                              header: true,
                                              child: Text(
                                                title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: type(
                                                  compact ? 13 : 14,
                                                  weight: FontWeight.w700,
                                                  color: colors.ink,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    contents,
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

KeyEventResult _navigateMenu(FocusNode node, KeyEvent event) {
  final focused = FocusManager.instance.primaryFocus;
  if (focused == null ||
      event is KeyUpEvent ||
      focused.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
    return KeyEventResult.ignored;
  }
  if (const SingleActivator(LogicalKeyboardKey.arrowDown)
      .accepts(event, HardwareKeyboard.instance)) {
    focused.nextFocus();
  } else if (const SingleActivator(LogicalKeyboardKey.arrowUp)
      .accepts(event, HardwareKeyboard.instance)) {
    focused.previousFocus();
  } else {
    return KeyEventResult.ignored;
  }
  return KeyEventResult.handled;
}

class _PopoverTransition extends StatefulWidget {
  const _PopoverTransition({
    required this.animation,
    required this.alignment,
    required this.child,
  });
  final Animation<double> animation;
  final Alignment alignment;
  final Widget child;

  @override
  State<_PopoverTransition> createState() => _PopoverTransitionState();
}

class _PopoverTransitionState extends State<_PopoverTransition> {
  // Keep the same curve across a mid-flight reversal, even during a fast
  // click-away. A completed menu starts closing immediately on the way back.
  late final _presence = CurvedAnimation(
    parent: widget.animation,
    curve: cleanEase,
    reverseCurve: Curves.easeInQuad,
  );

  @override
  void dispose() {
    _presence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _presence,
    child: ScaleTransition(
      alignment: widget.alignment,
      scale: Tween(
        begin: quiet(context) ? 1.0 : .94,
        end: 1.0,
      ).animate(_presence),
      child: widget.child,
    ),
  );
}

class MenuLine extends StatelessWidget {
  const MenuLine(
    this.label,
    this.icon,
    this.tap, {
    super.key,
    this.selected = false,
    this.destructive = false,
    this.trailing,
    this.subtitle,
    this.leading,
    this.compact = false,
    this.focusNode,
  });
  final String label;
  final String? trailing, subtitle;
  final IconData icon;
  final Widget? leading;
  final VoidCallback? tap;
  final FocusNode? focusNode;
  final bool selected, destructive, compact;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context),
        color = tap == null
            ? colors.muted
            : destructive
            ? colors.error
            : selected
            ? colors.lyricInk
            : colors.ink;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    final radius = compact ? 14.0 : 16.0;
    final semanticLabel = [
      label,
      if (hasSubtitle) subtitle!,
      ?trailing,
    ].join('，');
    return SpringTap(
      label: semanticLabel,
      focusNode: focusNode,
      onTap: tap,
      hint: false,
      radius: radius,
      selected: selected,
      child: AnimatedContainer(
        duration: motionTime(context, 145),
        curve: cleanEase,
        decoration: BoxDecoration(
          color: colors.accentWash.withValues(alpha: selected ? .88 : 0),
          borderRadius: BorderRadius.circular(radius),
        ),
        constraints: BoxConstraints(minHeight: compact ? 38 : 44),
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        child: Row(
          children: [
            leading ?? Icon(icon, size: compact ? 17 : 18, color: color),
            SizedBox(width: compact ? 11 : 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: hasSubtitle ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: type(
                      compact ? 14 : 15,
                      color: color,
                      weight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (hasSubtitle) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(
                        compact ? 12 : 13,
                        color: colors.muted,
                        weight: FontWeight.w400,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 3),
                child: Text(
                  trailing!,
                  style: mono(12, color: selected ? color : colors.muted),
                ),
              ),
            if (selected && leading == null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(CupertinoIcons.check_mark, size: 15, color: color),
              ),
          ],
        ),
      ),
    );
  }
}
