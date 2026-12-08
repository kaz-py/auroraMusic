import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/features/import/application/spotify_import.dart';

/// Persists the resumable matching queue and the last public link.
///
/// Everything lives in preferences: closing the app keeps the pending songs so
/// the next run continues where it stopped.
class SpotifyImportStore {
  SpotifyImportStore(this._preferences);

  final SharedPreferences _preferences;

  static const pendingQueueKey = 'spotifyImportPendingQueue';
  static const lastLinkKey = 'spotifyImportLastLink';

  List<String> readPendingQueue() =>
      _preferences.getStringList(pendingQueueKey) ?? const [];

  Future<void> writePendingQueue(Iterable<String> trackIds) =>
      _preferences.setStringList(pendingQueueKey, trackIds.toList());

  Future<void> clearPendingQueue() => _preferences.remove(pendingQueueKey);

  SpotifyImportLinkInfo? readLastLink() {
    final raw = _preferences.getString(lastLinkKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return SpotifyImportLinkInfo.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  Future<void> rememberLink(SpotifyImportLinkInfo info) =>
      _preferences.setString(lastLinkKey, jsonEncode(info.toJson()));

  Future<void> clearLastLink() => _preferences.remove(lastLinkKey);
}
