import 'dart:math' as math;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';

/// FMTracker recommends unheard tracks based on the connected profile.
/// Cada pista se empareja con YouTube vía [matcher]. El prior es bajo
/// (0,4 × confianza): el perfil local manda. Todo fallo devuelve lista vacía y
/// el DJ sigue con lo local; el filtro de coherencia y la memoria
/// anti-repetición los aplica el SuggestionsApi.
class FmTrackerRecsSource {
  FmTrackerRecsSource({
    required this.client,
    required this.matcher,
    required this.enabled,
    required this.readSession,
    DateTime Function()? clock,
    this.maxMatches = 6,
  }) : _now = clock ?? DateTime.now;

  final FmTrackerClient client;
  final YoutubeMatcher matcher;

  /// Interruptor del usuario y sesión presente.
  final bool Function() enabled;
  final Future<String?> Function() readSession;
  final int maxMatches;
  final DateTime Function() _now;
  DateTime? _blockedUntil;

  RecSource get source => RecSource(RecBucket.fmtracker, fetch);

  Track _track(FmTrack t) => Track(
    id: 'fmtracker:${t.artist}|${t.title}',
    title: t.title,
    artist: t.artist,
  );

  Future<List<DjCandidate>> fetch(SessionContext ctx, int want) async {
    try {
      if (!enabled()) return const [];
      final blocked = _blockedUntil;
      if (blocked != null && _now().isBefore(blocked)) return const [];
      final token = await readSession();
      if (token == null || !enabled()) return const [];
      final pool = [...await client.recommendations(token)]
        ..removeWhere(
          (t) => ctx.skippedArtists.contains(djPrimaryArtist(_track(t))),
        )
        ..shuffle(math.Random(ctx.seed));
      if (!enabled()) return const [];
      final limit = math.min(want, maxMatches);
      final out = <DjCandidate>[];
      // De tres en tres para no saturar la búsqueda de YouTube Music.
      for (var i = 0; i < pool.length && out.length < limit; i += 3) {
        final batch = pool.skip(i).take(3).toList();
        final matches = await Future.wait([
          for (final t in batch)
            matcher.match(_track(t)).catchError((_) => null),
        ]);
        for (final m in matches) {
          if (m == null) continue; // sin coincidencia fiable en YouTube
          out.add(
            DjCandidate(
              m.track,
              'Recomendado por FMTracker',
              prior: 0.4 * m.confidence,
              bucket: RecBucket.fmtracker,
            ),
          );
        }
      }
      return out.take(limit).toList();
    } on FmTrackerException catch (e) {
      if (e.rateLimited) {
        _blockedUntil = _now().add(e.retryAfter ?? const Duration(minutes: 1));
      }
      return const [];
    } on Object {
      return const []; // el mensaje podría llevar datos de red; no se propaga
    }
  }
}
