part of 'lyric_view.dart';

// +Z points into the scene. All distances are in viewport widths.
// The camera and every line share the same vertical axis throughout.
typedef _Point3 = ({double x, double y, double z});

enum _OrbitTilt { level, leftNear, rightNear, oblique }

enum _OrbitLayout {
  singleWide,
  stackedTwo,
  contrastDuo,
  steppedCascade,
  verticalFlow,
}

double _visualUnitsOf(String text) {
  var units = 0.0;
  for (final rune in text.runes) {
    if (rune == 0x0A || rune == 0x0D) continue;
    units += rune > 0x7f ? 1.0 : .56;
  }
  return units;
}

bool _isCjkRune(int r) =>
    (r >= 0x4E00 && r <= 0x9FFF) ||
    (r >= 0x3400 && r <= 0x4DBF) ||
    (r >= 0x3040 && r <= 0x30FF) ||
    (r >= 0xAC00 && r <= 0xD7AF) ||
    (r >= 0xF900 && r <= 0xFAFF);

double _cjkRatioOf(String text) {
  var cjk = 0, total = 0;
  for (final rune in text.runes) {
    if (rune <= 0x20) continue;
    total++;
    if (_isCjkRune(rune)) cjk++;
  }
  return total == 0 ? 0.0 : cjk / total;
}

bool _isAsciiWordChar(String ch) {
  if (ch.isEmpty) return false;
  final c = ch.codeUnitAt(0);
  return (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x27 ||
      c == 0x2D ||
      c == 0x2019;
}

const _closingPunct = ',.!?;:，。！？；：、)）」』】》>”’';
const _clauseBreakPunct = ',，。！？!?;；、—…~';
const _cjkSoftBreak = '的了着过在和与而却把被让给对从向像';

bool _isClosingPunct(String ch) => ch.isNotEmpty && _closingPunct.contains(ch);

bool _isClauseBreakPunct(String ch) =>
    ch.isNotEmpty && _clauseBreakPunct.contains(ch);

bool _isCjkSoftBreak(String ch) => ch.isNotEmpty && _cjkSoftBreak.contains(ch);

final _asciiRun = RegExp(r'[A-Za-z0-9]{2,}');

bool _isVerticalEligible(String text, double units) =>
    units >= 7.0 && _cjkRatioOf(text) >= .80 && !_asciiRun.hasMatch(text);

/// Splits a long single lyric into [targetParts] (2 or 3) balanced phrases,
/// preferring punctuation, musical rests, and spaces while never cutting inside
/// an English word or separating closing punctuation onto a new row.
List<LyricLine> _splitLyricParts(LyricLine line, int targetParts) {
  if (targetParts <= 1) return [line];

  if (line.words.isNotEmpty) {
    final words = line.words;
    final n = words.length;
    if (n < targetParts) return [line];
    final cum = List<double>.filled(n + 1, 0);
    for (var i = 0; i < n; i++) {
      cum[i + 1] = cum[i] + math.max(.25, _visualUnitsOf(words[i].text));
    }
    final total = cum[n];
    if (total <= 0) return [line];

    double boundaryCost(int k, double targetRatio) {
      final prev = words[k - 1];
      final next = words[k];
      final prevTrim = prev.text.trimRight();
      final nextTrim = next.text.trimLeft();
      if (prevTrim.isEmpty || nextTrim.isEmpty) return 100.0;
      final prevLast = prevTrim.characters.last;
      final nextFirst = nextTrim.characters.first;
      var cost = ((cum[k] / total) - targetRatio).abs() * 3.0;
      if (_isClosingPunct(nextFirst)) cost += 9.0;
      final hasSpace =
          prev.text.endsWith(' ') ||
          prev.text.endsWith('\u3000') ||
          next.text.startsWith(' ') ||
          next.text.startsWith('\u3000');
      if (!hasSpace &&
          _isAsciiWordChar(prevLast) &&
          _isAsciiWordChar(nextFirst)) {
        cost += 12.0;
      }
      if (_isClauseBreakPunct(prevLast)) cost -= .55;
      if (hasSpace) cost -= .24;
      final prevEnd = prev.startMs + (prev.durationMs > 0 ? prev.durationMs : 0);
      if (next.startMs - prevEnd >= 120) cost -= .32;
      if (_isCjkSoftBreak(prevLast)) cost -= .08;
      return cost;
    }

    List<LyricLine>? buildWordParts(List<int> cuts) {
      final out = <LyricLine>[];
      var start = 0;
      for (final end in [...cuts, n]) {
        final slice = words.sublist(start, end);
        final text = slice.map((w) => w.text).join().trim();
        if (text.isEmpty) return null;
        out.add(
          LyricLine(
            Duration(milliseconds: slice.first.startMs),
            text,
            words: slice,
          ),
        );
        start = end;
      }
      return out;
    }

    if (targetParts == 2) {
      var bestK = -1;
      var bestCost = 5.0;
      for (var k = 1; k < n; k++) {
        final ratio = cum[k] / total;
        if (ratio < .22 || ratio > .78) continue;
        final c = boundaryCost(k, .50);
        if (c < bestCost) {
          bestCost = c;
          bestK = k;
        }
      }
      if (bestK < 0) return [line];
      return buildWordParts([bestK]) ?? [line];
    }

    var bestK1 = -1, bestK2 = -1;
    var bestCost = 8.0;
    for (var k1 = 1; k1 < n - 1; k1++) {
      final r1 = cum[k1] / total;
      if (r1 < .18 || r1 > .52) continue;
      final c1 = boundaryCost(k1, 1 / 3);
      if (c1 >= 5.0) continue;
      for (var k2 = k1 + 1; k2 < n; k2++) {
        final r2 = cum[k2] / total;
        if (r2 - r1 < .18 || 1 - r2 < .18) continue;
        final c2 = boundaryCost(k2, 2 / 3);
        if (c2 >= 5.0) continue;
        if (c1 + c2 < bestCost) {
          bestCost = c1 + c2;
          bestK1 = k1;
          bestK2 = k2;
        }
      }
    }
    if (bestK1 < 0) return [line];
    return buildWordParts([bestK1, bestK2]) ?? [line];
  }

  final glyphs = line.text.characters.toList();
  final n = glyphs.length;
  if (n < targetParts * 2) return [line];
  final cum = List<double>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    cum[i + 1] = cum[i] + _visualUnitsOf(glyphs[i]);
  }
  final total = cum[n];
  if (total <= 0) return [line];

  double glyphCost(int k, double targetRatio) {
    final prev = glyphs[k - 1];
    final next = glyphs[k];
    var cost = ((cum[k] / total) - targetRatio).abs() * 3.0;
    if (_isClosingPunct(next)) cost += 9.0;
    if (_isAsciiWordChar(prev) && _isAsciiWordChar(next)) cost += 12.0;
    if (_isClauseBreakPunct(prev)) cost -= .55;
    if (prev.trim().isEmpty || next.trim().isEmpty) cost -= .30;
    if (_isCjkSoftBreak(prev)) cost -= .08;
    return cost;
  }

  List<LyricLine>? buildGlyphParts(List<int> cuts) {
    final out = <LyricLine>[];
    var start = 0;
    for (final end in [...cuts, n]) {
      final text = glyphs.sublist(start, end).join().trim();
      if (text.isEmpty) return null;
      out.add(LyricLine(line.time, text));
      start = end;
    }
    return out;
  }

  if (targetParts == 2) {
    var bestK = -1;
    var bestCost = 5.0;
    for (var k = 1; k < n; k++) {
      final ratio = cum[k] / total;
      if (ratio < .24 || ratio > .76) continue;
      final c = glyphCost(k, .50);
      if (c < bestCost) {
        bestCost = c;
        bestK = k;
      }
    }
    if (bestK < 0) return [line];
    return buildGlyphParts([bestK]) ?? [line];
  }

  var bestK1 = -1, bestK2 = -1;
  var bestCost = 8.0;
  for (var k1 = 1; k1 < n - 1; k1++) {
    final r1 = cum[k1] / total;
    if (r1 < .20 || r1 > .50) continue;
    final c1 = glyphCost(k1, 1 / 3);
    if (c1 >= 5.0) continue;
    for (var k2 = k1 + 1; k2 < n; k2++) {
      final r2 = cum[k2] / total;
      if (r2 - r1 < .20 || 1 - r2 < .20) continue;
      final c2 = glyphCost(k2, 2 / 3);
      if (c2 >= 5.0) continue;
      if (c1 + c2 < bestCost) {
        bestCost = c1 + c2;
        bestK1 = k1;
        bestK2 = k2;
      }
    }
  }
  if (bestK1 < 0) return [line];
  return buildGlyphParts([bestK1, bestK2]) ?? [line];
}

/// Converts a CJK phrase into top-to-bottom vertical reading while preserving
/// exact word-level timestamps on YRC lines.
LyricLine _verticalizeLine(LyricLine line) {
  if (line.words.isEmpty) {
    final glyphs = line.text.characters
        .where((g) => g.trim().isNotEmpty)
        .toList();
    if (glyphs.isEmpty) return line;
    return LyricLine(line.time, glyphs.join('\n'));
  }
  final cleaned = <({LyricWord word, List<String> glyphs})>[];
  for (final word in line.words) {
    final glyphs = word.text.characters
        .where((g) => g.trim().isNotEmpty)
        .toList();
    if (glyphs.isNotEmpty) cleaned.add((word: word, glyphs: glyphs));
  }
  if (cleaned.isEmpty) return line;
  final verticalWords = <LyricWord>[];
  final buffer = StringBuffer();
  for (var i = 0; i < cleaned.length; i++) {
    final item = cleaned[i];
    final body = item.glyphs.join('\n');
    final token = i + 1 < cleaned.length ? '$body\n' : body;
    verticalWords.add(
      LyricWord(token, item.word.startMs, item.word.durationMs),
    );
    buffer.write(token);
  }
  return LyricLine(line.time, buffer.toString(), words: verticalWords);
}

// A camera move can cover more than one timestamp. In particular, a
// singer cue and the sung line that follows it share a single plane.
class _OrbitRoute {
  _OrbitRoute(List<LyricLine> lines) : stopFor = List.filled(lines.length, 0) {
    int ms(int i) => lines[i].time!.inMilliseconds;
    final seed = lines.fold(
      0,
      (hash, row) => (hash * 31 + _phraseSeed(row)) & 0x7fffffff,
    );
    final random = math.Random(seed);
    final songPhase = random.nextDouble() * math.pi * 2;
    // Shuffle deterministic bags per song so lyrics probabilistically alternate
    // 3D depth tilts and multi-style layouts (wide, stacked, vertical, cascade)
    // without repeating the same pose monotonously.
    final tilts = <_OrbitTilt>[];
    final layouts = <_OrbitLayout>[];
    // Bound the number of beats a phrase can absorb. Equal timestamps
    // always stay together so a tie can never create a zero-length move.
    const briefMs = 680, runMs = 850;
    for (var first = 0; first < lines.length;) {
      var last = first;
      while (last + 1 < lines.length &&
          ms(last + 1) - ms(last) < briefMs &&
          (ms(last + 1) == ms(last) || ms(last + 1) - ms(first) < runMs)) {
        last++;
      }
      final span = last + 1 < lines.length
          ? ms(last + 1) - ms(first)
          : ms(last) - ms(first) + 4200;
      var maxUnits = 0.0;
      for (var k = first; k <= last; k++) {
        final units = _visualUnitsOf(lines[k].text);
        if (units > maxUnits) maxUnits = units;
      }
      if (tilts.isEmpty) {
        tilts.addAll(const [
          _OrbitTilt.level,
          _OrbitTilt.level,
          _OrbitTilt.leftNear,
          _OrbitTilt.leftNear,
          _OrbitTilt.rightNear,
          _OrbitTilt.rightNear,
          _OrbitTilt.oblique,
        ]);
        tilts.shuffle(random);
      }
      final pickTilt = stops.isNotEmpty && tilts.last == stops.last.tiltKind
          ? tilts.indexWhere((candidate) => candidate != tilts.last)
          : -1;
      final tiltKind = pickTilt < 0
          ? tilts.removeLast()
          : tilts.removeAt(pickTilt);

      final singleLine = first == last ? lines[first] : null;
      final eligible = <_OrbitLayout>[_OrbitLayout.singleWide];
      if (singleLine != null) {
        if (_isVerticalEligible(singleLine.text, maxUnits)) {
          eligible.add(_OrbitLayout.verticalFlow);
        }
        if (maxUnits >= 8.5) eligible.add(_OrbitLayout.stackedTwo);
        if (maxUnits >= 9.0) eligible.add(_OrbitLayout.contrastDuo);
        if (maxUnits >= 11.5) eligible.add(_OrbitLayout.steppedCascade);
      }

      _OrbitLayout pickLayout() {
        if (eligible.length == 1) return _OrbitLayout.singleWide;
        final prev = stops.isNotEmpty ? stops.last.layout : null;
        for (var attempt = 0; attempt < 2; attempt++) {
          if (layouts.isEmpty) {
            layouts.addAll(const [
              _OrbitLayout.singleWide,
              _OrbitLayout.singleWide,
              _OrbitLayout.stackedTwo,
              _OrbitLayout.stackedTwo,
              _OrbitLayout.verticalFlow,
              _OrbitLayout.verticalFlow,
              _OrbitLayout.contrastDuo,
              _OrbitLayout.steppedCascade,
            ]);
            layouts.shuffle(random);
          }
          final idx = layouts.lastIndexWhere(
            (candidate) =>
                eligible.contains(candidate) &&
                (candidate != prev || eligible.length == 1),
          );
          if (idx >= 0) return layouts.removeAt(idx);
          final anyIdx = layouts.lastIndexWhere(eligible.contains);
          if (anyIdx >= 0) return layouts.removeAt(anyIdx);
          layouts.clear();
        }
        return _OrbitLayout.singleWide;
      }

      var layout = pickLayout();
      var parts = <LyricLine>[];
      if (singleLine != null) {
        switch (layout) {
          case _OrbitLayout.singleWide:
            parts = [singleLine];
          case _OrbitLayout.stackedTwo:
          case _OrbitLayout.contrastDuo:
            final split = _splitLyricParts(singleLine, 2);
            if (split.length == 2) {
              parts = split;
            } else {
              layout = _OrbitLayout.singleWide;
              parts = [singleLine];
            }
          case _OrbitLayout.steppedCascade:
            final split3 = _splitLyricParts(singleLine, 3);
            if (split3.length == 3) {
              parts = split3;
            } else {
              final split2 = _splitLyricParts(singleLine, 2);
              if (split2.length == 2) {
                layout = _OrbitLayout.stackedTwo;
                parts = split2;
              } else {
                layout = _OrbitLayout.singleWide;
                parts = [singleLine];
              }
            }
          case _OrbitLayout.verticalFlow:
            if (maxUnits >= 10.5) {
              final split = _splitLyricParts(singleLine, 2);
              parts = split.map(_verticalizeLine).toList();
            } else {
              parts = [_verticalizeLine(singleLine)];
            }
        }
      }

      final stopIndex = stops.length;
      stopFor.fillRange(first, last + 1, stopIndex);
      stops.add(
        _OrbitStop(
          first,
          last,
          ms(first),
          span,
          stopIndex,
          maxUnits,
          songPhase,
          tiltKind,
          layout,
          parts,
          random,
        ),
      );
      first = last + 1;
    }
  }

  final List<_OrbitStop> stops = [];
  final List<int> stopFor;
}

class _OrbitStop {
  _OrbitStop(
    this.first,
    this.last,
    this.startMs,
    this.span,
    int stopIndex,
    this.visualUnits,
    double songPhase,
    this.tiltKind,
    this.layout,
    this.parts,
    math.Random random,
  ) {
    variation = random.nextDouble();
    obliqueSide = random.nextBool() ? 1.0 : -1.0;
    mirrored = random.nextBool();
    heroBottom = random.nextBool();
    // A fast run gets a shallower camera path than a sustained note.
    room = (span / 1850).clamp(.48, 1.0);
    widthFactor = (visualUnits / 10.0).clamp(.55, 1.0);
    // Serene low-frequency route curve: keeps 3D parallax alive without
    // whipping the camera left and right between consecutive lyrics.
    bearing =
        (.024 * math.sin(stopIndex * .58 + songPhase) +
            .010 * math.cos(stopIndex * .31 + songPhase * .7)) *
        room;
    gazeSweep =
        (layout == _OrbitLayout.verticalFlow
            ? .024
            : (.034 + .018 * widthFactor)) *
        room;
    maxPartUnits = parts.isEmpty
        ? visualUnits
        : parts.fold(0.0, (m, p) => math.max(m, _visualUnitsOf(p.text)));
    maxVerticalGlyphs = parts.isEmpty
        ? 0
        : parts.fold(
            0,
            (m, p) => math.max(
              m,
              p.text.split('\n').where((g) => g.trim().isNotEmpty).length,
            ),
          );
  }

  // Camera turns ~48% toward a tilted 3D plane, meeting the lyric naturally
  // while keeping an intentional ~52% residual 3D slant (never flat 0°).
  static const _cameraTurnRatio = .48;

  final int first, last, startMs, span;
  final double visualUnits;
  final _OrbitTilt tiltKind;
  final _OrbitLayout layout;
  final List<LyricLine> parts;
  late final double variation, obliqueSide, room, widthFactor, bearing, gazeSweep;
  late final double maxPartUnits;
  late final int maxVerticalGlyphs;
  late final bool mirrored, heroBottom;

  bool get isSingle => first == last;
  bool get isVertical => layout == _OrbitLayout.verticalFlow;

  /// Preserve heroic lyric size across all 5 typography styles by allowing
  /// wide horizontal lines to overflow horizontally and tall vertical columns
  /// to overflow vertically while the camera glides smoothly along the text.
  Size boxSize(Size viewport) {
    final base = _OrbitFrame.labelBounds(viewport);
    if (!isSingle || layout == _OrbitLayout.singleWide) {
      final h = isSingle ? base.height : base.height * 1.13;
      final charW = isSingle ? base.height * .84 : base.height * .52;
      final desiredW = visualUnits * charW * .88;
      final maxW = viewport.width * (isSingle ? 2.15 : 1.65);
      return Size(desiredW.clamp(base.width, math.max(base.width, maxW)), h);
    }
    switch (layout) {
      case _OrbitLayout.singleWide:
        return base;
      case _OrbitLayout.stackedTwo:
        final rowH = base.height * .80;
        final h = (rowH * 2.18).clamp(base.height * 1.45, viewport.height * .44);
        final desiredW = maxPartUnits * (rowH * .82) * 1.18;
        final w = desiredW.clamp(base.width * .92, viewport.width * 1.48);
        return Size(w, h);
      case _OrbitLayout.contrastDuo:
        final h = (base.height * 1.92).clamp(
          base.height * 1.50,
          viewport.height * .46,
        );
        final heroIndex = heroBottom ? 1 : 0;
        final compIndex = 1 - heroIndex;
        final heroUnits = _visualUnitsOf(parts[heroIndex].text);
        final compUnits = _visualUnitsOf(parts[compIndex].text);
        final heroW = heroUnits * (h * .58 * .80);
        final compW = compUnits * (h * .36 * .80);
        final desiredW = math.max(heroW, compW) * 1.16;
        final w = desiredW.clamp(base.width * .90, viewport.width * 1.52);
        return Size(w, h);
      case _OrbitLayout.steppedCascade:
        final h = (base.height * 2.12).clamp(
          base.height * 1.72,
          viewport.height * .48,
        );
        final tierH = h * .30;
        final desiredW = maxPartUnits * (tierH * .84) * 1.40;
        final w = desiredW.clamp(base.width * .96, viewport.width * 1.50);
        return Size(w, h);
      case _OrbitLayout.verticalFlow:
        final cols = math.max(1, parts.length);
        final glyph = math
            .min(viewport.height * .118, viewport.width * .155)
            .clamp(36.0, 88.0);
        final glyphs = math.max(4, maxVerticalGlyphs);
        final colH = glyphs * glyph * 1.10;
        final h = (cols > 1 ? colH * 1.16 : colH).clamp(
          viewport.height * .54,
          viewport.height * 1.36,
        );
        final w = cols > 1
            ? (glyph * 3.45).clamp(viewport.width * .28, viewport.width * .56)
            : (glyph * 1.52).clamp(viewport.width * .14, viewport.width * .32);
        return Size(w, h);
    }
  }

  double boxWidthRatio(Size viewport) =>
      boxSize(viewport).width / math.max(1.0, viewport.width);

  /// Bold probabilistic 3D front-back depth rotation in world space around the
  /// vertical axis, bounded so both camera turn and residual perspective slant
  /// remain crisp and free of near-plane clipping.
  double worldTiltFor(Size viewport) {
    final double raw;
    switch (tiltKind) {
      case _OrbitTilt.level:
        return 0;
      case _OrbitTilt.leftNear:
        raw = -(.46 + .14 * variation) * room;
      case _OrbitTilt.rightNear:
        raw = (.46 + .14 * variation) * room;
      case _OrbitTilt.oblique:
        raw = obliqueSide * (.38 + .14 * variation) * room;
    }
    final halfW = boxWidthRatio(viewport) * .5;
    final maxResidualSin = (.39 * _OrbitFrame.focal / math.max(.32, halfW))
        .clamp(.21, .36);
    final maxResidual = math.asin(maxResidualSin);
    final maxTilt = math.min(
      maxResidual / (1.0 - _cameraTurnRatio),
      .285 / _cameraTurnRatio,
    );
    return raw.clamp(-maxTilt, maxTilt);
  }

  double worldFacingFor(Size viewport) => bearing + worldTiltFor(viewport);

  double cameraAimFor(Size viewport) =>
      bearing + worldTiltFor(viewport) * _cameraTurnRatio;

  double residualTiltFor(Size viewport) =>
      cameraAimFor(viewport) - worldFacingFor(viewport);

  /// Exact 2D camera pan endpoints in viewport-width world units so wide
  /// horizontal lyrics glide left-to-right, multi-row layouts glide diagonally,
  /// and vertical lyrics glide smoothly top-to-bottom.
  ({double startX, double endX, double startY, double endY}) panRangeFor(
    Size viewport,
  ) {
    final box = boxSize(viewport);
    final w = math.max(1.0, viewport.width);
    final aspect = viewport.height / w;
    final halfW = box.width / (2 * w);
    final halfH = box.height / (2 * w);
    final residual = residualTiltFor(viewport);

    if (layout == _OrbitLayout.verticalFlow) {
      final minVert = aspect * .095 * room;
      final needVert = math.max(
        minVert,
        halfH - .34 * aspect * _OrbitFrame.readingDepth,
      );
      final cols = parts.length;
      final horiz = cols > 1
          ? math.max(.055 * room, halfW * .42)
          : .028 * room;
      return (startX: -horiz, endX: horiz, startY: -needVert, endY: needVert);
    }

    final basePan = (.082 + .034 * widthFactor) * room;
    final denomLeft = math.max(
      .55,
      _OrbitFrame.readingDepth - halfW * math.sin(residual) / _OrbitFrame.focal,
    );
    final denomRight = math.max(
      .55,
      _OrbitFrame.readingDepth + halfW * math.sin(residual) / _OrbitFrame.focal,
    );
    final needLeft = math.max(
      basePan * .76,
      halfW * math.cos(residual) - .35 * denomLeft,
    );
    final needRight = math.max(
      basePan * 1.05,
      halfW * math.cos(residual) - .35 * denomRight,
    );
    final vertSweep = switch (layout) {
      _OrbitLayout.stackedTwo || _OrbitLayout.contrastDuo => halfH * .34,
      _OrbitLayout.steppedCascade => halfH * .46,
      _ => 0.0,
    };
    return (
      startX: -needLeft,
      endX: needRight,
      startY: -vertSweep,
      endY: vertSweep,
    );
  }
}

class _OrbitFrame {
  _OrbitFrame(
    this.route,
    this.size,
    this.distance,
    this.time, {
    this.panX = 0,
    this.panY = 0,
    this.gaze = 0,
  }) {
    aspect = size.height / math.max(1, size.width);
    rise = .51 * math.min(1.16, aspect);
    eyeY = altitude(distance) + panY;

    // Smoothly turn the camera along the orbital arc to meet each tilted lyric
    // partway while keeping an intentional residual 3D slant, then glide along
    // the camera's local reading axes without disturbing depth monotonicity.
    final from = distance.floor().clamp(0, route.stops.length - 1);
    final to = math.min(from + 1, route.stops.length - 1);
    final a = route.stops[from], b = route.stops[to];
    final follow = _smooth((distance - from - .11) / .74);
    final aimA = a.cameraAimFor(size), aimB = b.cameraAimFor(size);
    final routeYaw = aimA + (aimB - aimA) * follow;
    yaw = routeYaw + gaze;
    final start = lineX(from);
    final targetX = start + (lineX(to) - start) * follow;
    final targetZ = (from + follow) * spacing * focal;
    final rayDist = targetZ - (distance * spacing - readingDepth) * focal;
    eyeX = targetX - rayDist * math.sin(routeYaw) + panX * math.cos(yaw);
    eyeZ = targetZ - rayDist * math.cos(routeYaw) - panX * math.sin(yaw);
    cy = math.cos(yaw);
    sy = math.sin(yaw);
  }

  final _OrbitRoute route;
  final Size size;
  final double distance, time, panX, panY, gaze;
  static const focal = .60;
  static const spacing = 1.53;
  static const readingDepth = 1.13;
  static const fadeEnd = .172;
  late final double aspect, rise, eyeX, eyeY, eyeZ;
  late final double yaw, cy, sy;

  static double path(double t) =>
      .038 * math.sin(t * .48 + .55) + .016 * math.sin(t * .89);

  double altitude(double t) => -rise * (t + .18 * math.sin(.78 * t));

  static double _smooth(double value) {
    final t = value.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  double lineX(int i) => path(i.toDouble());

  _Point3 _rotate(double x, double y, double z) =>
      (x: cy * x - sy * z, y: y, z: (sy * x + cy * z) / focal);

  _Point3 view(double x, double y, double z) =>
      _rotate(x - eyeX, y - eyeY, z * focal - eyeZ);

  static Size labelBounds(Size size) =>
      Size(size.width * .688, math.min(size.height * .211, size.width * .148));

  (Matrix4, double) plane(int index) {
    final n = index.toDouble();
    final gap = n - distance;
    if (gap > 2.75 || gap < -fadeEnd) return (Matrix4.identity(), 0);
    final lift = Curves.easeInOutSine.transform(
      ((gap - .98) / 1.08).clamp(0.0, 1.0),
    );
    final (:x, :y, :z) = view(
      lineX(index),
      altitude(n) - lift * aspect * .27,
      spacing * n,
    );

    // The line's horizontal unit vector in camera space is (cos, 0, sin).
    // Only local X changes perspective depth. Local Y stays (0, 1, 0).
    final angle = yaw - route.stops[index].worldFacingFor(size);
    final w = math.max(1.0, size.width);
    final transform = Matrix4(
      math.cos(angle),
      0,
      0,
      math.sin(angle) / (focal * w),
      0,
      1,
      0,
      0,
      0,
      0,
      1,
      0,
      x * w,
      y * w,
      0,
      z,
    );

    // Fade out before passing the line. No exit rotation or deformation.
    final near = Curves.easeInOutSine.transform(
      ((gap + fadeEnd) / (fadeEnd - .072)).clamp(0, 1),
    );
    final far = math.exp(-math.max(0, gap - .165) * .535);
    final horizon =
        1 - Curves.easeInOutSine.transform(((gap - 2.17) / .58).clamp(0, 1));
    return (transform, near * far * horizon);
  }
}

class _OrbitMesh extends CustomPainter {
  _OrbitMesh(this.frame, this.dark, this.tint);
  final _OrbitFrame frame;
  final bool dark;
  final Color tint;

  static final _models = List.generate(4, (kind) {
    final vertices = <_Point3>[];
    for (var i = 0; i < 28; i++) {
      final a = i * math.pi / 14;
      for (var j = 0; j < 12; j++) {
        final b = j * math.pi / 6;
        final r = .74 + .235 * math.cos(b);
        vertices.add(switch (kind) {
          0 => (x: r * math.cos(a), y: r * math.sin(a), z: .235 * math.sin(b)),
          1 => (x: .53 * math.cos(a), y: j * .15 - .825, z: .53 * math.sin(a)),
          2 => (
            x: i / 14 - 1,
            y: j * .13 - .715,
            z: .31 * math.sin(a + b * .42),
          ),
          _ => (
            x: math.cos(a) * math.sin(b),
            y: math.cos(b),
            z: math.sin(a) * math.sin(b),
          ),
        });
      }
    }
    return vertices;
  });

  // One buffer reused for the visible models in a frame.
  final _points = Float32List(28 * 12 * 2);

  // Two winding strings of lights share the same lens as the lyrics.
  // Their spacing in world space stays fixed as they pass the viewer.
  void _paintTrail(Canvas canvas, Paint pen, Color ink) {
    final size = frame.size;
    final w = size.width, h = size.height;
    final origin = frame.distance.floor();
    final light = Color.lerp(ink, dark ? white : tint, .66)!;
    for (var i = (origin - 1) * 24; i < (origin + 5) * 24; i++) {
      final t = i / 24;
      final sweep = t * 2.29 + .38 * math.sin(t * .93 + frame.time);
      final path = _OrbitFrame.path(t);
      for (final side in const [-1, 1]) {
        final angle = sweep + side * .67;
        final p = frame.view(
          path + side * (.49 + .135 * math.cos(angle)),
          frame.altitude(t) + frame.aspect * (.38 * math.sin(angle) - .05),
          t * _OrbitFrame.spacing,
        );
        if (p.z < .35 || p.z > 6.7) continue;
        final dx = p.x / p.z, dy = p.y / p.z / frame.aspect;
        if (dx.abs() > .53 || dy < -.50 || dy > .54) continue;
        final alpha =
            ((p.z - .35) * 2).clamp(0.0, 1.0) *
            ((6.7 - p.z) / 2).clamp(0.0, 1.0) *
            (.31 + .69 * ((dx.abs() - .11) / .22).clamp(0.0, 1.0));
        final offset = Offset(w * (.5 + dx), h * (.5 + dy));
        final beacon = (i + side) % 7 == 0;
        final r = (size.shortestSide / 256 / p.z).clamp(.78, 4.2);
        if (beacon) {
          for (final glow in const [4.2, 2.8]) {
            canvas.drawCircle(
              offset,
              r * glow,
              pen..color = light.withValues(alpha: alpha * .11),
            );
          }
        }
        canvas.drawCircle(
          offset,
          r * (beacon ? 1.62 : .81),
          pen..color = light.withValues(alpha: alpha * (beacon ? .96 : .75)),
        );
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pen = Paint()..strokeCap = StrokeCap.round;
    final ink = dark ? Color.lerp(tint, white, .42)! : tint;
    final time = frame.time;
    final w = size.width;
    final start = frame.distance.floor();
    _paintTrail(canvas, pen, ink);
    for (var i = (start - 2) * 6; i < (start + 5) * 6; i++) {
      final depth = i / 6;
      final side = i.isEven ? 1.0 : -1.0;
      final x =
          _OrbitFrame.path(depth) +
          side *
              (.49 + .086 * math.cos(i * 2.4 + time) + .14 * math.sin(i * .68));
      final y =
          frame.altitude(depth) +
          frame.aspect *
              (.41 * math.sin(i * 4.1 + time) + .18 * math.cos(i * .21));
      final z = depth * _OrbitFrame.spacing;
      final center = frame.view(x, y, z);
      if (center.z < .33 || center.z > 5.65) continue;
      final cx = w * center.x / center.z;
      final cy = w * center.y / center.z;
      final radius =
          size.shortestSide * (.078 + .048 * (1 + math.sin(i * .81)));
      final edge = radius * 1.5 / center.z;
      if (cx.abs() > w / 2 + edge || cy.abs() > size.height * .5 + edge) {
        continue;
      }
      final tilt = time * 2 + i, spin = time * 3 - i;
      final cs = math.cos(spin),
          ss = math.sin(spin),
          ct = math.cos(tilt),
          st = math.sin(tilt);
      var k = 0;
      for (final p in _models[i % 4]) {
        final u = p.x * cs - p.z * ss, v = p.z * cs + p.x * ss;
        final sample = frame._rotate(u, p.y * ct - v * st, v * ct + p.y * st);
        final scale = 1.0 / (center.z + sample.z * radius / w);
        _points[k++] =
            size.width / 2 + (center.x * w + sample.x * radius) * scale;
        _points[k++] =
            size.height * .5 + (center.y * w + sample.y * radius) * scale;
      }
      final edgeFade =
          ((center.z - .33) * 2.7).clamp(0.0, 1.0) *
          ((5.65 - center.z) / 2).clamp(0, 1);
      final gap = math.max(cx.abs() / w, cy.abs() / size.height * 2.2);
      // Keep the transport rail legible in portrait as well.
      final lower = Curves.easeInOutSine.transform(
        ((cy / size.height - .17) / .17).clamp(0, 1),
      );
      final middle =
          1 -
          Curves.easeInOutSine.transform(
            ((cx.abs() / w - .24) / .18).clamp(0, 1),
          );
      final reduce =
          (.2 +
              .8 *
                  Curves.easeInOutSine.transform(
                    ((gap - .18) / .26).clamp(0, 1),
                  )) *
          (1 - .96 * lower * middle);
      pen
        ..color = ink.withValues(
          alpha: (1.22 / center.z).clamp(.12, .85) * edgeFade * reduce,
        )
        ..strokeWidth = (size.shortestSide / 238 / center.z).clamp(.95, 4.5);
      canvas.drawRawPoints(PointMode.points, _points, pen);
    }
  }

  @override
  bool shouldRepaint(_OrbitMesh old) =>
      old.tint != tint || old.dark != dark || old.frame != frame;
}
