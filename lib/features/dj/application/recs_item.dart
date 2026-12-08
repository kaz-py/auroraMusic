import 'dart:typed_data';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/recs_coherence.dart';

/// Candidate plus its embedding and derived artist, genre and decade.
class RecsItem {
  RecsItem(this.candidate, this.vector)
    : artist = djPrimaryArtist(candidate.track),
      genre = recsGenre(candidate.track),
      decade = djDecade(candidate.track);
  final DjCandidate candidate;
  final Float32List vector;
  final String artist;
  final String? genre;
  final int? decade;
  List<double> rel = const [];
  double mean = 0;
  double group = 0;
  Track get track => candidate.track;
}
