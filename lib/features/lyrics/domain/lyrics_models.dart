import 'package:aurora_music/features/lyrics/domain/lyrics_match.dart';

enum LyricsKind { synced, plain, instrumental, notFound }

class LyricLine {
  const LyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

/// Timing correction for a track's lyrics.
class LyricsAdjust {
  const LyricsAdjust({
    required this.source,
    this.shiftMs,
    this.startsMs,
    this.tried = false,
  });

  /// `duration` (length difference) or `audio` (measured with Whisper).
  final String source;

  /// Constant offset (ms) added to the lyric timings.
  final int? shiftMs;

  /// Start time (ms) of every line; replaces the lyric timings.
  final List<int>? startsMs;

  /// Measuring the audio already failed without a reliable result: do not retry.
  final bool tried;

  /// Measured from the audio: no need to analyze it again.
  bool get settled => source == 'audio' || tried;

  factory LyricsAdjust.fromJson(Map<dynamic, dynamic> json) => LyricsAdjust(
    source: '${json['source']}',
    shiftMs: (json['shiftMs'] as num?)?.toInt(),
    startsMs: (json['startsMs'] as List?)
        ?.map((e) => (e as num).toInt())
        .toList(),
    tried: json['tried'] == true,
  );

  Map<String, Object?> toJson() => {
    'source': source,
    if (shiftMs != null) 'shiftMs': shiftMs,
    if (startsMs != null) 'startsMs': startsMs,
    if (tried) 'tried': true,
  };
}

class LyricsResult {
  const LyricsResult(
    this.kind, {
    this.lines = const [],
    this.text = '',
    this.source = '',
    this.confidence = LyricsConfidence.medium,
    this.fromCache = false,
  });
  final LyricsKind kind;
  final List<LyricLine> lines;
  final String text;

  /// Readable origin: «LRCLIB», «lyrics.ovh», «Archivo local».
  final String source;
  final LyricsConfidence confidence;

  /// Comes from the local cache (slow network or offline): shown as «saved».
  final bool fromCache;

  LyricsResult asCached() => LyricsResult(
    kind,
    lines: lines,
    text: text,
    source: source,
    confidence: confidence,
    fromCache: true,
  );
}

/// Candidate lyric from a manual search («Buscar otra letra»).
class LyricsCandidate {
  const LyricsCandidate({
    required this.title,
    required this.artist,
    required this.album,
    required this.seconds,
    required this.content,
    required this.synced,
    required this.score,
    this.source = 'LRCLIB',
  });
  final String title;
  final String artist;
  final String album;
  final int seconds;
  final String content;
  final bool synced;
  final double score;
  final String source;
}

typedef LyricsQuery = ({
  String artist,
  String title,
  String album,
  int seconds,
});
