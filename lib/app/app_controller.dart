import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora_music/features/downloads/application/video_downloads_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:aurora_music/features/account/application/sync_service.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/dj_coordinator.dart';
import 'package:aurora_music/app/downloads_coordinator.dart';
import 'package:aurora_music/app/library_store.dart';
import 'package:aurora_music/app/playback_controller.dart';
import 'package:aurora_music/app/playback_lifecycle.dart';
import 'package:aurora_music/app/playlist_coordinator.dart';
import 'package:aurora_music/app/presence_coordinator.dart';
import 'package:aurora_music/app/queue_editing.dart';
import 'package:aurora_music/app/queue_engine.dart';
import 'package:aurora_music/app/search_coordinator.dart';
import 'package:aurora_music/app/session_store.dart';
import 'package:aurora_music/app/settings_coordinator.dart';
import 'package:aurora_music/app/spotify_coordinator.dart';
import 'package:aurora_music/app/tools_coordinator.dart';
import 'package:aurora_music/features/playback/application/equalizer_controller.dart';
import 'package:aurora_music/core/audio_backend.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/online_status.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/discord/application/discord_presence.dart';
import 'package:aurora_music/features/dj/application/ai_dj.dart';
import 'package:aurora_music/features/dj/application/artist_graph.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/features/dj/application/recommendations.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:aurora_music/features/import/application/spotify_link_import.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:aurora_music/features/lyrics/application/lyrics_auto_sync.dart';
import 'package:aurora_music/features/playback/application/stream_orchestrator.dart'
    show AudioQuality;

final controllerProvider = ChangeNotifierProvider<AppController>((ref) {
  throw StateError('Override controllerProvider at application startup.');
});

/// Thin facade over the app collaborators in `lib/app/`.
class AppController extends ChangeNotifier {
  AppController({
    required this.audio,
    required this.source,
    required this.database,
    required this.preferences,
    required this.supportDirectory,
    this.fmtracker,
    SpotifyConnect? spotifyConnect,
  }) : spotifyConnect = spotifyConnect ?? SpotifyConnect() {
    _state = AppState()
      ..spotifyEnabled = preferences.getBool('spotifyEnabled') ?? false;
    _context = AppContext(
      state: _state,
      audio: audio,
      source: source,
      database: database,
      preferences: preferences,
      supportDirectory: supportDirectory,
      fmtracker: fmtracker,
      discord: discord,
      eq: eq,
      notify: _notify,
    );
    _library = LibraryStore(_context);
    _sessions = SessionStore(_context);
    _playlists = PlaylistCoordinator(_context, _library);
    _presence = PresenceCoordinator(_context, _library);
    _engine = QueueEngine(_context, _library, _sessions);
    _settings = SettingsCoordinator(
      _context,
      pausePlayback: () => _playback.pausePlayback(),
    );
    _dj = DjCoordinator(
      _context,
      _library,
      _engine,
      _sessions,
      playCurrent: () => _playback.playCurrent(),
    );
    _lifecycle = PlaybackLifecycle(
      _context,
      _library,
      _sessions,
      _presence,
      _settings,
      playback: () => _playback,
      canonicalDownloadRoot: (path) => _downloads.canonicalDownloadRoot(path),
      loadPlaylistPhotos: _playlists.loadPhotos,
      listenScope: () => accounts?.profile?.id ?? '',
    );
    _playback = PlaybackController(
      _context,
      _library,
      _sessions,
      _engine,
      _dj,
      _settings,
      _lifecycle,
      (track) => _spotify.resolveAudioMatch(track),
    );
    _queue = QueueEditing(_context, _library, _sessions, _playback);
    _search = SearchCoordinator(_context, _engine);
    _spotify = SpotifyCoordinator(
      _context,
      _library,
      _sessions,
      _engine,
      _playback,
      _queue,
    );
    _downloads = DownloadsCoordinator(
      _context,
      _library,
      _lifecycle,
      _spotify.resolveAudioMatch,
    );
    _tools = ToolsCoordinator(_context);
  }

  /// Account and sync services (lib/account); null until main attaches them.
  AccountService? accounts;
  final listenClaim =
      ValueNotifier<({String uid, String name, int count, int generation})?>(
        null,
      );
  SyncService? sync;

  /// FMTracker scrobbling and optional recommendations (null = none).
  final FmTrackerService? fmtracker;
  final AudioBackend audio;
  final SourceBackend source;
  final LibraryDatabase database;
  final SharedPreferences preferences;
  final SpotifyConnect spotifyConnect;
  final Directory supportDirectory;

  /// Aligns lyrics with the audio; the desktop interface connects it.
  LyricsAutoSync? lyricsAutoSync;

  /// Local equalizer for this device (Jam does not sync it).
  late final VideoDownloadsController videoDownloads = VideoDownloadsController(
    source: source,
    supportDirectory: supportDirectory,
  );
  late final EqualizerController eq = EqualizerController(
    audio: audio,
    preferences: preferences,
  );

  final DiscordPresence discord = DiscordPresence();

  late final AppState _state;
  late final AppContext _context;
  late final LibraryStore _library;
  late final SessionStore _sessions;
  late final PlaylistCoordinator _playlists;
  late final PresenceCoordinator _presence;
  late final QueueEngine _engine;
  late final DjCoordinator _dj;
  late final SettingsCoordinator _settings;
  late final PlaybackLifecycle _lifecycle;
  late final PlaybackController _playback;
  late final QueueEditing _queue;
  late final SearchCoordinator _search;
  late final SpotifyCoordinator _spotify;
  late final DownloadsCoordinator _downloads;
  late final ToolsCoordinator _tools;

  static const Map<String, Color> accentPaletteColors = AppPalette.accentColors;

  void _notify() {
    if (!_state.disposed) notifyListeners();
  }

  /// Online cloud server reachable? Decides whether accounts, friends and the
  /// online Jam are used or Aurora stays local.
  OnlineStatus get online =>
      _state.online ??= OnlineStatus(preferences: preferences);

  @visibleForTesting
  set online(OnlineStatus value) => _state.online = value;

  /// Tracks followed (lib/follow); the interface connects them at startup.
  Set<String> Function() get followedArtistKeys => _state.followedArtistKeys;
  set followedArtistKeys(Set<String> Function() value) =>
      _state.followedArtistKeys = value;

  /// Set by the shell: switches to Search and opens the profile.
  Future<void> Function(String name)? get artistNavigator =>
      _state.artistNavigator;
  set artistNavigator(Future<void> Function(String name)? value) =>
      _state.artistNavigator = value;

  bool isNativePlayable(Track track) => _library.isNativePlayable(track);
  bool canMatchAudio(Track track) =>
      track.isPendingSpotifyMatch || _library.needsSharedMatch(track);

  bool get ready => _state.ready;
  set ready(bool value) => _state.ready = value;
  bool get busy => _state.busy;
  set busy(bool value) => _state.busy = value;
  bool get searching => _state.searching;
  set searching(bool value) => _state.searching = value;
  bool get diagnosing => _state.diagnosing;
  set diagnosing(bool value) => _state.diagnosing = value;
  bool get sessionBusy => _state.sessionBusy;
  set sessionBusy(bool value) => _state.sessionBusy = value;
  bool get configuringDownloadDirectory => _state.configuringDownloadDirectory;
  set configuringDownloadDirectory(bool value) =>
      _state.configuringDownloadDirectory = value;
  bool get clearingPlaybackCache => _state.clearingPlaybackCache;
  set clearingPlaybackCache(bool value) => _state.clearingPlaybackCache = value;
  String? get playbackCacheMessage => _state.playbackCacheMessage;
  set playbackCacheMessage(String? value) =>
      _state.playbackCacheMessage = value;

  String get downloadsDirectoryPath => _downloads.downloadsDirectoryPath;
  bool get canConfigureDownloadDirectory =>
      _downloads.canConfigureDownloadDirectory;
  bool get hasYouTubeSession => source.cookieFile != null;

  String? get error => _state.error;
  set error(String? value) => _state.error = value;
  String? get diagnostics => _state.diagnostics;
  set diagnostics(String? value) => _state.diagnostics = value;

  List<Track> get tracks => _state.tracks;
  set tracks(List<Track> value) => _state.tracks = value;
  List<Track> get searchResults => _state.searchResults;
  set searchResults(List<Track> value) => _state.searchResults = value;
  List<Track> get discoveredRecommendations => _state.discoveredRecommendations;
  set discoveredRecommendations(List<Track> value) =>
      _state.discoveredRecommendations = value;
  bool get discoveringRecommendations => _state.discoveringRecommendations;
  set discoveringRecommendations(bool value) =>
      _state.discoveringRecommendations = value;
  String? get recommendationDiscoveryError =>
      _state.recommendationDiscoveryError;
  set recommendationDiscoveryError(String? value) =>
      _state.recommendationDiscoveryError = value;
  String? get personalDjError => _state.personalDjError;
  set personalDjError(String? value) => _state.personalDjError = value;
  DjFilters get djFilters => _state.djFilters;

  String get searchQuery => _state.searchQuery;
  SearchKind get searchKind => _state.searchKind;
  set searchKind(SearchKind value) => _state.searchKind = value;
  List<SearchEntry> get searchEntries => _state.searchEntries;
  set searchEntries(List<SearchEntry> value) => _state.searchEntries = value;
  bool get searchLoadingMore => _state.searchLoadingMore;
  set searchLoadingMore(bool value) => _state.searchLoadingMore = value;
  String? get searchError => _state.searchError;
  set searchError(String? value) => _state.searchError = value;
  SearchEntry? get searchDetail => _state.searchDetail;
  set searchDetail(SearchEntry? value) => _state.searchDetail = value;
  List<Track> get searchDetailTracks => _state.searchDetailTracks;
  set searchDetailTracks(List<Track> value) =>
      _state.searchDetailTracks = value;
  bool get searchDetailLoading => _state.searchDetailLoading;
  set searchDetailLoading(bool value) => _state.searchDetailLoading = value;
  String? get searchDetailError => _state.searchDetailError;
  set searchDetailError(String? value) => _state.searchDetailError = value;
  bool get hasMoreSearchResults => _state.searchContinuation != null;
  List<String> get recentSearches => _search.recentSearches;

  List<Track> get recentTracks => _state.recentTracks;
  set recentTracks(List<Track> value) => _state.recentTracks = value;
  List<MusicPlaylist> get playlists => _state.playlists;
  set playlists(List<MusicPlaylist> value) => _state.playlists = value;
  List<DownloadJob> get downloads => _state.downloads;
  set downloads(List<DownloadJob> value) => _state.downloads = value;
  Set<String> get favoriteIds => _state.favoriteIds;
  set favoriteIds(Set<String> value) => _state.favoriteIds = value;
  List<Track> get queue => _state.queue;
  set queue(List<Track> value) => _state.queue = value;
  int get queueIndex => _state.queueIndex;
  set queueIndex(int value) => _state.queueIndex = value;
  bool get shuffle => _state.shuffle;
  set shuffle(bool value) => _state.shuffle = value;

  /// Autoplay: with the queue exhausted, suggestions from the local engine are
  /// appended.
  bool get autoRefill => _state.autoRefill;
  set autoRefill(bool value) => _state.autoRefill = value;

  /// Tracks that autoplay added (shown as "Sugerida" in the queue).
  Set<String> get autoAddedIds => _state.autoAddedIds;

  /// Tracks the user queued by hand ("Añadir a la cola", "A continuación").
  Set<String> get manualQueuedIds => _state.manualQueuedIds;

  ArtistGraph get artistGraph => _context.artistGraph;

  /// Shared recommendation engine with the Jam; created only once.
  SuggestionsApi get suggestionsApi => _engine.suggestionsApi;
  set suggestionsApi(SuggestionsApi api) => _engine.suggestionsApi = api;

  /// Taste profile of THIS device (never leaves the machine).
  ParticipantTaste get selfTaste => _engine.selfTaste;

  /// Maximum time to wait for the engine before falling back to local tracks.
  Duration get refillEngineTimeout => _state.refillEngineTimeout;
  set refillEngineTimeout(Duration value) => _state.refillEngineTimeout = value;

  RepeatMode get repeat => _state.repeat;
  set repeat(RepeatMode value) => _state.repeat = value;
  bool get experimentalProgressivePlayback =>
      _state.experimentalProgressivePlayback;
  set experimentalProgressivePlayback(bool value) =>
      _state.experimentalProgressivePlayback = value;
  bool get adaptiveColors => _state.adaptiveColors;
  set adaptiveColors(bool value) => _state.adaptiveColors = value;
  String get accentPalette => _state.accentPalette;
  set accentPalette(String value) => _state.accentPalette = value;
  double? get miniPlayerRadius =>
      preferences.getDouble('miniPlayerRadius')?.clamp(0.0, 32.0);
  bool get reducedMotion => _state.reducedMotion;
  set reducedMotion(bool value) => _state.reducedMotion = value;
  ThemeMode get themeMode => _state.themeMode;
  set themeMode(ThemeMode value) => _state.themeMode = value;

  /// 'atelier' (default), 'modern', 'brasa' or 'slush'.
  String get themeKind => _state.themeKind;
  set themeKind(String value) => _state.themeKind = value;
  AudioQuality get audioQuality => _state.audioQuality;
  set audioQuality(AudioQuality value) => _state.audioQuality = value;
  bool get discordPresence => _presence.discordPresence;
  String get profileName => _state.profileName;
  set profileName(String value) => _state.profileName = value;
  Uint8List? get profileAvatar => _state.profileAvatar;
  set profileAvatar(Uint8List? value) => _state.profileAvatar = value;
  Color get accentColor => _state.accentColor;
  set accentColor(Color value) => _state.accentColor = value;

  /// Short Spanish reason for each track the DJ queued in this session.
  Map<String, String> get personalDjReasons => _state.personalDjReasons;

  /// Observed skip/complete events, newest last (bounded to [djMaxEvents]).
  List<DjEvent> get djEvents => List.unmodifiable(_state.djEvents);

  Future<void> get closed => _state.closed.future;

  /// Jam owns the audio backend temporarily, without persisting its queue.
  bool get jamPlaybackActive => _state.jamPlaybackActive;

  bool get spotifyEnabled => _state.spotifyEnabled;

  Future<void> setSpotifyEnabled(
    bool enabled, {
    bool disconnect = false,
    bool leavePlaying = false,
  }) async {
    if (!enabled) {
      await spotifyConnect.release(leavePlaying: leavePlaying);
      if (disconnect) await spotifyConnect.session.disconnect();
    }
    if (enabled == spotifyEnabled || _state.switchingToSpotify) return;
    if (enabled) {
      await spotifyConnect.checkAccount();
      if (jamPlaybackActive) {
        throw const SpotifyException(
          'Sal de la Jam antes de cambiar a Spotify.',
        );
      }
    }
    _state.switchingToSpotify = enabled;
    try {
      if (enabled) await _playback.stopPlayback(keepPosition: true);
      if (!await preferences.setBool('spotifyEnabled', enabled)) {
        throw const SpotifyException(
          'No se pudo guardar el servicio predeterminado.',
        );
      }
      _state.spotifyEnabled = enabled;
    } finally {
      _state.switchingToSpotify = false;
    }
    _notify();
  }

  /// Track playing in the Jam (null until the first one loads).
  Track? get jamNowPlaying => _state.jamNowPlaying;

  /// What is really playing: the Jam track or the personal queue one.
  Track? get nowTrack => _playback.nowTrack;

  Track? get currentTrack => _playback.currentTrack;

  List<TrackRecommendation> get recommendations => _dj.recommendations;
  List<TrackRecommendation> get djPanelRecommendations =>
      _dj.panelRecommendations;
  bool get canDiscoverRecommendations => _dj.canDiscoverRecommendations;
  bool get personalDjActive => _dj.personalDjActive;
  bool get personalDjIncludeDiscovery => _dj.personalDjIncludeDiscovery;
  bool get canStartPersonalDj => _dj.canStartPersonalDj;

  DjMode get djMode => _dj.djMode;
  double get djDiversity => _dj.djDiversity;
  bool get djArtistCooldown => _dj.djArtistCooldown;
  String? get personalDjNextReason => _dj.personalDjNextReason;

  /// Automatic matching of tracks imported from Spotify is running.
  bool get spotifyMatching => _state.spotifyMatching;
  set spotifyMatching(bool value) => _state.spotifyMatching = value;
  int get spotifyMatchDone => _state.spotifyMatchDone;
  set spotifyMatchDone(int value) => _state.spotifyMatchDone = value;
  int get spotifyMatchTotal => _state.spotifyMatchTotal;
  set spotifyMatchTotal(int value) => _state.spotifyMatchTotal = value;

  /// Called when a matching run finishes: how many matched out of how many.
  void Function(int matched, int total)? get onSpotifyMatchFinished =>
      _state.onSpotifyMatchFinished;
  set onSpotifyMatchFinished(void Function(int matched, int total)? value) =>
      _state.onSpotifyMatchFinished = value;

  Duration? get sleepRemaining => _settings.sleepRemaining;

  /// Re-reads the library from the database (after syncing with the account).
  Future<void> reloadLibrary() async {
    _state.tracks = await database.readTracks();
    _state.favoriteIds = await database.readFavorites();
    _state.playlists = await database.readPlaylists();
    _playlists.loadPhotos();
    _state.recentTracks = _library.lookup(await database.readHistory());
    _notify();
  }

  Future<void> initialize({bool mediaControls = true}) =>
      _lifecycle.initialize(mediaControls: mediaControls);

  void clearError() {
    _state.error = null;
    _notify();
  }

  void setDiscordPresence(bool value) => _presence.setDiscordPresence(value);
  void setJamParty(String? sessionId, int size) =>
      _presence.setJamParty(sessionId, size);
  void setJamNowPlaying(Track? track) => _presence.setJamNowPlaying(track);
  Future<void> noteJamPlay(Track track) => _presence.noteJamPlay(track);

  void setAutoRefill(bool value) => _engine.setAutoRefill(value);

  double? djTrackAffinity(Track track) => _dj.djTrackAffinity(track);
  Future<void> setDjDiversity(double value) => _dj.setDjDiversity(value);
  Future<void> setDjArtistCooldown(bool value) =>
      _dj.setDjArtistCooldown(value);
  Future<void> setDjMode(DjMode mode) => _dj.setDjMode(mode);
  Future<List<Track>> rankForJam(List<Track> candidates, Track? current) =>
      _dj.rankForJam(candidates, current);
  Future<void> setDjFilters(DjFilters filters) => _dj.setDjFilters(filters);
  Future<void> refreshRecommendations() => _dj.refreshRecommendations();
  Future<void> discoverRecommendations() => _dj.discoverRecommendations();
  void cancelRecommendationDiscovery() => _dj.cancelRecommendationDiscovery();

  Future<bool> startDjSession({DjMode? mode, bool includeDiscovery = false}) =>
      _dj.startDjSession(mode: mode, includeDiscovery: includeDiscovery);
  Future<void> startPersonalDj({
    bool includeDiscovery = false,
    List<Track> seeds = const [],
  }) => _dj.startPersonalDj(includeDiscovery: includeDiscovery, seeds: seeds);
  void stopPersonalDj() => _dj.stopPersonalDj();
  void setPersonalDjIncludeDiscovery(bool value) =>
      _dj.setPersonalDjIncludeDiscovery(value);

  Future<void> search(String query, {SearchKind? kind}) =>
      _search.search(query, kind: kind);
  Future<void> setSearchKind(SearchKind kind) => _search.setSearchKind(kind);
  Future<void> loadMoreSearch() => _search.loadMoreSearch();
  void openArtist(String name) => _search.openArtist(name);
  Future<void> openArtistProfile(String name) =>
      _search.openArtistProfile(name);
  Future<void> openSearchEntry(SearchEntry? entry) =>
      _search.openSearchEntry(entry);
  Future<void> removeRecentSearch(String query) =>
      _search.removeRecentSearch(query);
  Future<void> clearRecentSearches() => _search.clearRecentSearches();

  Future<void> playTrack(
    Track track, {
    List<Track>? context,
    bool replaceQueue = true,
  }) =>
      _playback.playTrack(track, context: context, replaceQueue: replaceQueue);
  Future<void> playQueueAt(int index) => _playback.playQueueAt(index);
  Future<void> beginJamPlayback() => _playback.beginJamPlayback();
  Future<void> endJamPlayback() => _playback.endJamPlayback();
  Future<void> resumePlayback() => _playback.resumePlayback();
  Future<void> togglePlayback() => _playback.togglePlayback();
  Future<void> pausePlayback() => _playback.pausePlayback();
  Future<void> stopPlayback({bool keepDj = false}) =>
      _playback.stopPlayback(keepDj: keepDj);
  Future<void> seek(Duration position) => _playback.seek(position);
  Future<void> next({bool fromCompletion = false}) =>
      _playback.next(fromCompletion: fromCompletion);
  Future<void> previous() => _playback.previous();

  Future<void> persistSession() => _sessions.persistSession();
  Future<void> addToQueue(Track track) => _queue.addToQueue(track);
  Future<void> playNext(Track track) => _queue.playNext(track);
  Future<void> removeFromQueue(int index) => _queue.removeFromQueue(index);
  Future<void> reorderQueue(int oldIndex, int newIndex) =>
      _queue.reorderQueue(oldIndex, newIndex);
  void setShuffle(bool value) => _queue.setShuffle(value);
  void cycleRepeat() => _queue.cycleRepeat();
  set onTrackSaved(void Function(Track, String?)? callback) =>
      _state.onTrackSaved = callback;

  Future<void> toggleFavorite(Track track) => _queue.toggleFavorite(track);

  Future<void> createPlaylist(String name) => _playlists.createPlaylist(name);
  Future<void> savePlaylistCopy(String name, List<Track> shared) =>
      _playlists.savePlaylistCopy(name, shared);
  Future<void> renamePlaylist(MusicPlaylist playlist, String name) =>
      _playlists.renamePlaylist(playlist, name);
  Future<void> setPlaylistDescription(MusicPlaylist playlist, String text) =>
      _playlists.setPlaylistDescription(playlist, text);
  Future<void> deletePlaylist(MusicPlaylist playlist) =>
      _playlists.deletePlaylist(playlist);
  Future<void> setPlaylistPhoto(MusicPlaylist playlist, Uint8List? bytes) =>
      _playlists.setPlaylistPhoto(playlist, bytes);
  Future<String?> pickPlaylistPhoto(MusicPlaylist playlist) =>
      _playlists.pickPlaylistPhoto(playlist);
  Future<void> addToPlaylist(MusicPlaylist playlist, Track track) =>
      _playlists.addToPlaylist(playlist, track);
  Future<void> removeFromPlaylist(MusicPlaylist playlist, Track track) =>
      _playlists.removeFromPlaylist(playlist, track);
  Future<void> reorderPlaylist(
    MusicPlaylist playlist,
    int oldIndex,
    int newIndex,
  ) => _playlists.reorderPlaylist(playlist, oldIndex, newIndex);

  Future<void> clearPlaybackCache() => _tools.clearPlaybackCache();
  Future<void> importFiles() => _spotify.importFiles();
  Future<SpotifyLinkImport?> fetchSpotifyLink(String text) =>
      _spotify.fetchSpotifyLink(text);
  Future<SpotifyImportResult?> pickSpotifyImport() =>
      _spotify.pickSpotifyImport();
  Future<bool> importSpotifyPlaylists(List<SpotifyImportPlaylist> imported) =>
      _spotify.importSpotifyPlaylists(imported);
  Future<void> autoMatchSpotify() => _spotify.autoMatchSpotify();
  Future<List<Track>> findSpotifyMatches(Track track) =>
      _spotify.findSpotifyMatches(track);
  Future<bool> importSpotifyMetadataMatch(
    Track metadata,
    Track match, {
    bool play = false,
    bool next = false,
  }) => _spotify.importSpotifyMetadataMatch(
    metadata,
    match,
    play: play,
    next: next,
  );
  Future<bool> playSpotifySeed(
    Track metadata,
    Track match, {
    Stream<List<(Track, Track)>>? context,
    Future<List<Track>> Function()? extras,
  }) => _spotify.playSpotifySeed(
    metadata,
    match,
    context: context,
    extras: extras,
  );
  Future<bool> matchSpotifyTrack(
    String trackId,
    Track match, {
    bool play = false,
  }) => _spotify.matchSpotifyTrack(trackId, match, play: play);
  Future<void> importPlaylist(String url) => _spotify.importPlaylist(url);

  bool canDownloadTrack(Track track) => _downloads.canDownloadTrack(track);
  Future<void> downloadTrack(Track track) => _downloads.downloadTrack(track);
  Future<void> downloadPlaylist(String id, List<Track> tracks) =>
      _downloads.downloadPlaylist(id, tracks);
  Future<void> cancelPlaylistDownload(String id) =>
      _downloads.cancelPlaylistDownload(id);
  Future<void> cancelDownload(DownloadJob job) =>
      _downloads.cancelDownload(job);
  Future<void> retryDownload(DownloadJob job) => _downloads.retryDownload(job);
  Future<void> removeDownload(DownloadJob job) =>
      _downloads.removeDownload(job);
  Future<void> configureDownloadDirectory(String? path) =>
      _downloads.configureDownloadDirectory(path);
  Future<void> chooseDownloadDirectory() =>
      _downloads.chooseDownloadDirectory();
  Future<void> openDownloadDirectory() => _downloads.openDownloadDirectory();

  void setVolume(double value) => _settings.setVolume(value);
  void setExperimentalProgressivePlayback(bool value) =>
      _settings.setExperimentalProgressivePlayback(value);
  Future<void> setProfileName(String value) => _settings.setProfileName(value);
  Future<void> setProfileAvatar(Uint8List? bytes) =>
      _settings.setProfileAvatar(bytes);
  Future<String?> pickProfileAvatar() => _settings.pickProfileAvatar();
  void setThemeKind(String value) => _settings.setThemeKind(value);
  void setAudioQuality(AudioQuality q) => _settings.setAudioQuality(q);
  void setThemeMode(ThemeMode value) => _settings.setThemeMode(value);
  void setAdaptiveColors(bool value) => _settings.setAdaptiveColors(value);
  void setAccentPalette(String value) => _settings.setAccentPalette(value);
  void setMiniPlayerRadius(double? value) {
    if (value == miniPlayerRadius) return;
    unawaited(
      value == null
          ? preferences.remove('miniPlayerRadius')
          : preferences.setDouble('miniPlayerRadius', value.clamp(0.0, 32.0)),
    );
    _notify();
  }

  void setReducedMotion(bool value) => _settings.setReducedMotion(value);
  void setSleepAtTrackEnd() => _settings.setSleepAtTrackEnd();
  void setSleepTimer(Duration? duration) => _settings.setSleepTimer(duration);

  Future<void> importYouTubeSession() => _tools.importYouTubeSession();
  Future<void> configureYouTubeSession(File selected) =>
      _tools.configureYouTubeSession(selected);
  Future<void> clearYouTubeSession() => _tools.clearYouTubeSession();
  Future<void> configureTools() => _tools.configureTools();
  Future<void> runDiagnostics() => _tools.runDiagnostics();
  Future<void> clearCache() => _tools.clearCache();

  // --- dj feedback ---
  bool get djNeedsColdStart => _dj.djNeedsColdStart;
  List<String> get djSeedArtists => _dj.djSeedArtists;
  List<Track> get dislikedTracks => _dj.dislikedTracks;
  List<String> get vetoedArtists => _dj.vetoedArtists;
  List<Map<String, Object?>> get djVetoRows => _dj.djVetoRows;

  Future<void> setDjSeedArtists(List<String> artists) =>
      _dj.setDjSeedArtists(artists);

  Future<void> dislikeTrack(Track track) async {
    await _dj.dislikeTrack(track);
    if (_playback.currentTrack?.id == track.id) {
      await _playback.next();
    }
  }

  Future<void> undoDislike(Track track) => _dj.undoDislike(track);
  Future<void> vetoArtist(String artist) => _dj.vetoArtist(artist);
  Future<void> undoVetoArtist(String artist) => _dj.undoVetoArtist(artist);

  @override
  void dispose() {
    _state.disposed = true;
    _state.online?.dispose();
    ++_state.playGeneration;
    ++_state.searchGeneration;
    _state.sleepTimer?.cancel();
    _lifecycle.cancelListeners();
    eq.dispose();
    videoDownloads.dispose();
    fmtracker?.dispose();
    discord.dispose();
    unawaited(_sessions.saveQueue());
    _lifecycle.disposeControls();
    audio.dispose();
    source.dispose();
    listenClaim.dispose();
    unawaited(_closeDatabase());
    super.dispose();
  }

  Future<void> _closeDatabase() async {
    try {
      await _state.downloadWorker;
    } finally {
      try {
        await database.close();
      } finally {
        _state.closed.complete();
      }
    }
  }

  // --- spotify import ---
  int get spotifyImportFound => _state.spotifyImportFound;
  int get spotifyImportDoubtful => _state.spotifyImportDoubtful;
  int get spotifyImportMissing => _state.spotifyImportMissing;

  Future<SpotifyImportSummary?> importSpotifyData(SpotifyImportResult result) =>
      _spotify.importSpotifyData(result);
  Future<SpotifyImportSummary?> importSpotifyLinkToLibrary(String text) =>
      _spotify.importSpotifyLinkToLibrary(text);
  Future<SpotifyImportLinkInfo?> lastSpotifyLink() =>
      _spotify.lastSpotifyLink();
  Future<SpotifyReimportResult?> reimportLastSpotifyLink() =>
      _spotify.reimportLastLink();
  void cancelSpotifyMatch() => _spotify.cancelSpotifyMatch();
}
