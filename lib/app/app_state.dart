import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/online_status.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/dj_feedback.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/import/application/spotify_link_import.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/features/playback/application/stream_orchestrator.dart';

/// Colors used by the accent palette and as the neutral fallback.
abstract final class AppPalette {
  static const Color defaultAccent = Color(0xffe86927);

  static const Map<String, Color> accentColors = {
    'terracotta': Color(0xffc45c2b),
    'amber': Color(0xffa66b00),
    'forest': Color(0xff28734a),
    'purple': Color(0xff7047a3),
  };
}

/// Mutable state shared by the app controller collaborators.
///
/// It is a plain data holder: no behavior lives here so collaborators can read
/// and write the same fields without a hidden service locator.
class AppState {
  static Set<String> noFollowedArtists() => const {};

  /// A stream that errors before this much playback "never opened".
  static const Duration openFailureWindow = Duration(seconds: 5);

  /// Upper bound for skipping streams that never started.
  static const int maxOpenFailureSkips = 3;

  /// How many times an expired stream is retried before advancing.
  static const int maxStreamRecoveryAttempts = 1;

  /// Short message shown when the suggestion engine is not responding.
  static const String engineDownNotice = 'el motor de sugerencias no responde';

  // Lifecycle and status flags.
  bool disposed = false;
  bool ready = false;
  bool audioInitialized = false;
  bool busy = false;
  bool searching = false;
  bool diagnosing = false;
  bool sessionBusy = false;
  bool configuringDownloadDirectory = false;
  bool clearingPlaybackCache = false;
  String? playbackCacheMessage;
  String? error;
  String? diagnostics;

  // Library.
  List<Track> tracks = [];
  List<Track> searchResults = [];
  List<Track> discoveredRecommendations = [];
  bool discoveringRecommendations = false;
  String? recommendationDiscoveryError;
  String? personalDjError;
  DjFilters djFilters = const DjFilters();
  String searchQuery = '';
  SearchKind searchKind = SearchKind.songs;
  List<SearchEntry> searchEntries = [];
  String? searchContinuation;
  bool searchLoadingMore = false;
  String? searchError;
  SearchEntry? searchDetail;
  List<Track> searchDetailTracks = [];
  bool searchDetailLoading = false;
  String? searchDetailError;
  List<Track> recentTracks = [];
  List<MusicPlaylist> playlists = [];
  List<DownloadJob> downloads = [];
  Set<String> favoriteIds = {};
  List<Track> queue = [];
  int queueIndex = -1;
  bool shuffle = false;

  /// Autoplay: with the queue exhausted, suggestions from the local engine are
  /// appended.
  bool autoRefill = true;

  /// Tracks that autoplay added (shown as "Sugerida" in the queue).
  final Set<String> autoAddedIds = {};

  /// Tracks the user queued by hand ("Añadir a la cola", "A continuación").
  /// They survive a Spotify seed; everything else that comes in is replaced.
  final Set<String> manualQueuedIds = {};

  int seedGeneration = 0;
  Future<void>? refillFuture;
  SuggestionsApi? suggestionsApi;
  int engineFailures = 0;
  DateTime? engineRetryAt;

  /// Maximum time to wait for the engine before falling back to local tracks.
  Duration refillEngineTimeout = const Duration(seconds: 12);

  // Playback settings.
  RepeatMode repeat = RepeatMode.off;
  bool experimentalProgressivePlayback = false;
  bool adaptiveColors = true;
  String accentPalette = 'automatic';
  bool reducedMotion = false;
  ThemeMode themeMode = ThemeMode.dark;

  /// 'atelier' (default), 'modern', 'brasa' or 'slush'.
  String themeKind = 'modern';
  AudioQuality audioQuality = AudioQuality.high;
  String profileName = '';
  Uint8List? profileAvatar;
  Color accentColor = AppPalette.defaultAccent;
  Timer? sleepTimer;
  DateTime? sleepEnd;
  bool sleepAtTrackEnd = false;

  // Generation counters invalidate in-flight async work.
  int playGeneration = 0;
  int recoveryGeneration = 0;
  int searchGeneration = 0;
  int searchDetailGeneration = 0;
  int recommendationDiscoveryGeneration = 0;
  int personalDjGeneration = 0;
  bool personalDjActive = false;
  bool personalDjIncludeDiscovery = true;
  Set<String> personalDjSeenKeys = {};
  Future<void>? personalDjRefillTask;
  List<DjEvent> djEvents = [];
  final Set<String> djUsedQueries = {};
  final Set<String> djEmbeddedIds = {};

  /// Short Spanish reason for each track the DJ queued in this session.
  final Map<String, String> personalDjReasons = {};

  bool processingDownloads = false;
  Future<void>? downloadWorker;
  final Completer<void> closed = Completer<void>();
  String? loadedTrackId;
  String? loadedAudioInput;
  String? pendingResolveVideoId;
  String? prefetchKey;
  bool prefetching = false;
  Duration resumePosition = Duration.zero;
  final Random random = Random();
  final List<int> shuffleHistory = [];
  final Set<int> shufflePlayed = {};
  DateTime lastSnapshot = DateTime.fromMillisecondsSinceEpoch(0);
  bool recovering = false;
  bool playIntent = false;
  bool jamPlaybackActive = false;
  bool spotifyEnabled = false;
  bool switchingToSpotify = false;
  bool get localPlaybackBlocked =>
      jamPlaybackActive || spotifyEnabled || switchingToSpotify;
  bool usingRemote = false;
  String? recoveryTrackId;
  String? recoverableRemoteTrackId;
  int expiryRetries = 0;
  Duration recoveryProgressPosition = Duration.zero;

  Track? jamNowPlaying;
  int jamPartySize = 0;
  String? jamSessionId;

  int failedSkips = 0;
  Track? pendingPlay;
  int pendingPlayGeneration = -1;
  int openFailureSkips = 0;
  bool autoAdvance = false;
  int? audioSig;
  DateTime lastAudioNotify = DateTime.fromMillisecondsSinceEpoch(0);
  String? playNextAnchorId;
  int playNextCount = 0;

  // Spotify import and matching.
  SpotifyLinkImporter? spotifyLinkImporter;
  YoutubeMatcher? importMatcher;
  bool spotifyMatchRun = false;

  /// Automatic matching of tracks imported from Spotify is running.
  bool spotifyMatching = false;
  int spotifyMatchDone = 0;
  int spotifyMatchTotal = 0;

  /// Called when a matching run finishes: how many matched out of how many.
  void Function(int matched, int total)? onSpotifyMatchFinished;

  void Function(Track track, String? playlist)? onTrackSaved;

  // Playlist photos: id -> path, stored in preferences.
  Map<String, String> playlistPhotos = {};

  // Optional services attached at startup.
  OnlineStatus? online;
  Set<String> Function() followedArtistKeys = noFollowedArtists;
  Future<void> Function(String name)? artistNavigator;

  // DJ configuration.
  DjMode djMode = DjMode.discover;
  double djDiversity = djDefaultDiversity;
  bool djArtistCooldown = true;

  // --- spotify import ---
  /// Result counters of the last Spotify matching pass.
  int spotifyImportFound = 0;
  int spotifyImportDoubtful = 0;
  int spotifyImportMissing = 0;

  // --- dj feedback ---
  DjFeedback djFeedback = DjFeedback.empty;
  List<String> djSeedArtists = const [];
}
