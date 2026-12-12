part of 'sheets.dart';

class _DesktopPlayerSheet extends StatelessWidget {
  const _DesktopPlayerSheet({
    required this.idle,
    required this.resizing,
    this.chromeOpacity = 1.0,
    required this.cover,
    required this.title,
    required this.artist,
    required this.header,
    required this.tools,
    required this.score,
    required this.progress,
    required this.transport,
    this.toolsWidth = 138.0,
    this.resize,
  });
  final bool idle, resizing;
  final double chromeOpacity;
  final Widget cover, title, artist, header, tools, score, progress, transport;
  final double toolsWidth;
  final Widget? resize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final size = area.biggest, width = size.width, height = size.height;
      final spread = width >= 650 && height >= 408;
      final margin = spread ? 28.0 : 18.0;
      final headerHeight = height < 330 ? 64.0 : 75.0;
      final railHeight = 112 + MediaQuery.textScalerOf(context).scale(14);
      final scaler = MediaQuery.textScalerOf(context);
      final titleHeight = scaler.scale(22) * 1.25;
      final bylineHeight = math.max(
        scaler.scale(13) * 1.25 + 8,
        idle ? 28.0 : 44.0,
      );
      final metaHeight = titleHeight + bylineHeight;
      final column = spread
          ? (width * .37).clamp(210.0, 355.0)
          : width - 2 * margin;
      final edge = spread
          ? math.max(
              60.0,
              math.min(
                column / 1.24,
                height -
                    (idle ? 50 : headerHeight + railHeight + 12) -
                    metaHeight,
              ),
            )
          : (idle ? 78.0 : 58.0);
      final recordTop = spread
          ? (idle
                ? (height - edge - metaHeight - 15) / 2
                : headerHeight +
                      math.max(
                        0,
                        (height -
                                headerHeight -
                                railHeight -
                                12 -
                                metaHeight -
                                edge) /
                            2,
                      ))
          : idle
          ? 19.0
          : headerHeight;
      final art = Rect.fromLTWH(margin, recordTop, edge, edge);
      final metaLeft = spread ? margin : art.right + edge * .25 + 12;
      final metaTop = spread ? art.bottom + 10 : art.top;
      final metaRight = spread
          ? margin +
                math
                    .max(edge * 1.20, scaler.scale(82) + toolsWidth + 4)
                    .clamp(0, column)
          : width - margin;
      final bylineTop = metaTop + titleHeight;
      final actionWidth = math.min(
        toolsWidth,
        math.max(0.0, metaRight - metaLeft - 38),
      );
      final pageLeft = spread ? margin + column + 20 : margin;
      final readingTop = spread
          ? (idle ? 20.0 : headerHeight)
          : math.max(art.bottom, bylineTop + bylineHeight) + 6;
      final reading = Rect.fromLTRB(
        pageLeft,
        readingTop,
        width - margin,
        math.max(readingTop, height - (spread || idle ? 18 : railHeight)),
      );
      final rail = Rect.fromLTWH(
        margin,
        height - railHeight,
        column,
        railHeight - 2,
      );

      Widget cell(String name, Rect rect, Widget child) =>
          AnimatedPositioned.fromRect(
            key: ValueKey(name),
            rect: rect,
            duration: resizing ? Duration.zero : motionTime(context, 260),
            curve: stateEase,
            child: child,
          );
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
          cell('desk-art', art, RepaintBoundary(child: cover)),
          cell(
            'desk-title',
            Rect.fromLTRB(metaLeft, metaTop, metaRight, bylineTop),
            Align(alignment: Alignment.centerLeft, child: title),
          ),
          cell(
            'desk-byline',
            Rect.fromLTRB(
              metaLeft,
              bylineTop,
              math.max(metaLeft, metaRight - (idle ? 0 : actionWidth + 4)),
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
            GenieChromeRetract(
              key: const ValueKey('desk-tools-retract'),
              progress: chromeOpacity,
              away: const Offset(0, 10),
              child: show(
                FittedBox(
                  alignment: Alignment.centerRight,
                  fit: BoxFit.scaleDown,
                  child: tools,
                ),
                !idle,
              ),
            ),
          ),
          cell('desk-reading', reading, score),
          cell(
            'desk-header',
            Rect.fromLTWH(0, 0, width, headerHeight),
            GenieChromeRetract(
              key: const ValueKey('desk-header-retract'),
              progress: chromeOpacity,
              away: const Offset(0, -14),
              child: show(header, !idle, away: const Offset(0, -.2)),
            ),
          ),
          cell(
            'desk-rail',
            rail,
            GenieChromeRetract(
              key: const ValueKey('desk-rail-retract'),
              progress: chromeOpacity,
              away: const Offset(0, 16),
              child: show(
                Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(child: progress),
                    transport,
                    const SizedBox(height: 6),
                  ],
                ),
                !idle,
              ),
            ),
          ),
          if (resize != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: GenieChromeRetract(
                progress: chromeOpacity,
                away: const Offset(-8, 8),
                child: show(resize!, !idle),
              ),
            ),
        ],
      );
    },
  );
}
