const _translationSeparator = '\n\u001eAONIA_TLYRIC\u001e\n';
final _hanPattern = RegExp(r'[\u4e00-\u9fff]');
final _whitespacePattern = RegExp(r'\s+');

class LyricLine {
  const LyricLine(this.time, this.text, {this.translation});
  final Duration? time;
  final String text;
  final String? translation;
}

/// Packs an original lyric document together with an optional Chinese
/// translation (`tlyric`) while keeping untranslated lyrics completely unchanged.
String encodeLyricSource(String primary, [String translation = '']) {
  if (translation.trim().isEmpty) return primary;
  return '$primary$_translationSeparator$translation';
}

/// Returns true when [lines] contain at least one matched Chinese translation.
bool hasChineseTranslation(List<LyricLine> lines) =>
    lines.any((line) => line.translation != null && line.translation!.isNotEmpty);

String _normalizeLyric(String text) =>
    text.trim().replaceAll(_whitespacePattern, ' ').toLowerCase();

List<LyricLine> _parseSingleTrack(String source) {
  final timestamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d+))?\]');
  final yrc = RegExp(r'^\[(\d+),\d+\]');
  final wordStamp = RegExp(r'\(\d+,\d+,\d+\)');
  final offset =
      int.tryParse(
        RegExp(
              r'\[offset:\s*([+-]?\d+)\s*\]',
              caseSensitive: false,
            ).firstMatch(source)?[1] ??
            '',
      ) ??
      0;
  final metadata = RegExp(
    r'\[(?:ar|al|ti|au|by|offset|re|ve|length):[^\]]*\]',
    caseSensitive: false,
  );
  final timed = <LyricLine>[], plain = <LyricLine>[];
  for (final row in source.split('\n')) {
    final wordLine = yrc.firstMatch(row.trimLeft());
    if (wordLine != null) {
      final text = row
          .trimLeft()
          .substring(wordLine.end)
          .replaceAll(wordStamp, '')
          .trim();
      final time = int.tryParse(wordLine[1]!);
      if (text.isNotEmpty && time != null) {
        final adjusted = time - offset;
        timed.add(
          LyricLine(Duration(milliseconds: adjusted < 0 ? 0 : adjusted), text),
        );
      }
      continue;
    }
    if (row.trimLeft().startsWith('{"t":')) continue;
    final text = row.replaceAll(timestamp, '').replaceAll(metadata, '').trim();
    if (text.isEmpty) continue;
    final stamps = timestamp.allMatches(row);
    if (stamps.isEmpty) plain.add(LyricLine(null, text));
    for (final stamp in stamps) {
      final frac = stamp[3] ?? '';
      final fractionMs = frac.isEmpty
          ? 0
          : int.parse(
              frac.length >= 3 ? frac.substring(0, 3) : frac.padRight(3, '0'),
            );
      final millis =
          (int.parse(stamp[1]!) * 60 + int.parse(stamp[2]!)) * 1000 +
          fractionMs -
          offset;
      timed.add(
        LyricLine(Duration(milliseconds: millis < 0 ? 0 : millis), text),
      );
    }
  }
  if (timed.isEmpty) return plain;
  timed.sort((left, right) => left.time!.compareTo(right.time!));
  return timed;
}

List<LyricLine> parseLyrics(String source, {String? translation}) {
  String primarySource = source;
  String? translationSource = translation;
  if (translationSource == null) {
    final split = source.indexOf(_translationSeparator);
    if (split >= 0) {
      primarySource = source.substring(0, split);
      translationSource = source.substring(split + _translationSeparator.length);
    }
  }

  final lines = _parseSingleTrack(primarySource);
  if (lines.isEmpty ||
      lines.first.time == null ||
      translationSource == null ||
      translationSource.trim().isEmpty) {
    return lines;
  }

  final translations = _parseSingleTrack(translationSource);
  if (translations.isEmpty || translations.first.time == null) {
    return lines;
  }

  // Only attach translations that actually provide Chinese text differing
  // from the original line (foreign-language songs with Chinese translations).
  final assigned = List<String?>.filled(lines.length, null);
  const maxDriftMs = 350;

  for (final translated in translations) {
    final time = translated.time;
    final text = translated.text.trim();
    if (time == null || text.isEmpty || !_hanPattern.hasMatch(text)) continue;

    int match = -1;
    int bestDiff = maxDriftMs + 1;
    for (var i = 0; i < lines.length; i++) {
      if (assigned[i] != null) continue;
      final lineTime = lines[i].time;
      if (lineTime == null) continue;
      final diff = (lineTime.inMilliseconds - time.inMilliseconds).abs();
      if (diff == 0) {
        match = i;
        break;
      }
      if (diff <= maxDriftMs && diff < bestDiff) {
        bestDiff = diff;
        match = i;
      }
    }
    if (match < 0) continue;
    if (_normalizeLyric(lines[match].text) == _normalizeLyric(text)) continue;
    assigned[match] = text;
  }

  if (!assigned.any((item) => item != null)) return lines;
  return [
    for (var i = 0; i < lines.length; i++)
      assigned[i] == null
          ? lines[i]
          : LyricLine(
              lines[i].time,
              lines[i].text,
              translation: assigned[i],
            ),
  ];
}

int activeLyric(List<LyricLine> lines, Duration position) {
  if (lines.isEmpty || lines.first.time == null) return -1;
  int low = 0, high = lines.length;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (lines[mid].time! <= position) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low - 1;
}
