import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/sources/domain/youtube_request_policy.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cache.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cookie.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_downloads.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_errors.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_native.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_process.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_progressive.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_resolver.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_tools.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_tracks.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

class YtDlpSource extends SourceBackend {
  YtDlpSource(
    SharedPreferences preferences, {
    Future<Duration?> Function(File)? audioDuration,
    bool? androidOverride,
    YouTubeRequestPolicy? requestPolicy,
    DateTime Function()? now,
    String? Function(String name)? findOnPath,
  }) {
    _context = YtDlpContext(
      preferences: preferences,
      requests: requestPolicy ?? YouTubeRequestPolicy(),
      now: now ?? DateTime.now,
      androidOverride: androidOverride,
      audioDurationOverride: audioDuration,
    );
    _cookies = YtDlpCookieStore(_context);
    _gateway = YtDlpNativeGateway(
      context: _context,
      channel: _channel,
      cookies: _cookies,
    );
    _tools = YtDlpToolManager(
      context: _context,
      invokeNative: _gateway.invoke,
      findOnPath: findOnPath,
    );
    _runner = YtDlpProcessRunner(
      context: _context,
      cookies: _cookies,
      tools: _tools,
    );
    _cache = YtDlpAudioCache(context: _context, native: _gateway);
    _catalog = YtDlpCatalog(
      context: _context,
      native: _gateway,
      runner: _runner,
    );
    _progressiveResolver = YtDlpProgressiveResolver(
      context: _context,
      native: _gateway,
      runner: _runner,
      cache: _cache,
    );
    _resolver = YtDlpResolver(
      context: _context,
      native: _gateway,
      runner: _runner,
      cache: _cache,
      progressive: _progressiveResolver,
      tools: _tools,
    );
    _downloads = YtDlpDownloader(
      context: _context,
      native: _gateway,
      runner: _runner,
      cache: _cache,
      progressive: _progressiveResolver,
    );
    _context.requests.onBlocked = (until) => unawaited(
      _context.preferences.setInt(
        'youtubeCooldownUntil',
        until.millisecondsSinceEpoch,
      ),
    );
    final cooldown = _context.preferences.getInt('youtubeCooldownUntil');
    if (cooldown != null) {
      _context.requests.restoreCooldown(
        DateTime.fromMillisecondsSinceEpoch(cooldown),
      );
    }
    _gateway.attachProgressHandler();
  }

  static const _channel = MethodChannel('aurora/source');

  late final YtDlpContext _context;
  late final YtDlpCookieStore _cookies;
  late final YtDlpNativeGateway _gateway;
  late final YtDlpToolManager _tools;
  late final YtDlpProcessRunner _runner;
  late final YtDlpAudioCache _cache;
  late final YtDlpCatalog _catalog;
  late final YtDlpProgressiveResolver _progressiveResolver;
  late final YtDlpResolver _resolver;
  late final YtDlpDownloader _downloads;

  int get requestsStarted => _context.requests.requestsStarted;

  @override
  String? get toolUpdateMessage => _context.toolUpdateMessage;

  @override
  bool get updatingTools => _tools.updatingTools;

  @override
  Future<void> initializeUpdates({
    required bool Function() isPlaybackActive,
    required void Function() onStatusChanged,
  }) => _tools.initializeUpdates(
    isPlaybackActive: isPlaybackActive,
    onStatusChanged: onStatusChanged,
  );

  @override
  Future<void> checkForUpdates() => _tools.checkForUpdates();

  @override
  bool get supportsExperimentalProgressivePlayback =>
      _context.supportsExperimentalProgressivePlayback;

  @override
  void setExperimentalProgressivePlayback(bool enabled) {
    _context.experimentalProgressive =
        enabled && supportsExperimentalProgressivePlayback;
  }

  @override
  String? get cookieFile => _cookies.file;

  @override
  Future<void> configureCookieFile(String? path) => _cookies.configure(path);

  @override
  String? get toolDirectory => _tools.toolDirectory;

  @override
  Future<void> configureToolDirectory(String directory) =>
      _tools.configureToolDirectory(directory);

  @override
  Future<List<Track>> search(String query, {int limit = 20}) =>
      _catalog.search(query, limit: limit);

  @override
  Future<List<Track>> importPlaylist(Uri url) => _catalog.importPlaylist(url);

  @override
  Future<ResolvedAudio> resolve(Track track) => _resolver.resolve(track);

  Future<ResolvedAudio> resolveStreamUrl(Track track) =>
      _resolver.resolveStreamUrl(track);

  @override
  void invalidateResolvedAudio(Track track) => _resolver.invalidate(track);

  @override
  bool isExpiredStream(Track track) => _resolver.isExpired(track);

  @override
  void reportPlaybackFailure(String message) =>
      _context.requests.recordFailure(message);

  @override
  bool get supportsPlaybackCache =>
      YtDlpToolManager.isDesktop || _context.isAndroid;

  @override
  Future<({int bytes, int files})> playbackCacheInfo() async {
    if (!supportsPlaybackCache) return (bytes: 0, files: 0);
    return _cache.info();
  }

  @override
  Future<int> clearPlaybackCache({String? protectedPath}) async {
    if (!supportsPlaybackCache) return 0;
    return _cache.clear(protectedPath: protectedPath);
  }

  @override
  Future<File> download(
    Track track,
    File destination, {
    required String jobId,
    void Function(double)? onProgress,
  }) => _downloads.download(
    track,
    destination,
    jobId: jobId,
    onProgress: onProgress,
  );

  @override
  Future<void> downloadVideo(
    Uri url,
    File destination, {
    required String jobId,
    void Function(double)? onProgress,
  }) => _downloads.downloadVideo(
    url,
    destination,
    jobId: jobId,
    onProgress: onProgress,
  );

  @override
  Future<void> cancel(String jobId) => _downloads.cancel(jobId);

  @override
  Future<String> diagnose() async {
    if (_context.isAndroid) {
      return _gateway.native('diagnose', {});
    }
    final version = await _runner.run(['--version']);
    return 'yt-dlp ${version.trim()} · ${_tools.toolDirectory ?? "Sin configurar"}';
  }

  @override
  void dispose() {
    _context.disposed = true;
    _context.firstUpdate?.cancel();
    _context.updateTimer?.cancel();
    unawaited(_progressiveResolver.close().catchError((Object _) {}));
    if (_context.isAndroid) {
      for (final jobId in _context.startingJobs.toList()) {
        _context.cancelled.add(jobId);
        unawaited(_gateway.cancelNative(jobId).catchError((Object _) {}));
      }
    }
    for (final process in _context.jobs.values) {
      unawaited(_runner.killTree(process));
    }
    _context.jobs.clear();
    _context.resolveJobs.clear();
    _context.startingJobs.clear();
    _context.progress.clear();
    _gateway.detachHandler();
  }

  static String redactError(String message) => YtDlpErrors.redact(message);

  static String sourceError(String message) => YtDlpErrors.describe(message);

  static Uri validateYouTube(String value) => YtDlpUrls.validateYouTube(value);

  /// Accepts a single public video URL, never a Music page or playlist.
  static Uri validateVideoUrl(String value) =>
      YtDlpUrls.validateVideoUrl(value);

  /// Prefer declared resolution; lower quality YouTube defaults are fallback.
  @visibleForTesting
  static String? selectArtworkUrl(Map<String, dynamic> json) =>
      YtDlpTrackMapper.selectArtworkUrl(json);
}
