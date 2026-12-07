part of 'sheets.dart';

class _DesktopPlayerSheet extends StatelessWidget {
  const _DesktopPlayerSheet({
    required this.idle,
    required this.resizing,
    required this.cover,
    required this.title,
    required this.artist,
    required this.header,
    required this.tools,
    required this.score,
    required this.player,
    this.toolsWidth = 138.0,
    this.resize,
  });
  final bool idle, resizing;
  final Widget cover, title, artist, header, tools, score, player;
  final double toolsWidth;
  final Widget? resize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final width = area.maxWidth;
      final spread = width >= 650 && area.maxHeight >= 408;
      final margin = spread ? 28.0 : 18.0;
      Widget show(
        Widget child,
        bool visible, {
        Offset away = const Offset(0, .13),
      }) => IgnorePointer(
        ignoring: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: ExcludeFocus(
            excluding: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : away,
              duration: motionTime(context, 260),
              curve: cleanEase,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: motionTime(context, 200),
                child: child,
              ),
            ),
          ),
        ),
      );
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, content) {
                    final height = content.maxHeight;
                    final headerHeight = area.maxHeight < 330 ? 64.0 : 75.0;
                    final scaler = MediaQuery.textScalerOf(context);
                    final titleHeight = scaler.scale(22) * 1.25;
                    final bylineHeight = math.max(
                      scaler.scale(13) * 1.25 + 8,
                      idle ? 28.0 : 44.0,
                    );
                    final metaHeight = titleHeight + bylineHeight;
                    final column = (width * .37).clamp(210.0, 355.0);
                    final restTop = idle ? 19.0 : headerHeight;
                    final artSpace = height - restTop - metaHeight - 20;
                    final edge = spread
                        ? math.min(column / 1.24, math.max(1.0, artSpace))
                        : idle
                        ? 78.0
                        : 58.0;
                    final artTop = spread
                        ? restTop + math.max(0.0, (artSpace - edge) / 2)
                        : restTop;
                    final art = Rect.fromLTWH(margin, artTop, edge, edge);
                    final metaLeft = spread
                        ? margin
                        : art.right + edge * .25 + 12;
                    final metaTop = spread ? art.bottom + 10 : art.top;
                    final metaRight = spread ? margin + column : width - margin;
                    final bylineTop = metaTop + titleHeight;
                    final actionWidth = math.min(
                      toolsWidth,
                      math.max(0.0, metaRight - metaLeft - 38),
                    );
                    final readingTop = spread
                        ? restTop
                        : math.max(art.bottom, bylineTop + bylineHeight) + 6;
                    final reading = Rect.fromLTRB(
                      spread ? margin + column + 20 : margin,
                      readingTop,
                      width - margin,
                      math.max(readingTop, height - 8),
                    );
                    Widget cell(String name, Rect rect, Widget child) =>
                        AnimatedPositioned.fromRect(
                          key: ValueKey(name),
                          rect: rect,
                          duration: resizing
                              ? Duration.zero
                              : motionTime(context, 260),
                          curve: stateEase,
                          child: child,
                        );

                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        cell('desk-art', art, RepaintBoundary(child: cover)),
                        cell(
                          'desk-title',
                          Rect.fromLTRB(
                            metaLeft,
                            metaTop,
                            metaRight,
                            bylineTop,
                          ),
                          Align(alignment: Alignment.centerLeft, child: title),
                        ),
                        cell(
                          'desk-byline',
                          Rect.fromLTRB(
                            metaLeft,
                            bylineTop,
                            math.max(
                              metaLeft,
                              metaRight - (idle ? 0 : actionWidth + 4),
                            ),
                            bylineTop + bylineHeight,
                          ),
                          Align(alignment: Alignment.centerLeft, child: artist),
                        ),
                        cell(
                          'desk-tools',
                          Rect.fromLTWH(
                            metaRight - actionWidth,
                            bylineTop + (bylineHeight - 44) / 2,
                            actionWidth,
                            44,
                          ),
                          show(
                            FittedBox(
                              alignment: Alignment.centerRight,
                              fit: BoxFit.scaleDown,
                              child: tools,
                            ),
                            !idle,
                          ),
                        ),
                        cell('desk-reading', reading, score),
                        cell(
                          'desk-header',
                          Rect.fromLTWH(0, 0, width, headerHeight),
                          show(header, !idle, away: const Offset(0, -.2)),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                key: const ValueKey('desk-rail'),
                padding: EdgeInsets.fromLTRB(
                  resize == null ? margin : 54,
                  0,
                  resize == null ? margin : 54,
                  14,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: SizedBox(width: double.infinity, child: player),
                  ),
                ),
              ),
            ],
          ),
          if (resize != null)
            Positioned(left: 8, bottom: 8, child: show(resize!, !idle)),
        ],
      );
    },
  );
}
