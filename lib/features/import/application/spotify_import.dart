import 'dart:convert';

import 'package:aurora_music/features/import/application/spotify_zip.dart';

const maxSpotifyImportBytes = 50 * 1024 * 1024;
const maxSpotifyImportTracks = 50000;

class SpotifyImportTrack {
  const SpotifyImportTrack({
    required this.title,
    required this.artist,
    this.album = '',
    this.uri,
  });

  final String title;
  final String artist;
  final String album;
  final String? uri;
}

class SpotifyImportPlaylist {
  const SpotifyImportPlaylist({required this.name, required this.tracks});

  final String name;
  final List<SpotifyImportTrack> tracks;
}

class SpotifyImportAlbum {
  const SpotifyImportAlbum({
    required this.name,
    required this.artist,
    this.uri,
  });

  final String name;
  final String artist;
  final String? uri;
}

class SpotifyImportArtist {
  const SpotifyImportArtist({required this.name, this.uri});

  final String name;
  final String? uri;
}

class SpotifyImportResult {
  const SpotifyImportResult({
    required this.playlists,
    required this.skipped,
    this.likedTracks = const [],
    this.albums = const [],
    this.artists = const [],
    this.sourceName,
  });

  final List<SpotifyImportPlaylist> playlists;
  final int skipped;

  /// «Canciones que te gustan» from `YourLibrary.json`.
  final List<SpotifyImportTrack> likedTracks;

  /// Saved albums; only their artists are followed.
  final List<SpotifyImportAlbum> albums;

  /// Followed artists from `YourLibrary.json`.
  final List<SpotifyImportArtist> artists;

  /// Name of the file the data came from, when it came from one.
  final String? sourceName;

  /// Songs the export lists: liked songs plus every playlist entry.
  int get trackCount =>
      likedTracks.length +
      playlists.fold(0, (sum, list) => sum + list.tracks.length);

  SpotifyImportResult from(String sourceName) => SpotifyImportResult(
    playlists: playlists,
    skipped: skipped,
    likedTracks: likedTracks,
    albums: albums,
    artists: artists,
    sourceName: sourceName,
  );

  bool get isEmpty =>
      playlists.isEmpty &&
      likedTracks.isEmpty &&
      albums.isEmpty &&
      artists.isEmpty;
}

/// Counts returned after turning a parsed export into library data.
class SpotifyImportSummary {
  const SpotifyImportSummary({
    this.likedTracks = 0,
    this.playlists = 0,
    this.albums = 0,
    this.artists = 0,
    this.skipped = 0,
    this.playlistIds = const [],
    this.trackCount = 0,
  });

  final int likedTracks;
  final int playlists;
  final int albums;
  final int artists;
  final int skipped;
  final List<String> playlistIds;

  /// Songs the imported data listed, including ones already in the library.
  final int trackCount;

  int get total => likedTracks + playlists + albums + artists;
}

/// Result of adding only the new songs of a remembered public link.
class SpotifyReimportResult {
  const SpotifyReimportResult({
    required this.added,
    required this.total,
    required this.playlistName,
  });

  final int added;
  final int total;
  final String playlistName;
}

/// A public Spotify link remembered for re-importing its target playlist.
class SpotifyImportLinkInfo {
  const SpotifyImportLinkInfo({
    required this.playlistId,
    required this.link,
    required this.name,
  });

  final String playlistId;
  final String link;
  final String name;

  Map<String, Object?> toJson() => {
    'playlistId': playlistId,
    'link': link,
    'name': name,
  };

  factory SpotifyImportLinkInfo.fromJson(Map<String, dynamic> json) =>
      SpotifyImportLinkInfo(
        playlistId: json['playlistId'] as String,
        link: json['link'] as String,
        name: (json['name'] as String?) ?? '',
      );
}

class SpotifyImportParser {
  static const _libraryKeys = ['tracks', 'albums', 'artists', 'shows'];

  static SpotifyImportResult parse(
    String contents, {
    String? extension,
    String? fallbackPlaylistName,
  }) {
    final type = extension?.toLowerCase();
    if (type == 'zip') {
      try {
        return _parseZip(
          latin1.encode(contents),
          fallbackPlaylistName: fallbackPlaylistName,
        );
      } on ArgumentError {
        throw const FormatException(
          'Para leer el ZIP usa el selector de archivos completo; si lo '
          'extrajiste, elige YourLibrary.json.',
        );
      }
    }
    if (utf8.encode(contents).length > maxSpotifyImportBytes) {
      throw const FormatException('El archivo supera el límite de 50 MB.');
    }
    if (type == 'csv') {
      return _parseCsv(contents, fallbackPlaylistName: fallbackPlaylistName);
    }
    if (type == 'json') return _parseJson(contents);
    final trimmed = contents.trimLeft();
    return trimmed.startsWith('{') || trimmed.startsWith('[')
        ? _parseJson(contents)
        : _parseCsv(contents, fallbackPlaylistName: fallbackPlaylistName);
  }

  /// Parses a `.json` export or a `.zip` that contains the JSON files.
  static SpotifyImportResult parseBytes(
    List<int> bytes, {
    String? extension,
    String? fallbackPlaylistName,
  }) {
    if (bytes.length > maxSpotifyImportBytes) {
      throw const FormatException('El archivo supera el límite de 50 MB.');
    }
    if (extension?.toLowerCase() == 'zip') {
      return _parseZip(bytes, fallbackPlaylistName: fallbackPlaylistName);
    }
    return parse(
      utf8.decode(bytes),
      extension: extension,
      fallbackPlaylistName: fallbackPlaylistName,
    );
  }

  static SpotifyImportResult _parseZip(
    List<int> bytes, {
    String? fallbackPlaylistName,
  }) {
    final entries = readSpotifyZipJsonEntries(
      bytes,
      maxBytes: maxSpotifyImportBytes,
    );
    if (entries.isEmpty) {
      throw const FormatException(
        'El ZIP no contiene YourLibrary.json ni Playlist1.json.',
      );
    }
    final builder = _Builder();
    for (final entry in entries) {
      final text = utf8.decode(entry.bytes, allowMalformed: true);
      builder.merge(
        entry.isLibrary
            ? _parseLibrary(text, name: entry.name)
            : _parsePlaylistJson(text, name: entry.name),
      );
    }
    return builder.result();
  }

  static SpotifyImportResult _parseJson(String contents) {
    final root = jsonDecode(contents);
    if (root is! Map<String, dynamic>) {
      throw const FormatException(
        'El JSON no tiene el formato de una exportación de Spotify.',
      );
    }
    final hasPlaylists = root['playlists'] is List;
    final hasLibrary = _libraryKeys.any(root.containsKey);
    if (!hasPlaylists && !hasLibrary) {
      throw const FormatException(
        'El JSON no tiene el formato de una exportación de Spotify.',
      );
    }
    final builder = _Builder();
    if (hasPlaylists) _addPlaylists(root, builder);
    if (hasLibrary) _addLibrary(root, builder);
    return builder.result();
  }

  static SpotifyImportResult _parsePlaylistJson(
    String contents, {
    required String name,
  }) {
    final root = jsonDecode(contents);
    if (root is! Map<String, dynamic> || root['playlists'] is! List) {
      throw FormatException('«$name» no tiene el formato de una lista.');
    }
    final builder = _Builder();
    _addPlaylists(root, builder);
    return builder.result();
  }

  static SpotifyImportResult _parseLibrary(
    String contents, {
    required String name,
  }) {
    final root = jsonDecode(contents);
    if (root is! Map<String, dynamic>) {
      throw FormatException('«$name» no tiene el formato esperado.');
    }
    final builder = _Builder();
    _addLibrary(root, builder);
    return builder.result();
  }

  static void _addPlaylists(Map<String, dynamic> root, _Builder builder) {
    for (final rawPlaylist in root['playlists'] as List) {
      if (rawPlaylist is! Map<String, dynamic> ||
          rawPlaylist['name'] is! String ||
          rawPlaylist['items'] is! List) {
        builder.skipped++;
        continue;
      }
      final tracks = <SpotifyImportTrack>[];
      for (final rawItem in rawPlaylist['items'] as List) {
        builder.count();
        final track = rawItem is Map<String, dynamic> ? rawItem['track'] : null;
        if (track is! Map<String, dynamic>) {
          builder.skipped++;
          continue;
        }
        final title = _string(track['trackName']);
        final artist = _string(track['artistName']);
        if (title.isEmpty || artist.isEmpty) {
          builder.skipped++;
          continue;
        }
        final uri = track['trackUri'];
        if (!_isTrackUri(uri)) {
          builder.skipped++;
          continue;
        }
        tracks.add(
          SpotifyImportTrack(
            title: title,
            artist: artist,
            album: _string(track['albumName']),
            uri: _trackUri(uri),
          ),
        );
      }
      builder.playlists.add(
        SpotifyImportPlaylist(
          name: (rawPlaylist['name'] as String).trim(),
          tracks: tracks,
        ),
      );
    }
  }

  static void _addLibrary(Map<String, dynamic> root, _Builder builder) {
    for (final raw in _list(root['tracks'])) {
      builder.count();
      if (raw is! Map<String, dynamic>) {
        builder.skipped++;
        continue;
      }
      final title = _string(raw['track']);
      final artist = _string(raw['artist']);
      if (title.isEmpty || artist.isEmpty) {
        builder.skipped++;
        continue;
      }
      final uri = raw['uri'];
      if (uri != null && !_isTrackUri(uri)) {
        builder.skipped++;
        continue;
      }
      builder.likedTracks.add(
        SpotifyImportTrack(
          title: title,
          artist: artist,
          album: _string(raw['album']),
          uri: _trackUri(uri),
        ),
      );
    }
    for (final raw in _list(root['albums'])) {
      builder.count();
      if (raw is! Map<String, dynamic>) {
        builder.skipped++;
        continue;
      }
      final name = _string(raw['album']);
      final artist = _string(raw['artist']);
      if (name.isEmpty || artist.isEmpty) {
        builder.skipped++;
        continue;
      }
      final uri = raw['uri'];
      if (uri != null && !_isAlbumUri(uri)) {
        builder.skipped++;
        continue;
      }
      builder.albums.add(
        SpotifyImportAlbum(name: name, artist: artist, uri: _albumUri(uri)),
      );
    }
    for (final raw in _list(root['artists'])) {
      builder.count();
      if (raw is! Map<String, dynamic>) {
        builder.skipped++;
        continue;
      }
      final name = _string(raw['name']).isEmpty
          ? _string(raw['artist'])
          : _string(raw['name']);
      if (name.isEmpty) {
        builder.skipped++;
        continue;
      }
      final uri = raw['uri'];
      if (uri != null && !_isArtistUri(uri)) {
        builder.skipped++;
        continue;
      }
      builder.artists.add(
        SpotifyImportArtist(name: name, uri: _artistUri(uri)),
      );
    }
    // Podcasts and episodes cannot be matched to YouTube songs.
    for (final key in ['shows', 'episodes']) {
      final list = root[key];
      if (list is List) builder.skipped += list.length;
    }
  }

  static SpotifyImportResult _parseCsv(
    String contents, {
    String? fallbackPlaylistName,
  }) {
    final rows = _csvRows(contents);
    if (rows.isEmpty) throw const FormatException('El CSV está vacío.');
    final header = {
      for (var i = 0; i < rows.first.length; i++) _normalize(rows.first[i]): i,
    };
    final titleColumn = _column(header, const ['track name', 'name']);
    final artistColumn = _column(header, const [
      'artist name',
      'artist name(s)',
      'artist(s)',
      'artists',
    ]);
    final albumColumn = _column(header, const ['album name', 'album']);
    final playlistColumn = _column(header, const [
      'playlistname',
      'playlist name',
    ]);
    final uriColumn = _column(header, const ['track uri', 'uri']);
    if (titleColumn == null || artistColumn == null) {
      throw const FormatException(
        'El CSV requiere las columnas Track Name y Artist Name(s).',
      );
    }
    final fallback = _string(fallbackPlaylistName).isEmpty
        ? 'Lista importada'
        : _string(fallbackPlaylistName);
    final grouped = <String, List<SpotifyImportTrack>>{};
    var skipped = 0;
    var total = 0;
    for (final row in rows.skip(1)) {
      if (row.every((value) => value.trim().isEmpty)) continue;
      if (row.length > rows.first.length) {
        throw const FormatException(
          'Una fila CSV tiene más columnas que el encabezado.',
        );
      }
      final title = _cell(row, titleColumn);
      final artist = _cell(row, artistColumn);
      final playlist = playlistColumn == null
          ? fallback
          : _cell(row, playlistColumn);
      if (title.isEmpty || artist.isEmpty || playlist.isEmpty) {
        skipped++;
        continue;
      }
      if (++total > maxSpotifyImportTracks) {
        throw const FormatException(
          'El archivo contiene demasiadas canciones.',
        );
      }
      final uri = uriColumn == null ? '' : _cell(row, uriColumn);
      if (uri.isNotEmpty && !_isTrackUri(uri)) {
        skipped++;
        continue;
      }
      (grouped[playlist] ??= []).add(
        SpotifyImportTrack(
          title: title,
          artist: artist,
          album: albumColumn == null ? '' : _cell(row, albumColumn),
          uri: _trackUri(uri),
        ),
      );
    }
    return SpotifyImportResult(
      playlists: [
        for (final entry in grouped.entries)
          SpotifyImportPlaylist(name: entry.key, tracks: entry.value),
      ],
      skipped: skipped,
    );
  }

  static List<List<String>> _csvRows(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    var cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (quoted) {
        if (char == '"' && i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else if (char == '"') {
          quoted = false;
        } else {
          cell.write(char);
        }
      } else if (char == '"' && cell.isEmpty) {
        quoted = true;
      } else if (char == ',') {
        row.add(cell.toString());
        cell = StringBuffer();
      } else if (char == '\n' || char == '\r') {
        row.add(cell.toString());
        if (rows.length >= maxSpotifyImportTracks + 1) {
          throw const FormatException(
            'El archivo contiene demasiadas canciones.',
          );
        }
        rows.add(row);
        row = <String>[];
        cell = StringBuffer();
        if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      } else {
        cell.write(char);
      }
    }
    if (quoted) {
      throw const FormatException('El CSV tiene comillas sin cerrar.');
    }
    if (row.isNotEmpty || cell.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  static Iterable<dynamic> _list(Object? value) =>
      value is List ? value : const [];

  static int? _column(Map<String, int> columns, List<String> names) {
    for (final name in names) {
      final index = columns[_normalize(name)];
      if (index != null) return index;
    }
    return null;
  }

  static String _normalize(String value) => value
      .replaceAll('\uFEFF', '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _cell(List<String> row, int index) =>
      index < row.length ? row[index].trim() : '';

  static String _string(Object? value) => value is String ? value.trim() : '';

  static bool _isTrackUri(Object? value) =>
      value is String &&
      RegExp(r'^spotify:track:[A-Za-z0-9]+$').hasMatch(value.trim());

  static bool _isAlbumUri(Object? value) =>
      value is String &&
      RegExp(r'^spotify:album:[A-Za-z0-9]+$').hasMatch(value.trim());

  static bool _isArtistUri(Object? value) =>
      value is String &&
      RegExp(r'^spotify:artist:[A-Za-z0-9]+$').hasMatch(value.trim());

  static String? _trackUri(Object? value) =>
      _isTrackUri(value) ? (value as String).trim() : null;

  static String? _albumUri(Object? value) =>
      _isAlbumUri(value) ? (value as String).trim() : null;

  static String? _artistUri(Object? value) =>
      _isArtistUri(value) ? (value as String).trim() : null;
}

/// Accumulates results from several JSON files of the same export.
class _Builder {
  final playlists = <SpotifyImportPlaylist>[];
  final likedTracks = <SpotifyImportTrack>[];
  final albums = <SpotifyImportAlbum>[];
  final artists = <SpotifyImportArtist>[];
  int skipped = 0;
  int _total = 0;

  void count() {
    if (++_total > maxSpotifyImportTracks) {
      throw const FormatException('El archivo contiene demasiadas canciones.');
    }
  }

  void merge(SpotifyImportResult other) {
    playlists.addAll(other.playlists);
    likedTracks.addAll(other.likedTracks);
    albums.addAll(other.albums);
    artists.addAll(other.artists);
    skipped += other.skipped;
    _total += other.likedTracks.length;
  }

  SpotifyImportResult result() => SpotifyImportResult(
    playlists: playlists,
    skipped: skipped,
    likedTracks: likedTracks,
    albums: albums,
    artists: artists,
  );
}
