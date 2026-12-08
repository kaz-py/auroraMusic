import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';
import 'package:aurora_music/features/lyrics/domain/lyrics_models.dart';

/// LRC parsing, result construction and timing helpers for lyrics.
class LyricsFormat {
  static final _tag = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final _offsetTag = RegExp(
    r'\[offset:\s*([+-]?\d+)\s*\]',
    caseSensitive: false,
  );

  static List<LyricLine> parseLrc(String input) {
    final out = <LyricLine>[];
    final rows = input.split(RegExp(r'\r?\n'));
    var offset = 0;
    for (final row in rows) {
      final off = _offsetTag.firstMatch(row);
      if (off != null) offset = int.tryParse(off.group(1)!) ?? 0;
    }
    for (final row in rows) {
      if (_offsetTag.hasMatch(row)) continue;
      final tags = _tag
          .allMatches(row)
          .where((t) => (int.tryParse(t.group(2)!) ?? 60) < 60)
          .toList();
      if (tags.isEmpty) continue;
      final lyric = row
          .replaceAll(_tag, '')
          .replaceAll(
            RegExp(r'<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>'),
            '',
          ) // Enhanced LRC
          .trim();
      if (lyric.isEmpty) continue;
      for (final tag in tags) {
        final fraction = (tag.group(3) ?? '0').padRight(3, '0').substring(0, 3);
        final millis =
            (int.tryParse(tag.group(1)!) ?? 0) * 60000 +
            (int.tryParse(tag.group(2)!) ?? 0) * 1000 +
            (int.tryParse(fraction) ?? 0) +
            offset;
        out.add(
          LyricLine(Duration(milliseconds: millis.clamp(0, 1 << 40)), lyric),
        );
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  static LyricsResult result(
    String content,
    String source,
    LyricsConfidence confidence, {
    bool allowSync = true,
  }) {
    final lines = allowSync ? parseLrc(content) : const <LyricLine>[];
    if (lines.isNotEmpty) {
      return LyricsResult(
        LyricsKind.synced,
        lines: lines,
        source: source,
        confidence: confidence,
      );
    }
    // No reliable sync: plain text without timestamp marks.
    final text = content
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(_tag, '').trim())
        .where(
          (l) => !RegExp(r'^\[[a-z]+:.*\]$', caseSensitive: false).hasMatch(l),
        )
        .join('\n')
        .trim();
    return text.isEmpty
        ? const LyricsResult(LyricsKind.notFound)
        : LyricsResult(
            LyricsKind.plain,
            text: text,
            source: source,
            confidence: confidence,
          );
  }

  static String serialize(LyricsResult r) {
    if (r.kind == LyricsKind.synced) {
      String ts(Duration d) {
        final ms = d.inMilliseconds;
        return '[${(ms ~/ 60000).toString().padLeft(2, '0')}:${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}.${((ms % 1000) ~/ 10).toString().padLeft(2, '0')}]';
      }

      return r.lines.map((l) => '${ts(l.at)}${l.text}').join('\n');
    }
    return r.text;
  }

  /// Spreads the lines of an untimed lyric across the track (skipping the first
  /// and last 6 %). Without a duration there is nothing to spread.
  static List<LyricLine> spreadLines(String text, Duration total) {
    final rows = [
      for (final r in text.split(RegExp(r'\r?\n')))
        if (r.trim().isNotEmpty) r.trim(),
    ];
    if (rows.isEmpty || total <= Duration.zero) return const [];
    final ms = total.inMilliseconds;
    return [
      for (var i = 0; i < rows.length; i++)
        LyricLine(
          Duration(
            milliseconds: (ms * .06 + ms * .88 * i / rows.length).round(),
          ),
          rows[i],
        ),
    ];
  }

  /// Non-empty rows of an untimed lyric (the same rows that get aligned).
  static List<String> plainRows(String text) => [
    for (final row in text.split(RegExp(r'\r?\n')))
      if (row.trim().isNotEmpty) row.trim(),
  ];

  static LyricsResult applyAdjust(LyricsResult raw, LyricsAdjust adjust) {
    final starts = adjust.startsMs;
    LyricsResult build(List<LyricLine> lines) => LyricsResult(
      LyricsKind.synced,
      lines: lines,
      text: raw.text,
      source: raw.source,
      confidence: raw.confidence,
      fromCache: raw.fromCache,
    );
    if (raw.kind == LyricsKind.plain) {
      final rows = plainRows(raw.text);
      if (starts == null || starts.length != rows.length) return raw;
      return build([
        for (var i = 0; i < rows.length; i++)
          LyricLine(Duration(milliseconds: starts[i]), rows[i]),
      ]);
    }
    if (starts != null && starts.length == raw.lines.length) {
      return build([
        for (var i = 0; i < starts.length; i++)
          LyricLine(Duration(milliseconds: starts[i]), raw.lines[i].text),
      ]);
    }
    final shift = adjust.shiftMs ?? 0;
    if (shift == 0) return raw;
    return build([
      for (final line in raw.lines)
        LyricLine(
          Duration(
            milliseconds: (line.at.inMilliseconds + shift).clamp(0, 1 << 30),
          ),
          line.text,
        ),
    ]);
  }
}
