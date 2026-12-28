/// Remembers what the last Spotify import read, for the result panel.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SpotifyImportRecord {
  const SpotifyImportRecord({
    required this.source,
    required this.count,
    required this.at,
  });

  /// File or playlist name.
  final String source;
  final int count;
  final DateTime at;
}

class SpotifyImportHistory {
  SpotifyImportHistory(this._preferences);

  final SharedPreferences _preferences;

  static const _key = 'spotifyImportLastRun';

  SpotifyImportRecord? read() {
    final raw = _preferences.getString(_key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SpotifyImportRecord(
        source: json['source'] as String,
        count: json['count'] as int,
        at: DateTime.parse(json['at'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(SpotifyImportRecord record) => _preferences.setString(
    _key,
    jsonEncode({
      'source': record.source,
      'count': record.count,
      'at': record.at.toIso8601String(),
    }),
  );
}
