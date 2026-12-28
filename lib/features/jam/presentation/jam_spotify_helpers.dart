import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/sources/application/spotify_metadata_provider.dart';
import 'package:aurora_music/features/sources/application/spotify_recs.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/features/jam/presentation/spotify_auto_add.dart';
import 'package:aurora_music/features/import/presentation/spotify_match_dialog.dart';

/// Builds the Spotify → YouTube auto-matcher. Without InnerTube it falls back
/// to the manual dialog ([showManual]).
SpotifyAutoAdder buildSpotifyAutoAdder({
  required AppController Function() app,
  required ScaffoldMessengerState? Function() messenger,
  required JamController? Function() jam,
  required Future<void> Function(Track track, Track? replacing) showManual,
}) {
  final source = app().source;
  return SpotifyAutoAdder(
    matcher: source is InnerTubeSource
        ? YoutubeMatcher(
            search: (q, k) => source.searchPage(q, k).then((p) => p.tracks),
          )
        : null,
    save: (spotify, match, {next = false}) =>
        app().importSpotifyMetadataMatch(spotify, match, next: next),
    playSeed: (spotify, match, {context, extras}) =>
        app().playSpotifySeed(spotify, match, context: context, extras: extras),
    moreFromArtist: source is InnerTubeSource
        ? (seed) => ProviderSpotifyCatalog(
            SpotifyMetadataProvider(),
          ).artistTopTracks(djPrimaryArtist(seed))
        : null,
    queueLength: () => app().queue.length,
    unqueue: (id) {
      final i = app().queue.lastIndexWhere((q) => q.id == id);
      if (i >= 0) app().removeFromQueue(i);
    },
    manual: (track, {replacing}) => showManual(track, replacing),
    messenger: messenger,
    jam: jam,
  );
}

/// Manual Spotify match for a track, optionally replacing an existing queue
/// entry.
Future<void> showSpotifyManualMatch(
  BuildContext context,
  AppController controller,
  SpotifyAutoAdder adder,
  Track track,
  Track? replacing,
) => SpotifyMatchDialog.show(
  context,
  track: track,
  saveLabel: 'Añadir a la cola',
  playLabel: 'Reproducir',
  onSearch: () => controller.findSpotifyMatches(track),
  onSave: (match, {required play}) async {
    final ok = await controller.importSpotifyMetadataMatch(
      track,
      match,
      play: play,
    );
    if (ok && replacing != null && replacing.id != match.id) {
      adder.unqueue(replacing.id);
    }
    return ok;
  },
);
