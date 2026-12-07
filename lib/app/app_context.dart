import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../audio/equalizer_controller.dart';
import '../core/audio_backend.dart';
import '../core/source_backend.dart';
import '../discord/discord_presence.dart';
import '../dj/artist_graph.dart';
import '../lastfm/lastfm_service.dart';
import '../lastfm/lastfm_stats.dart';
import '../library/library_database.dart';
import '../sources/innertube_source.dart';
import 'app_state.dart';

/// Everything a collaborator needs: the shared state, the long-lived services
/// and a way to notify the controller listeners.
class AppContext {
  AppContext({
    required this.state,
    required this.audio,
    required this.source,
    required this.database,
    required this.preferences,
    required this.supportDirectory,
    required this.lastfm,
    required this.discord,
    required this.eq,
    required this.notify,
  });

  final AppState state;
  final AudioBackend audio;
  final SourceBackend source;
  final LibraryDatabase database;
  final SharedPreferences preferences;
  final Directory supportDirectory;
  final LastfmService? lastfm;
  final DiscordPresence discord;
  final EqualizerController eq;
  final void Function() notify;

  /// Artist neighborhood (YouTube Music, Last.fm and co-listening in the radio)
  /// with genre tags; used by the engine, the queue and the DJ.
  late final ArtistGraph artistGraph = ArtistGraph(
    preferences: preferences,
    youtubeRelated: switch (source) {
      final InnerTubeSource s => s.relatedArtists,
      _ => null,
    },
    lastfmSimilar: lastfm == null
        ? null
        : (a) async => lastfm!.active
              ? lastfm!.client.similarArtists(a)
              : throw StateError('Last.fm inactivo'),
    lastfmTags: lastfm == null
        ? null
        : (a) async => lastfm!.active
              ? lastfm!.client.artistTopTags(a)
              : throw StateError('Last.fm inactivo'),
  );

  /// Removes the exception prefix so user-facing messages stay clean.
  String plain(Object exception) => exception.toString().replaceFirst(
    RegExp(r'^(Exception|StateError|Bad state):\s*'),
    '',
  );

  /// Stores a plain message in [AppState.error] and refreshes listeners.
  void report(Object exception) {
    state.error = plain(exception);
    notify();
  }
}
