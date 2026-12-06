import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/lyrics.dart';
import 'cover_swipe.dart';
import 'design.dart';
import 'lyric_view.dart';
import 'record_sleeve.dart';

enum _Composition { micro, caption, sleeve, ribbon, spread }

class _FloatingFrame {
  _FloatingFrame(Size size, TextScaler scale, bool chrome, bool idle) {
    final width = size.width, height = size.height;
    final micro = height < 148;
    final ribbon =
        !micro &&
        width >= 380 &&
        width / height >= 1.75 &&
        height < 275 &&
        width >= scale.scale(290);
    final spread =
        !micro &&
        !ribbon &&
        width >= 525 &&
        height >= 235 &&
        width >= scale.scale(330);
    final caption = !micro && !ribbon && !spread && (height < 275 || width < 360);
    mode = micro
        ? _Composition.micro
        : ribbon
        ? _Composition.ribbon
        : spread
        ? _Composition.spread
        : caption
        ? _Composition.caption
        : _Composition.sleeve;

    if (micro) {
      final margin = (width * .058).clamp(16.0, 26.0);
      final padY = (height * .12).clamp(10.0, 18.0);
      final space = math.max(20.0, height - padY * 2);
      final edge = math.min(space, (height * .66).clamp(44.0, 84.0));
      final coverGap = (width * .050).clamp(14.0, 24.0);
      final left = margin + edge + coverGap;
      final right = math.max(left + 16.0, width - math.max(margin, 22.0));
      cover = Rect.fromLTWH(margin, padY + (space - edge) / 2, edge, edge);
      final metaH = math.min(space * .36, scale.scale(20.0));
      final songGap = (space * .14).clamp(7.0, 12.0);
      final lyricH = math.max(
        14.0,
        math.min(space - metaH - songGap, scale.scale(32.0)),
      );
      final blockH = metaH + songGap + lyricH;
      final start = padY + math.max(0.0, (space - blockH) / 2);
      metaBox = Rect.fromLTRB(left, start, right, start + metaH);
      lyrics = Rect.fromLTRB(left, metaBox.bottom + songGap, right, start + blockH);
      final centerX = width >= 340
          ? (left + right) / 2
          : width / 2;
      transport = Rect.fromCenter(
        center: Offset(centerX.clamp(78.0, math.max(78.0, width - 78.0)), height / 2),
        width: 144,
        height: 40,
      );
      return;
    }

    final margin = ribbon
        ? (width * .044).clamp(18.0, 30.0)
        : spread
        ? (width * .055).clamp(26.0, 48.0)
        : caption
        ? (width * .068).clamp(16.0, 28.0)
        : (width * .072).clamp(20.0, 36.0);
    final top = chrome && !idle
        ? (spread ? 40.0 : 32.0)
        : (spread ? 24.0 : 18.0);
    final foot = chrome && !idle
        ? (spread ? 64.0 : 56.0)
        : (spread ? 24.0 : 18.0);
    final space = math.max(16.0, height - top - foot);
    transport = Rect.fromCenter(
      center: Offset(
        spread
            ? margin + (width * .34).clamp(168.0, 336.0) / 2
            : ribbon
            ? width * .64
            : width / 2,
        height - 32,
      ),
      width: 162,
      height: 46,
    );

    if (ribbon) {
      final edge = math.min(space * .90, (height * .58).clamp(72.0, 134.0));
      final coverGap = (width * .048).clamp(20.0, 36.0);
      final left = margin + edge + coverGap;
      final right = math.max(left + 20.0, width - margin);
      cover = Rect.fromLTWH(margin, top + (space - edge) / 2, edge, edge);
      final metaH = math.min(space * .25, scale.scale(24.0));
      final songGap = (space * .13).clamp(13.0, 18.0);
      final lyricH = math.max(
        20.0,
        math.min(space - metaH - songGap, scale.scale(64.0)),
      );
      final copyHeight = metaH + songGap + lyricH;
      final start = top + math.max(0.0, (space - copyHeight) / 2);
      metaBox = Rect.fromLTRB(left, start, right, start + metaH);
      lyrics = Rect.fromLTRB(
        left,
        metaBox.bottom + songGap,
        right,
        start + copyHeight,
      );
      return;
    }

    if (caption) {
      final edge = (space * .44).clamp(32.0, 72.0);
      final rowGap = (space * .13).clamp(14.0, 20.0);
      final lyricHeight = math.max(
        18.0,
        math.min(space - edge - rowGap, scale.scale(60.0)),
      );
      final origin = top + math.max(0.0, (space - edge - rowGap - lyricHeight) / 2);
      cover = Rect.fromLTWH(margin, origin, edge, edge);
      metaBox = Rect.fromLTRB(
        cover.right + 16,
        origin + edge * .08,
        math.max(cover.right + 28, width - margin),
        cover.bottom - edge * .08,
      );
      lyrics = Rect.fromLTWH(
        margin,
        cover.bottom + rowGap,
        math.max(24.0, width - margin * 2),
        lyricHeight,
      );
      return;
    }

    final left = spread
        ? (width * .34).clamp(168.0, 336.0)
        : width - margin * 2;
    final titleH = math.min(space * .20, scale.scale(spread ? 30 : 23));
    final showSleeveByline = !spread && space >= 205;
    final bylineH = spread
        ? math.min(space * .13, scale.scale(22))
        : showSleeveByline
        ? math.min(space * .10, scale.scale(18))
        : 0.0;
    final meta = titleH + bylineH + (bylineH > 0 ? 3.0 : 0.0);
    final lyricH = spread ? 0.0 : math.min(space * .32, scale.scale(62));
    final gapCoverMeta = spread ? 18.0 : 14.0;
    final gapMetaLyric = spread ? 0.0 : 14.0;
    final edge = math.max(
      1.0,
      math.min(
        math.min(left * .80, spread ? 256.0 : 172.0),
        space - meta - lyricH - gapCoverMeta - gapMetaLyric,
      ),
    );
    final columnHeight = edge + meta + lyricH + gapCoverMeta + gapMetaLyric;
    final coverLeft = spread
        ? margin + (left - edge * 1.19) / 2
        : (width - edge * 1.19) / 2;
    cover = Rect.fromLTWH(
      coverLeft,
      top + math.max(0.0, (space - columnHeight) / 2),
      edge,
      edge,
    );
    metaBox = Rect.fromLTWH(
      spread ? coverLeft : margin,
      cover.bottom + gapCoverMeta,
      spread ? left - (coverLeft - margin) : left,
      meta,
    );
    lyrics = spread
        ? Rect.fromLTRB(
            margin + left + (width * .040).clamp(24.0, 42.0),
            top,
            width - margin,
            height - (chrome && !idle ? 30.0 : 22.0),
          )
        : Rect.fromLTWH(margin, metaBox.bottom + gapMetaLyric, left, lyricH);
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
      final scale = MediaQuery.textScalerOf(context);
      final frame = _FloatingFrame(box.biggest, scale, chrome, idle);
      final micro = frame.mode == _Composition.micro,
          wide = frame.mode == _Composition.spread,
          caption = frame.mode == _Composition.caption,
          ribbon = frame.mode == _Composition.ribbon,
          sleeve = frame.mode == _Composition.sleeve;
      final twoLines =
          lines.length > 1 &&
          ((sleeve && frame.lyrics.height >= scale.scale(46)) ||
              (ribbon && frame.lyrics.height >= scale.scale(62)));
      final showSleeveArtist =
          sleeve && frame.metaBox.height >= scale.scale(34);
      final inlineMeta = micro || ribbon;
      final leftAlignedLyric = micro || caption || ribbon;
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
              child: micro
                  ? ClipOval(
                      key: const ValueKey('floating-cover'),
                      child: cover,
                    )
                  : RecordSleeve(
                      key: ValueKey(trackId),
                      coverKey: const ValueKey('floating-cover'),
                      cover: cover,
                      playing: playing,
                      position: position,
                      vinyl: sleeve || wide,
                    ),
            ),
          ),
          cell(
            'float-meta-cell',
            frame.metaBox,
            inlineMeta
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        flex: 3,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            micro ? 13.5 : 16,
                            color: colors.ink,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (artist.isNotEmpty) ...[
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: micro ? 5 : 7,
                          ),
                          child: Text(
                            '·',
                            style: type(
                              micro ? 12 : 13.5,
                              color: colors.muted,
                            ),
                          ),
                        ),
                        Flexible(
                          flex: 2,
                          child: Text(
                            artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(
                              micro ? 12 : 13.5,
                              color: colors.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: wide || caption || showSleeveArtist ? 6 : 1,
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
                                  ? 21
                                  : caption
                                  ? 16
                                  : 16.5,
                              color: colors.ink,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (wide || caption || showSleeveArtist)
                        Expanded(
                          flex: 4,
                          child: Align(
                            alignment: wide || caption
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: wide || caption
                                  ? TextAlign.start
                                  : TextAlign.center,
                              style: type(
                                wide ? 14 : 13,
                                color: colors.muted,
                              ),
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
                      alignment: leftAlignedLyric
                          ? Alignment.centerLeft
                          : Alignment.center,
                      child: softSwap(
                        context,
                        expand: true,
                        lift: true,
                        child: Padding(
                          key: ValueKey((trackId, display, current, twoLines)),
                          padding: EdgeInsets.symmetric(
                            horizontal: leftAlignedLyric ? 0 : 6,
                          ),
                          child: Column(
                            crossAxisAlignment: leftAlignedLyric
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                flex: twoLines ? 5 : 1,
                                child: Text(
                                  current,
                                  textAlign: leftAlignedLyric
                                      ? TextAlign.start
                                      : TextAlign.center,
                                  maxLines: micro || twoLines ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(
                                    micro
                                        ? 16.5
                                        : ribbon
                                        ? 23
                                        : caption
                                        ? 19.5
                                        : 20,
                                    color: colors.lyricInk,
                                    height: 1.26,
                                    weight: FontWeight.w700,
                                  ).copyWith(
                                    shadows: colors.high
                                        ? null
                                        : [
                                            Shadow(
                                              color: colors.accent.withValues(
                                                alpha: colors.dark ? .70 : .52,
                                              ),
                                              blurRadius: 8,
                                            ),
                                            Shadow(
                                              color: colors.accent.withValues(
                                                alpha: colors.dark ? .46 : .34,
                                              ),
                                              blurRadius: 20,
                                            ),
                                          ],
                                  ),
                                ),
                              ),
                              if (twoLines) ...[
                                SizedBox(height: ribbon ? 7 : 6),
                                Flexible(
                                  flex: 4,
                                  child: Text(
                                    display + 1 < lines.length
                                        ? lines[display + 1].text
                                        : '',
                                    textAlign: leftAlignedLyric
                                        ? TextAlign.start
                                        : TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(
                                      13.5,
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
