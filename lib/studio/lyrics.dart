import 'dart:convert';

const _translationSeparator = '\n\u001eAONIA_TLYRIC\u001e\n';
final _hanPattern = RegExp(r'[\u4e00-\u9fff]');
final _whitespacePattern = RegExp(r'\s+');
final _punctuation = RegExp(r'^[\p{P}\s]+$', unicode: true);
final _credit = RegExp(
  r'^(?:作词|作曲|编曲|女声|男声|制作人|音频编辑|混音母带|混音|母带|封面|统筹|企划|推广|监制|出品人|录音|和声)\s*[:：]',
);

/// A syllable or word as timed by the lyric source. A word can include
/// punctuation and spaces, so joining the original strings preserves shaping.
class LyricWord {
  const LyricWord(this.text, this.startMs, this.durationMs);
  final String text;
  final int startMs, durationMs;
}

class LyricLine {
  const LyricLine(
    this.time,
    this.text, {
    this.translation,
    this.words = const [],
  });
  final Duration? time;
  final String text;
  final String? translation;
  final List<LyricWord> words;

  /// Last word that has started. Negative one represents the lead-in.
  int wordAt(int positionMs) {
    int low = 0, high = words.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (words[mid].startMs <= positionMs) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low - 1;
  }
}

/// Packs an original lyric document together with an optional Chinese
/// translation (`tlyric`) while keeping untranslated lyrics completely unchanged.
String encodeLyricSource(String primary, [String translation = '']) {
  if (translation.trim().isEmpty) return primary;
  return '$primary$_translationSeparator$translation';
}

/// Returns true when [lines] contain at least one matched Chinese translation.
bool hasChineseTranslation(List<LyricLine> lines) => lines.any(
  (line) => line.translation != null && line.translation!.isNotEmpty,
);

String _normalizeLyric(String text) =>
    text.trim().replaceAll(_whitespacePattern, ' ').toLowerCase();

bool _isJsonMetadataLine(String row) {
  final trimmed = row.trim();
  if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return false;
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) return false;
    // NetEase structured credit/metadata lines use {"c":[...]} with optional
    // "t" timestamp (instrumental tracks such as "⚉" omit "t" completely).
    return decoded['c'] is List ||
        (decoded.containsKey('t') && decoded.containsKey('c'));
  } on FormatException {
    return false;
  }
}

List<LyricLine> _parseSingleTrack(String source) {
  final timestamp = RegExp(r'\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
  final yrc = RegExp(r'^\[(\d+),(\d+)\]');
  final wordStamp = RegExp(r'\((\d+),(\d+),\d+\)');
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
      final body = row.trim().substring(wordLine.end);
      final text = body.replaceAll(wordStamp, '').trim();
      final time = int.tryParse(wordLine[1]!);
      if (text.isNotEmpty && time != null) {
        final stamps = wordStamp.allMatches(body).toList();
        final span = int.tryParse(wordLine[2]!) ?? 0;
        // Some karaoke files encode positions relative to the line. YRC uses
        // absolute song time, including lead-ins before the first syllable.
        final relative =
            time > 0 &&
            stamps.isNotEmpty &&
            int.tryParse(stamps.first[1]!) == 0;
        final words = <LyricWord>[];
        for (var i = 0; i < stamps.length; i++) {
          final stamp = stamps[i];
          final raw = int.tryParse(stamp[1]!);
          final start = raw == null ? null : (relative ? time + raw : raw);
          final length = int.tryParse(stamp[2]!);
          if (start == null ||
              length == null ||
              start < time ||
              (span > 0 && start > time + span) ||
              (words.isNotEmpty && start - offset < words.last.startMs)) {
            words.clear();
            break;
          }
          final end = i + 1 < stamps.length ? stamps[i + 1].start : body.length;
          var segment = body.substring(stamp.end, end);
          if (i == 0) segment = segment.trimLeft();
          if (i == stamps.length - 1) segment = segment.trimRight();
          if (segment.isNotEmpty) {
            // Some YRC tracks assign the whole instrumental outro to a
            // closing bracket. Preserve its onset, not a prolonged glow.
            final trailingMark =
                i == stamps.length - 1 &&
                length > 2000 &&
                _punctuation.hasMatch(segment);
            words.add(
              LyricWord(segment, start - offset, trailingMark ? 0 : length),
            );
          }
        }
        // Fall back to line timing if any untimed prefix would be lost.
        timed.add(
          LyricLine(
            Duration(milliseconds: time < offset ? 0 : time - offset),
            text,
            words: words.map((word) => word.text).join() == text
                ? List.unmodifiable(words)
                : const [],
          ),
        );
      }
      continue;
    }
    if (_isJsonMetadataLine(row)) continue;
    final text = row.replaceAll(timestamp, '').replaceAll(metadata, '').trim();
    if (text.isEmpty) continue;
    final stamps = timestamp.allMatches(row);
    if (stamps.isEmpty) plain.add(LyricLine(null, text));
    for (final stamp in stamps) {
      final millis =
          (int.parse(stamp[1]!) * 60 + int.parse(stamp[2]!)) * 1000 +
          int.parse((stamp[3] ?? '').padRight(3, '0')) -
          offset;
      timed.add(
        LyricLine(Duration(milliseconds: millis < 0 ? 0 : millis), text),
      );
    }
  }
  if (timed.isEmpty) return plain;
  timed.sort((left, right) => left.time!.compareTo(right.time!));
  // Treat a rapid opening credit roll like structured credits. Keep standalone
  // cues, ordinary introductions and all timestamps of the sung lines intact.
  var credits = 0;
  while (credits < timed.length) {
    final line = timed[credits];
    if (line.time!.inMilliseconds > 5000 ||
        line.words.isNotEmpty ||
        !_credit.hasMatch(line.text) ||
        (credits > 0 &&
            (line.time! - timed[credits - 1].time!).inMilliseconds > 400)) {
      break;
    }
    credits++;
  }
  if (credits >= 3 && credits < timed.length) {
    timed.removeRange(0, credits);
  }
  return timed;
}

List<LyricLine> parseLyrics(String source, {String? translation}) {
  String primarySource = source;
  String? translationSource = translation;
  if (translationSource == null) {
    final split = source.indexOf(_translationSeparator);
    if (split >= 0) {
      primarySource = source.substring(0, split);
      translationSource = source.substring(
        split + _translationSeparator.length,
      );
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
              words: lines[i].words,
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
