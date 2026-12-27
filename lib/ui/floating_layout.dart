import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/lyrics.dart';
import 'cover_swipe.dart';
import 'design.dart';
import 'floating_motion.dart';
import 'lyric_view.dart';
import 'record_sleeve.dart';

enum _Composition { micro, strip, caption, sleeve, ribbon, spread }

class _FloatingFrame {
  _FloatingFrame(Size size, TextScaler scale, bool chrome) {
    final width = size.width, height = size.height;
    final short = height < 148;
    final strip = short && width >= math.max(520.0, scale.scale(345) + 128);
    final ribbon =
        !short &&
        (height < 196 ||
            (width >= math.max(380.0, scale.scale(290)) &&
                width / height >= 1.75 &&
                height < 275));
    final spread =
        !short &&
        !ribbon &&
        width >= 525 &&
        height >= 235 &&
        width >= scale.scale(330);
    final caption =
        !short && !ribbon && !spread && (height < 275 || width < 360);
    mode = short
        ? (strip ? _Composition.strip : _Composition.micro)
        : ribbon
        ? _Composition.ribbon
        : spread
        ? _Composition.spread
        : caption
        ? _Composition.caption
        : _Composition.sleeve;

    if (short) {
      final margin = (width * .058).clamp(16.0, 26.0);
      final padY = (height * .12).clamp(10.0, 18.0);
      final space = math.max(20.0, height - padY * 2);
      const transportWidth = 112.0;
      // The resize grip lives immediately to the left of the controls.
      final railLeft = width - 16 - transportWidth;
      final edge = math.min(
        math.min(space, railLeft - 34 - margin),
        (height * (strip ? .76 : .66)).clamp(44.0, strip ? 100.0 : 84.0),
      );
      final coverGap = (width * .050).clamp(14.0, 24.0);
      final left = margin + edge + coverGap;
      final right = math.max(left + 16.0, width - math.max(margin, 22.0));
      final textRight = railLeft - 36;
      swapText = !strip && textRight - left < scale.scale(86);
      final lyricRight = chrome && !swapText ? textRight : right;
      cover = Rect.fromLTWH(margin, padY + (space - edge) / 2, edge, edge);
      if (strip) {
        final copyWidth = lyricRight - left;
        final metaWidth = (copyWidth * .34).clamp(90.0, 190.0);
        final gap = (copyWidth * .065).clamp(16.0, 32.0);
        final metaHeight = math.min(space, scale.scale(48));
        metaBox = Rect.fromLTWH(
          left,
          (height - metaHeight) / 2,
          metaWidth,
          metaHeight,
        );
        lyrics = Rect.fromLTRB(
          metaBox.right + gap,
          padY,
          lyricRight,
          height - padY,
        );
      } else {
        final metaH = math.min(space * .36, scale.scale(20.0));
        final songGap = (space * .17).clamp(9.0, 16.0);
        final lyricH = math.max(
          14.0,
          math.min(space - metaH - songGap, scale.scale(32.0)),
        );
        final blockH = metaH + songGap + lyricH;
        final start = padY + math.max(0.0, (space - blockH) / 2);
        metaBox = Rect.fromLTRB(left, start, lyricRight, start + metaH);
        lyrics = Rect.fromLTRB(
          left,
          metaBox.bottom + songGap,
          lyricRight,
          start + blockH,
        );
      }
      transport = Rect.fromCenter(
        center: Offset(railLeft + transportWidth / 2, height / 2 + 14),
        width: transportWidth,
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
    // Keep the top actions, the transport and its hover lift outside the
    // content area. The scrolling column has its own bottom clearance.
    final top = chrome ? (ribbon ? 44.0 : 46.0) : (spread ? 30.0 : 18.0);
    final foot = chrome
        ? (spread
              ? 64.0
              : ribbon
              ? 56.0
              : 60.0)
        : (spread ? 24.0 : 18.0);
    final space = math.max(16.0, height - top - foot);
    transport = Rect.fromCenter(
      center: Offset(
        spread
            ? margin + (width * .34).clamp(168.0, 336.0) / 2
            : ribbon
            ? width * .64
            : width / 2,
        height - 28,
      ),
      width: 170,
      height: 44,
    );

    if (ribbon) {
      final edge = math.min(
        math.min(space * .90, width * .30),
        (height * .58).clamp(72.0, 134.0),
      );
      final coverGap = (width * .058).clamp(16.0, 40.0);
      final left = margin + edge + coverGap;
      final right = math.max(left + 20.0, width - margin);
      cover = Rect.fromLTWH(margin, top + (space - edge) / 2, edge, edge);
      final metaH = math.min(space * .37, scale.scale(21.0));
      final songGap = (space * .15).clamp(6.0, 24.0);
      final lyricH = math.max(
        20.0,
        math.min(space - metaH - songGap, scale.scale(82.0)),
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
      // Keep the transport centered under the lyric column instead of using
      // a fixed window fraction. This stays balanced when the cover or window
      // width changes.
      transport = Rect.fromCenter(
        center: Offset(lyrics.center.dx.clamp(100.0, width - 100), height - 28),
        width: 170,
        height: 44,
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
      final origin =
          top + math.max(0.0, (space - edge - rowGap - lyricHeight) / 2);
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
    final lyricH = spread ? 0.0 : math.min(space * .32, scale.scale(76));
    final gapCoverMeta = spread ? 18.0 : 14.0;
    final gapMetaLyric = spread ? 0.0 : 19.0;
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
            height - (chrome ? 30.0 : 22.0),
          )
        : Rect.fromLTWH(margin, metaBox.bottom + gapMetaLyric, left, lyricH);
  }
  bool swapText = false;
  late final _Composition mode;
  late final Rect cover, metaBox, lyrics;
  late Rect transport;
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
  final Widget Function(
    Rect transport,
    double coverRight,
    bool compact,
    double amount,
  )?
  controls;
  final ValueChanged<int>? onSeek;
  final VoidCallback? previous, next;

  @override
  Widget build(BuildContext context) => FloatSpring(
    target: chrome && !idle && controls != null ? 1 : 0,
    builder: (context, amount, _) => _layout(amount),
  );

  Widget _layout(double amount) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context);
      final hasControls = chrome && controls != null;
      final frame = _FloatingFrame(box.biggest, scale, hasControls);
      final room = const Interval(
        0,
        floatingContentSwitch,
      ).transform(amount.clamp(0.0, 1.0));
      final resting = hasControls && room < 1
          ? _FloatingFrame(box.biggest, scale, false)
          : frame;
      Rect place(Rect start, Rect end) => Rect.lerp(start, end, room)!;
      final micro = frame.mode == _Composition.micro,
          strip = frame.mode == _Composition.strip,
          wide = frame.mode == _Composition.spread,
          caption = frame.mode == _Composition.caption,
          ribbon = frame.mode == _Composition.ribbon,
          sleeve = frame.mode == _Composition.sleeve;
      final short = micro || strip;
      final textOpacity = 1 - room;
      final lyricBox = place(resting.lyrics, frame.lyrics);
      final metaBox = place(resting.metaBox, frame.metaBox);
      final twoLines =
          !micro &&
          lines.length > 1 &&
          ((strip && lyricBox.height >= scale.scale(55)) ||
              (sleeve && lyricBox.height >= scale.scale(56)) ||
              (ribbon && lyricBox.height >= scale.scale(61)));
      final showSleeveArtist = sleeve && metaBox.height >= scale.scale(34);
      final inlineMeta = micro || ribbon;
      final leftAlignedMeta = wide || caption || strip;
      final stackedArtist =
          (leftAlignedMeta || showSleeveArtist) &&
          metaBox.height >= scale.scale(32);
      final leftAlignedLyric = short || caption || ribbon;
      final lyricSize = micro
          ? 16.5
          : ribbon
          ? (lyricBox.height < 30 || box.maxWidth < 340 ? 16.5 : 23.0)
          : caption
          ? 19.5
          : 20.0;
      Widget cell(
        String id,
        Rect rect,
        Widget child, {
        bool swapOnHover = false,
      }) {
        final content = swapOnHover
            ? Opacity(opacity: textOpacity, child: child)
            : child;
        // Don't start a second position tween on every frame of the spring.
        if (hasControls) {
          return Positioned.fromRect(
            key: ValueKey(id),
            rect: rect,
            child: content,
          );
        }
        return AnimatedPositioned.fromRect(
          key: ValueKey(id),
          rect: rect,
          duration: nativeMoving ? Duration.zero : motionTime(context, 215),
          curve: stateEase,
          child: content,
        );
      }

      final colors = palette(context);
      final display = active >= 0 && active < lines.length ? active : 0;
      final intro = active < 0 && lines.isNotEmpty && lines.first.time != null;
      final current = lines.isEmpty
          ? (loaded ? '暂无歌词' : '正在加载歌词')
          : intro
          ? '前奏'
          : lines[display].text;
      final upcoming = intro ? 0 : display + 1;
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          cell(
            'float-cover-cell',
            place(resting.cover, frame.cover),
            CoverSwipe(
              trackId: trackId,
              previous: _remote(previous),
              next: _remote(next),
              child: short
                  ? PlaybackScale(
                      playing: playing,
                      child: ClipOval(
                        key: const ValueKey('floating-cover'),
                        child: cover,
                      ),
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
            metaBox,
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: math.max(
                .9,
                metaBox.height /
                    (inlineMeta
                        ? 20
                        : stackedArtist
                        ? (wide ? 50 : 42)
                        : 21),
              ),
              child: inlineMeta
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
                              micro ? 13.5 : 15.5,
                              color: colors.ink,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (artist.isNotEmpty &&
                            metaBox.width >= scale.scale(124)) ...[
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
                          flex: stackedArtist ? 6 : 1,
                          child: Align(
                            alignment: leftAlignedMeta
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: leftAlignedMeta
                                  ? TextAlign.start
                                  : TextAlign.center,
                              style: type(
                                wide
                                    ? 21
                                    : leftAlignedMeta
                                    ? 16
                                    : 16.5,
                                color: colors.ink,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (stackedArtist && artist.isNotEmpty)
                          Expanded(
                            flex: 4,
                            child: Align(
                              alignment: leftAlignedMeta
                                  ? Alignment.centerLeft
                                  : Alignment.center,
                              child: Text(
                                artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: leftAlignedMeta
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
            swapOnHover: frame.swapText,
          ),
          cell(
            'float-lyrics-cell',
            lyricBox,
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: wide || twoLines
                  ? double.infinity
                  : math.max(.85, lyricBox.height / (lyricSize * 1.32).ceil()),
              child: softSwap(
                context,
                expand: true,
                child: wide && lines.isNotEmpty
                    ? SyncedLyrics(
                        key: ValueKey('float-scroll-$trackId'),
                        lines: lines,
                        active: active,
                        density: LyricDensity.floating,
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
                            key: ValueKey((
                              trackId,
                              display,
                              current,
                              twoLines,
                            )),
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
                                  child: RepaintBoundary(
                                    child: Text(
                                      current,
                                      textAlign: leftAlignedLyric
                                          ? TextAlign.start
                                          : TextAlign.center,
                                      maxLines:
                                          short ||
                                              twoLines ||
                                              lyricBox.height <
                                                  scale.scale(lyricSize * 2.64)
                                          ? 1
                                          : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          type(
                                            lyricSize,
                                            color: Color.lerp(
                                              colors.lyricInk,
                                              colors.ink,
                                              .28,
                                            ),
                                            height: 1.32,
                                            weight: FontWeight.w700,
                                          ).copyWith(
                                            backgroundColor: clear,
                                            // Keep the floating caption glow on
                                            // the glyphs. A large blurred layer
                                            // makes a rectangular patch behind
                                            // the lyric on transparent windows.
                                            shadows: colors.high
                                                ? const []
                                                : [
                                                    Shadow(
                                                      color: colors.accent
                                                          .withValues(
                                                            alpha: .22,
                                                          ),
                                                      blurRadius: 4,
                                                    ),
                                                    Shadow(
                                                      color: colors.accent
                                                          .withValues(
                                                            alpha: .12,
                                                          ),
                                                      blurRadius: 10,
                                                    ),
                                                  ],
                                          ),
                                    ),
                                  ),
                                ),
                                if (twoLines) ...[
                                  SizedBox(height: ribbon ? 14 : 11),
                                  Flexible(
                                    flex: 4,
                                    child: Text(
                                      upcoming < lines.length
                                          ? lines[upcoming].text
                                          : '',
                                      textAlign: leftAlignedLyric
                                          ? TextAlign.start
                                          : TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type(
                                        ribbon ? 15 : 14,
                                        color: Color.lerp(
                                          colors.muted,
                                          colors.ink,
                                          .28,
                                        ),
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
            swapOnHover: frame.swapText,
          ),
          if (chrome && controls != null)
            Positioned.fill(
              child: controls!(
                frame.transport,
                frame.cover.right,
                short,
                amount,
              ),
            ),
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
