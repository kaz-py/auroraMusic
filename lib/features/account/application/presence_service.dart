import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/account/data/cloud_api.dart';

/// How often own presence is written while the app is in the foreground.
const cloudPresenceInterval = Duration(minutes: 2);

/// Slow presence heartbeat for the cloud.
///
/// The Worker expires presence after 5 minutes and only serves it while it is
/// fresh. This service writes at most every [interval] and never while the app
/// is in the background, per the client rules in `docs/cloud.md`.
class CloudPresenceService with WidgetsBindingObserver {
  CloudPresenceService({
    required this.api,
    this.interval = cloudPresenceInterval,
  });

  bool _started = false;

  /// Registers the lifecycle observer and starts in the current state.
  void start() {
    if (_started) {
      setForeground(true);
      return;
    }
    _started = true;
    try {
      WidgetsBinding.instance.addObserver(this);
      setForeground(
        WidgetsBinding.instance.lifecycleState == null ||
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      );
    } catch (_) {
      // Logic-only tests without a binding: callers drive [setForeground].
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      setForeground(state == AppLifecycleState.resumed);

  final CloudApi api;
  final Duration interval;
  Timer? _timer;
  bool _foreground = false;
  bool _sending = false;
  String _status = 'online';
  String? _title;
  String? _artist;
  String? _artworkUrl;
  String? lastError;

  bool get foreground => _foreground;

  /// Enters/leaves the foreground. Entering writes presence immediately.
  void setForeground(bool value) {
    if (value == _foreground) return;
    _foreground = value;
    if (value) {
      unawaited(update());
      _timer?.cancel();
      _timer = Timer.periodic(interval, (_) => unawaited(update()));
    } else {
      _timer?.cancel();
      _timer = null;
      // Best effort: mark offline so friends stop showing the stale status.
      unawaited(_send('offline'));
    }
  }

  /// Updates the current status and optional track metadata.
  Future<void> update({
    String? status,
    String? title,
    String? artist,
    String? artworkUrl,
  }) async {
    if (status != null) _status = status;
    if (title != null) _title = title;
    if (artist != null) _artist = artist;
    if (artworkUrl != null) _artworkUrl = artworkUrl;
    await _send(_foreground ? _status : 'offline');
  }

  Future<void> _send(String status) async {
    if (_sending) return;
    _sending = true;
    try {
      final track = _trackJson();
      await api.putJson('/presence', body: {'status': status, 'track': ?track});
      lastError = null;
    } on CloudApiException catch (failure) {
      lastError = failure.message;
    } catch (_) {
      lastError = 'Sin conexión con el servidor.';
    } finally {
      _sending = false;
    }
  }

  Map<String, String>? _trackJson() {
    final title = _title?.trim() ?? '';
    final artist = _artist?.trim() ?? '';
    if (title.isEmpty && artist.isEmpty) return null;
    final artwork = _artworkUrl;
    return {
      if (title.isNotEmpty) 'title': title,
      if (artist.isNotEmpty) 'artist': artist,
      if (artwork != null && artwork.startsWith('https://'))
        'artworkUrl': artwork,
    };
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
  }
}
