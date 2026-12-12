import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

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
      transitionDuration: motionTime(context, 220),
      transitionBuilder: (_, animation, secondary, child) => child,
      pageBuilder: (context, animation, secondary) => LayoutBuilder(
        builder: (context, constraints) {
          final safe = MediaQuery.paddingOf(context),
              keyboard = MediaQuery.viewInsetsOf(context).bottom;
          final panelWidth = math.min(
            width,
            constraints.maxWidth - safe.horizontal - 20,
          );
          final left = (rect.center.dx - panelWidth / 2).clamp(
            safe.left + 10,
            constraints.maxWidth - panelWidth - safe.right - 10,
          );
          final topLimit = safe.top + 10;
          final bottomLimit = math.max(
            topLimit,
            constraints.maxHeight - safe.bottom - keyboard - 10,
          );
          final above = rect.top - topLimit > bottomLimit - rect.bottom;
          final edge = (above ? rect.top - 6 : rect.bottom + 6).clamp(
            topLimit,
            bottomLimit,
          );
          final align = Alignment(
            ((rect.center.dx - left) / panelWidth * 2 - 1).clamp(-1, 1),
            above ? 1 : -1,
          );
          final curve = animation.drive(CurveTween(curve: cleanEase));
          return Stack(
            children: [
              Positioned(
                left: left,
                width: panelWidth,
                top: above ? null : edge,
                bottom: above ? constraints.maxHeight - edge : null,
                child: FadeTransition(
                  opacity: curve,
                  child: ScaleTransition(
                    alignment: align,
                    scale: Tween(begin: .76, end: 1.0).animate(curve),
                    child: LiquidSurface(
                      key: const ValueKey('glass-popover-card'),
                      radius: compact ? 22 : 26,
                      scene: sourceScene,
                      diffusion: 28,
                      density: palette(context).dark ? .60 : .64,
                      elevation: 1.15,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: math.min(
                            maxHeight,
                            math.max(
                              0,
                              above ? edge - topLimit : bottomLimit - edge,
                            ),
                          ),
                        ),
                        child: DefaultTextStyle.merge(
                          style: type(
                            compact ? 14 : 15,
                            color: palette(context).ink,
                            weight: FontWeight.w600,
                          ),
                          child: !scrollContent
                              ? Padding(
                                  padding: EdgeInsets.all(compact ? 8 : 12),
                                  child: builder(context),
                                )
                              : SingleChildScrollView(
                                  padding: EdgeInsets.all(compact ? 8 : 12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (showTitle)
                                        Padding(
                                          padding: compact
                                              ? const EdgeInsets.fromLTRB(
                                                  9,
                                                  4,
                                                  6,
                                                  5,
                                                )
                                              : const EdgeInsets.fromLTRB(
                                                  10,
                                                  5,
                                                  6,
                                                  8,
                                                ),
                                          child: Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: type(
                                              compact ? 13 : 14,
                                              weight: FontWeight.w700,
                                              color: palette(context).muted,
                                            ),
                                          ),
                                        ),
                                      builder(context),
                                    ],
                                  ),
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
  });
  final String label;
  final String? trailing, subtitle;
  final IconData icon;
  final Widget? leading;
  final VoidCallback? tap;
  final bool selected, destructive, compact;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context),
        color = destructive
            ? colors.error
            : selected
            ? colors.accent
            : colors.ink;
    final titleStyle = type(
      compact ? 14 : 15,
      color: color,
      weight: selected ? FontWeight.w700 : FontWeight.w600,
    );
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    final semanticLabel = [
      label,
      if (hasSubtitle) subtitle!,
      ?trailing,
    ].join('，');
    return SpringTap(
      label: semanticLabel,
      onTap: tap,
      hint: false,
      radius: compact ? 16 : 22,
      selected: selected,
      child: Padding(
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 9, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        child: Row(
          children: [
            leading ?? Icon(icon, size: compact ? 16 : 18, color: color),
            SizedBox(width: compact ? 10 : 12),
            Expanded(
              child: hasSubtitle
                  ? Text.rich(
                      TextSpan(
                        text: label,
                        style: titleStyle,
                        children: [
                          TextSpan(
                            text: '  ·  ${subtitle!}',
                            style: type(
                              compact ? 12 : 13,
                              color: selected
                                  ? color.withValues(alpha: .76)
                                  : colors.muted,
                              weight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                  : Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
            ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(trailing!, style: type(12, color: colors.muted)),
              ),
            if (selected)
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
