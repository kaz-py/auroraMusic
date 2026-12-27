import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aurora_music/bridge/api/dj.dart' as rust;
import 'package:aurora_music/core/models.dart';

/// Flutter-free DJ primitives shared by the ranker, the eval tool and the app.

/// Dimensions of the v1 feature-hashed embedding.
const djVectorDims = 256;

/// MMR lambda used by default (1 = relevance only, 0 = diversity only).
const djMmrLambda = 0.7;

/// User setting range: diversity = 1 - MMR lambda.
const djDefaultDiversity = 1 - djMmrLambda;
const djMaxDiversity = 0.8;

/// Primary and collaborating artists of a credit string.
List<String> djArtists(String artist) => rust.djArtists(artist: artist);

/// Main artist (empty when the credit string has no usable name).
String djPrimaryArtist(Track track) =>
    djArtists(track.artist).firstOrNull ?? '';

/// L2-normalizes [vector] in place and returns it.
Float32List djNormalize(Float32List vector) {
  var norm = 0.0;
  for (final value in vector) {
    norm += value * value;
  }
  if (norm == 0) return vector;
  norm = math.sqrt(norm);
  for (var i = 0; i < vector.length; i++) {
    vector[i] /= norm;
  }
  return vector;
}

double djCosine(List<double> a, List<double> b) {
  if (a.length != b.length) return 0;
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return na == 0 || nb == 0 ? 0 : dot / math.sqrt(na * nb);
}

/// v1 embedding (feature hashing). Kept for the compatibility helper and the
/// offline evaluation; the live DJ ranks with v2.
Float32List embedDjTrack(Track track) =>
    rust.djEmbedTrack(track: rustTrack(track));

rust.DjTrack rustTrack(Track track) => rust.DjTrack(
  artist: track.artist,
  title: track.title,
  album: track.album,
  genres: track.genres,
);

/// Where a candidate came from; the mix weights the source buckets.
enum RecBucket { similar, adjacent, discovery, radio, fmtracker }

/// A candidate with its source reason, prior and bucket.
class DjCandidate {
  const DjCandidate(
    this.track,
    this.reason, {
    this.prior = 0,
    this.bucket = RecBucket.similar,
    this.library = false,
  });
  final Track track;
  final String reason;
  final RecBucket bucket;

  /// Source rank prior in [0, 1]; earlier in its list is better.
  final double prior;

  /// True when the candidate comes from the user's own library. Library
  /// candidates may enter the relaxed ladder; external ones never do.
  final bool library;
}
