import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';

enum StatsRange {
  week(7, '7 días'),
  month(30, '30 días'),
  quarter(90, '90 días'),
  year(365, 'Año'),
  all(null, 'Todo');

  const StatsRange(this.days, this.label);
  final int? days;
  final String label;
}

class StatItem {
  const StatItem(this.name, this.count, {this.subtitle});
  final String name;
  final int count;
  final String? subtitle;

  Map<String, Object?> toJson() => {'n': name, 'c': count, 's': subtitle};
  static StatItem fromJson(Map j) =>
      StatItem(j['n'] as String, j['c'] as int, subtitle: j['s'] as String?);
}

/// Pista reciente del perfil; [at] es Unix UTC o `null` si suena ahora.
class RecentItem {
  const RecentItem(this.title, this.artist, {this.at});
  final String title, artist;
  final int? at;

  Map<String, Object?> toJson() => {'t': title, 'a': artist, 'at': at};
  static RecentItem fromJson(Map j) =>
      RecentItem(j['t'] as String, j['a'] as String, at: j['at'] as int?);
}

class ListenStats {
  const ListenStats({
    this.totalListens = 0,
    this.recordings = const [],
    this.artists = const [],
    this.recent = const [],
  });
  final int totalListens;
  final List<StatItem> recordings, artists;
  final List<RecentItem> recent;

  StatItem? get topTrack => recordings.isEmpty ? null : recordings.first;
  StatItem? get topArtist => artists.isEmpty ? null : artists.first;

  Map<String, Object?> toJson() => {
    't': totalListens,
    'r': [for (final i in recordings) i.toJson()],
    'a': [for (final i in artists) i.toJson()],
    'rc': [for (final i in recent) i.toJson()],
  };

  static ListenStats? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return ListenStats(
        totalListens: j['t'] as int,
        recordings: [
          for (final i in (j['r'] as List)) StatItem.fromJson(i as Map),
        ],
        artists: [
          for (final i in (j['a'] as List)) StatItem.fromJson(i as Map),
        ],
        recent: [
          for (final i in (j['rc'] as List)) RecentItem.fromJson(i as Map),
        ],
      );
    } on Object {
      return null;
    }
  }
}

/// A recommendation to match against the playable catalog.
class FmTrack {
  const FmTrack(this.artist, this.title);
  final String artist, title;
}

extension FmTrackerReads on FmTrackerClient {
  Future<List<FmTrack>> recommendations(String token) async {
    final data = await request(
      'me/recommendations',
      token,
      query: {'kind': 'tracks', 'limit': '20'},
    );
    if (data['status'] != 'ready') return const [];
    return [
      for (final row in data['items'] as List)
        if (row case {
          'item': {'artist': final String artist, 'name': final String title},
        } when artist.trim().isNotEmpty && title.trim().isNotEmpty)
          FmTrack(artist, title),
    ];
  }

  Future<List<String>> artistGenres(String artist, String token) async {
    final data = await request('artists', token, query: {'name': artist});
    return {
      for (final genre in data['genres'] as List)
        if (genre case {'name': final String name} when name.trim().isNotEmpty)
          name.trim().toLowerCase(),
    }.take(5).toList();
  }

  Future<ListenStats> userStats(
    String user,
    String token,
    StatsRange range,
    DateTime now,
  ) async {
    final days = range.days;
    final query = {
      'limit': '10',
      if (days != null)
        'from':
            '${now.subtract(Duration(days: days)).millisecondsSinceEpoch ~/ 1000}',
    };
    final base = 'users/${Uri.encodeComponent(user)}';
    final [summary, tracks, artists, history] = await Future.wait([
      request('$base/stats/summary', token),
      for (final path in ['top/tracks', 'top/artists', 'scrobbles'])
        request('$base/$path', token, query: query),
    ]);
    List<StatItem> top(Map<String, dynamic> data) => [
      for (final item in data['items'] as List)
        if (item case {'name': final String name, 'plays': final int plays})
          StatItem(name, plays, subtitle: item['artist'] as String?),
    ];
    return ListenStats(
      totalListens: summary['plays'] as int,
      recordings: top(tracks),
      artists: top(artists),
      recent: [
        for (final row in history['scrobbles'] as List)
          if (row case {
            'track': {'title': final String title},
            'artist': {'name': final String name},
            'listened_at': final int at,
          })
            RecentItem(title, name, at: at),
      ],
    );
  }
}
