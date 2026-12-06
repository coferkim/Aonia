import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/lyrics.dart';
import 'cover_swipe.dart';
import 'design.dart';
import 'lyric_view.dart';
import 'record_sleeve.dart';

enum _Composition { caption, sleeve, ribbon, spread }

class _FloatingFrame {
  _FloatingFrame(Size size, TextScaler scale, bool chrome, bool idle) {
    final width = size.width, height = size.height;
    final ribbon =
        width >= 390 &&
        width / height >= 1.95 &&
        height < 300 &&
        width >= scale.scale(290);
    final spread =
        !ribbon && width >= 525 && height >= 235 && width >= scale.scale(330);
    final caption = !ribbon && !spread && (height < 275 || width < 360);
    mode = ribbon
        ? _Composition.ribbon
        : spread
        ? _Composition.spread
        : caption
        ? _Composition.caption
        : _Composition.sleeve;
    final margin = ribbon
        ? (width * .038).clamp(16.0, 29.0)
        : spread
        ? (width * .055).clamp(26.0, 50.0)
        : (width * .075).clamp(19.0, 38.0);
    final top = chrome && !idle
        ? (spread ? 40.0 : 34.0)
        : (spread ? 24.0 : 15.0);
    final foot = chrome && !idle ? 62.0 : 16.0;
    final space = math.max(8.0, height - top - foot);
    transport = Rect.fromCenter(
      center: Offset(
        spread
            ? margin + (width * .34).clamp(162.0, 340.0) / 2
            : ribbon
            ? width * .67
            : width / 2,
        height - 34,
      ),
      width: 162,
      height: 46,
    );
    if (ribbon) {
      final edge = math.min(space, (height * .64).clamp(62.0, 144.0));
      final left = margin + edge + (width * .042).clamp(17, 32);
      final copyHeight = math.min(space, scale.scale(98));
      final start = top + (space - copyHeight) / 2;
      cover = Rect.fromLTWH(margin, top + (space - edge) / 2, edge, edge);
      final metaHeight = math.min(copyHeight * .35, scale.scale(25));
      metaBox = Rect.fromLTRB(left, start, width - margin, start + metaHeight);
      lyrics = Rect.fromLTRB(
        left,
        metaBox.bottom + 5,
        width - margin,
        start + copyHeight,
      );
      return;
    }
    if (caption) {
      final edge = (space * .49).clamp(20.0, 72.0);
      final lyricHeight = math.min(space * .40, scale.scale(62));
      final origin = top + math.max(0, (space - edge - 12 - lyricHeight) / 2);
      cover = Rect.fromLTWH(margin, origin, edge, edge);
      metaBox = Rect.fromLTRB(
        cover.right + 14,
        origin + edge * .12,
        width - margin,
        cover.bottom - edge * .12,
      );
      lyrics = Rect.fromLTWH(
        margin,
        cover.bottom + 12,
        width - margin * 2,
        lyricHeight,
      );
      return;
    }
    final left = spread
        ? (width * .34).clamp(162.0, 340.0)
        : width - margin * 2;
    final titleH = math.min(space * .22, scale.scale(spread ? 31 : 23));
    final bylineH = spread ? math.min(space * .14, scale.scale(23)) : 0.0;
    final meta = titleH + bylineH;
    final lyricH = spread ? 0.0 : math.min(space * .36, scale.scale(60));
    final gap = spread ? 13.0 : 9.0;
    final edge = math.max(
      1.0,
      math.min(
        math.min(left * .81, spread ? 262.0 : 174.0),
        space - meta - lyricH - gap * (spread ? 1 : 2),
      ),
    );
    final columnHeight = edge + meta + lyricH + gap * (spread ? 1 : 2);
    final coverLeft = spread
        ? margin + (left - edge * 1.19) / 2
        : (width - edge * 1.19) / 2;
    cover = Rect.fromLTWH(
      coverLeft,
      top + math.max(0, (space - columnHeight) / 2),
      edge,
      edge,
    );
    metaBox = Rect.fromLTWH(
      spread ? coverLeft : margin,
      cover.bottom + gap,
      spread ? left - (coverLeft - margin) : left,
      meta,
    );
    lyrics = spread
        ? Rect.fromLTRB(
            margin + left + (width * .026).clamp(16, 35),
            top,
            width - margin,
            height - (chrome && !idle ? 30 : 22),
          )
        : Rect.fromLTWH(margin, metaBox.bottom + gap, left, lyricH);
  }
  late final _Composition mode;
  late final Rect cover, metaBox, lyrics, transport;
}

class FloatingLayout extends StatelessWidget {
  const FloatingLayout({
    super.key,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.cover,
    required this.lines,
    required this.active,
    this.loaded = true,
    this.playing = false,
    this.position = Duration.zero,
    this.onSeek,
    this.previous,
    this.next,
    this.chrome = true,
    this.idle = false,
    this.nativeMoving = false,
    this.controls,
  });
  final String trackId, title, artist;
  final Widget cover;
  final List<LyricLine> lines;
  final int active;
  final bool chrome, loaded, idle, playing, nativeMoving;
  final Duration position;
  final Widget Function(Rect transport)? controls;
  final ValueChanged<int>? onSeek;
  final VoidCallback? previous, next;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final frame = _FloatingFrame(
        box.biggest,
        MediaQuery.textScalerOf(context),
        chrome,
        idle,
      );
      final wide = frame.mode == _Composition.spread,
          caption = frame.mode == _Composition.caption,
          ribbon = frame.mode == _Composition.ribbon;
      final twoLines =
          frame.mode == _Composition.sleeve &&
          lines.length > 1 &&
          frame.lyrics.height >= MediaQuery.textScalerOf(context).scale(46);
      Widget cell(String id, Rect rect, Widget child) =>
          AnimatedPositioned.fromRect(
            key: ValueKey(id),
            rect: rect,
            duration: nativeMoving ? Duration.zero : motionTime(context, 260),
            curve: stateEase,
            child: child,
          );
      final colors = palette(context);
      final display = active >= 0 && active < lines.length ? active : 0;
      final current = lines.isEmpty
          ? (loaded ? '暂无歌词' : '')
          : lines[display].text;
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          cell(
            'float-cover-cell',
            frame.cover,
            CoverSwipe(
              trackId: trackId,
              previous: _remote(previous),
              next: _remote(next),
              child: RecordSleeve(
                key: ValueKey(trackId),
                coverKey: const ValueKey('floating-cover'),
                cover: cover,
                playing: playing,
                position: position,
                vinyl: !caption && !ribbon,
              ),
            ),
          ),
          cell(
            'float-meta-cell',
            frame.metaBox,
            ribbon
                ? Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            15,
                            color: colors.ink,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (artist.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(13, color: colors.muted),
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    children: [
                      Expanded(
                        flex: wide || caption ? 6 : 1,
                        child: Align(
                          alignment: wide || caption
                              ? Alignment.centerLeft
                              : Alignment.center,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: wide || caption
                                ? TextAlign.start
                                : TextAlign.center,
                            style: type(
                              wide
                                  ? 23
                                  : caption
                                  ? 17
                                  : 16,
                              color: wide || caption
                                  ? colors.ink
                                  : colors.muted,
                              weight: wide ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (wide || caption)
                        Expanded(
                          flex: 4,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.start,
                              style: type(14, color: colors.muted),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          cell(
            'float-lyrics-cell',
            frame.lyrics,
            softSwap(
              context,
              expand: true,
              child: wide && lines.isNotEmpty
                  ? SyncedLyrics(
                      key: ValueKey('float-scroll-$trackId'),
                      lines: lines,
                      active: active,
                      density: LyricDensity.compact,
                      centered: true,
                      playing: playing && !nativeMoving,
                      onSeek: onSeek,
                    )
                  : Align(
                      key: const ValueKey('float-caption'),
                      alignment: Alignment.center,
                      child: softSwap(
                        context,
                        expand: true,
                        lift: true,
                        child: Padding(
                          key: ValueKey((trackId, display, current, twoLines)),
                          padding: EdgeInsets.symmetric(
                            horizontal: caption || ribbon ? 0 : 5,
                          ),
                          child: Column(
                            crossAxisAlignment: caption || ribbon
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            mainAxisAlignment: ribbon
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              Flexible(
                                flex: twoLines ? 5 : 1,
                                child: Text(
                                  current,
                                  textAlign: caption || ribbon
                                      ? TextAlign.start
                                      : TextAlign.center,
                                  maxLines: twoLines ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(
                                    ribbon
                                        ? 25
                                        : caption
                                        ? 21
                                        : 20,
                                    color: colors.lyricInk,
                                    height: 1.23,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (twoLines) ...[
                                const SizedBox(height: 4),
                                Flexible(
                                  flex: 4,
                                  child: Text(
                                    display + 1 < lines.length
                                        ? lines[display + 1].text
                                        : '',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(
                                      13,
                                      color: colors.muted,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          if (controls != null)
            Positioned.fill(child: controls!(frame.transport)),
        ],
      );
    },
  );
}

Future<void>? Function()? _remote(VoidCallback? send) => send == null
    ? null
    : () {
        send();
        return null;
      };
