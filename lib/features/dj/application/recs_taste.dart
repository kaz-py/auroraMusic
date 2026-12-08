import 'dart:typed_data';

import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/suggestions_models.dart';

/// Weighted average of profiles (each vector is already normalized, so nobody
/// dominates by having more history); ignores empty or non-positive profiles.
TasteProfile combineTasteProfiles(List<ParticipantTaste> parts) {
  final vector = Float32List(djVectorDims);
  final features = <String, double>{};
  for (final p in parts) {
    if (p.weight <= 0 || p.profile.isEmpty) continue;
    for (var i = 0; i < djVectorDims; i++) {
      vector[i] += p.weight * p.profile.vector[i];
    }
    final total = p.profile.features.values.fold<double>(
      0,
      (s, v) => s + v.abs(),
    );
    if (total == 0) continue;
    p.profile.features.forEach(
      (k, v) => features.update(
        k,
        (s) => s + p.weight * v / total,
        ifAbsent: () => p.weight * v / total,
      ),
    );
  }
  return TasteProfile(djNormalize(vector), features);
}

/// Strongest feature keys of the profile with the given prefix
/// (`a:` artists, `g:` genres), from highest to lowest weight.
List<String> tasteTop(TasteProfile profile, String prefix, int count) =>
    recsFeatureTop(profile.features, prefix, count);

/// Strongest feature keys in a feature map, from highest to lowest weight.
List<String> recsFeatureTop(
  Map<String, double> features,
  String prefix,
  int count,
) {
  final entries =
      features.entries
          .where((e) => e.key.startsWith(prefix) && e.value > 0)
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in entries.take(count)) e.key.substring(prefix.length)];
}
