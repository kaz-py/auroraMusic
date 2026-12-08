import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/bridge/api/media.dart' as media;
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/data/progressive_audio_relay.dart';
import 'package:aurora_music/features/sources/domain/youtube_request_policy.dart';
import 'package:aurora_music/features/sources/data/ytdlp_updater.dart';

/// Cached stream URL together with the instant it stops being reused.
typedef CachedAudio = ({ResolvedAudio audio, DateTime expires});

/// Cached listing together with the instant it stops being reused.
typedef CachedListing = ({List<Track> tracks, DateTime expires});

/// Mutable state shared by the focused yt-dlp helpers.
///
/// It also owns the operation guard that keeps session changes, cache clears
/// and tool installations from racing an active request.
class YtDlpContext {
  YtDlpContext({
    required this.preferences,
    required this.requests,
    required this.now,
    this.androidOverride,
    this.audioDurationOverride,
  });

  final SharedPreferences preferences;
  final YouTubeRequestPolicy requests;
  final DateTime Function() now;
  final bool? androidOverride;
  final Future<Duration?> Function(File)? audioDurationOverride;

  bool get isAndroid => androidOverride ?? Platform.isAndroid;

  bool get supportsExperimentalProgressivePlayback =>
      Platform.isWindows && !isAndroid;

  // Tool update state, shared with [YtDlpToolManager].
  YtDlpUpdater? updater;
  Future<void>? updateTask;
  Timer? firstUpdate;
  Timer? updateTimer;
  Directory? updateDirectory;
  bool toolsRecoveryFailed = false;
  bool Function() playbackActive = () => false;
  void Function() onUpdate = () {};
  String? toolUpdateMessage;

  // Live requests and jobs.
  final Map<String, Process> jobs = {};
  final Map<String, media.MediaJob> mediaJobs = {};
  final Map<String, Set<String>> resolveJobs = {};
  final Set<String> startingJobs = {};
  final Set<String> cancelled = {};
  int resolveCancellation = 0;
  final Map<String, void Function(double)> progress = {};
  int activeOperations = 0;
  bool clearingCache = false;
  bool changingCookie = false;
  bool experimentalProgressive = false;
  bool disposed = false;
  ProgressiveAudioRelay? progressive;
  Future<File>? progressiveDownload;
  String? progressiveVideoId;

  // Metadata caches.
  final Map<String, CachedAudio> streamCache = {};
  final Map<String, Future<ResolvedAudio>> streamRequests = {};
  final Map<String, CachedListing> listingCache = {};
  final Map<String, Future<List<Track>>> listingRequests = {};

  /// Runs [execute] as one guarded source operation.
  Future<T> operation<T>(Future<T> Function() execute) async {
    if (updater?.isInstalling ?? false) await updateTask;
    if (toolsRecoveryFailed) {
      throw StateError(
        'No se pudo recuperar yt-dlp. Repara o vuelve a configurar la carpeta de herramientas.',
      );
    }
    if (disposed) throw StateError('La fuente de audio esta cerrada.');
    if (changingCookie) {
      throw StateError('Espera a que termine el cambio de sesión.');
    }
    if (clearingCache) {
      throw StateError('Espera a que termine la limpieza de la caché.');
    }
    activeOperations++;
    try {
      return await execute();
    } finally {
      activeOperations--;
    }
  }

  void throwIfCancelled(String jobId) {
    if (disposed || cancelled.contains(jobId)) {
      throw StateError('Descarga cancelada.');
    }
  }
}
