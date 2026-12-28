import 'package:url_launcher/url_launcher.dart';

import '../data/spotify_session.dart';
import '../domain/spotify_models.dart';

export '../data/spotify_session.dart' show SpotifyException;

typedef SpotifyPlayback = ({
  SpotifyMetadataEntity? item,
  bool playing,
  Duration position,
  String device,
  bool privateSession,
});

typedef SpotifyDevice = ({String id, String name, bool active});

class SpotifyConnect {
  SpotifyConnect([SpotifySession? session])
    : session = session ?? SpotifySession.shared;

  static const redirect = SpotifySession.redirect;

  final SpotifySession session;
  bool _startedHere = false;
  bool get startedHere => _startedHere;
  Future<void>? _starting;

  Future<void> _start(Future<Object?> command) {
    return _starting = command
        .then<void>((_) {
          _startedHere = true;
        })
        .whenComplete(() {
          _starting = null;
        });
  }

  Future<void> release({bool leavePlaying = false}) async {
    await _starting?.then<void>((_) {}, onError: (Object _) {});
    if (_startedHere && session.connected && !leavePlaying) {
      try {
        await pause();
      } on SpotifyException catch (error) {
        if (error.status != 404) rethrow;
      }
    }
    _startedHere = false;
  }

  Future<void> checkAccount() async {
    final profile = spotifyMap(await session.request('GET', 'me'));
    // Personal apps may not receive product. Connect enforces Premium on play.
    if (profile['product'] == 'free' || profile['product'] == 'open') {
      throw const SpotifyException(
        'Necesitas Spotify Premium para reproducir.',
        status: 403,
      );
    }
    if (profile['id'] is! String && profile['account_id'] is! String) {
      throw const SpotifyException('Spotify no devolvió una cuenta válida.');
    }
  }

  Future<SpotifyMetadataPage> library({
    required bool playlists,
    int offset = 0,
  }) async {
    final path = playlists ? 'me/playlists' : 'me/tracks';
    final data = spotifyMap(
      await session.request(
        'GET',
        path,
        query: {'limit': '40', 'offset': '$offset'},
      ),
    );
    final raw = spotifyItems(data['items']);
    final type = playlists
        ? SpotifyEntityType.playlist
        : SpotifyEntityType.track;
    final items = <SpotifyMetadataEntity>[];
    for (final entry in raw) {
      final wrapper = spotifyMap(entry);
      final value = playlists ? entry : wrapper['item'] ?? wrapper['track'];
      final item = mapSpotifyEntity(value, type);
      if (item != null) items.add(item);
    }
    return SpotifyMetadataPage(
      items: items,
      total: data['total'] as int? ?? items.length,
      offset: offset,
      nextOffset: data['next'] != null && raw.isNotEmpty
          ? offset + raw.length
          : null,
    );
  }

  String _playlistId(String uri) =>
      normalizeSpotifyUri(uri, SpotifyEntityType.playlist).split(':').last;

  Future<void> createPlaylist(String name) async {
    if (name.trim().isEmpty) throw const SpotifyException('Escribe un nombre.');
    await session.request(
      'POST',
      'me/playlists',
      body: {'name': name.trim(), 'public': false},
    );
  }

  Future<void> changePlaylist(
    String playlist,
    String track, {
    required bool add,
  }) async {
    final uri = normalizeSpotifyUri(track, SpotifyEntityType.track);
    await session.request(
      add ? 'POST' : 'DELETE',
      'playlists/${_playlistId(playlist)}/items',
      body: add
          ? {
              'uris': [uri],
            }
          : {
              'items': [
                {'uri': uri},
              ],
            },
    );
  }

  Future<Set<String>> liked(List<String> uris) async {
    if (uris.isEmpty) return {};
    final values = spotifyItems(
      await session.request(
        'GET',
        'me/library/contains',
        query: {'uris': uris.join(',')},
      ),
    );
    if (values.length != uris.length) {
      throw const SpotifyException('No se pudieron consultar tus Me gusta.');
    }
    return {
      for (var i = 0; i < uris.length; i++)
        if (values[i] == true) uris[i],
    };
  }

  Future<void> setLiked(String uri, bool liked) async {
    await session.request(
      liked ? 'PUT' : 'DELETE',
      'me/library',
      query: {'uris': normalizeSpotifyUri(uri, SpotifyEntityType.track)},
    );
  }

  Future<SpotifyPlayback?> playback() async {
    final result = await session.request('GET', 'me/player');
    if (result == null) return null;
    final data = spotifyMap(result);
    final device = spotifyMap(data['device']);
    return (
      item: mapSpotifyEntity(data['item'], SpotifyEntityType.track),
      playing: data['is_playing'] == true,
      position: Duration(milliseconds: data['progress_ms'] as int? ?? 0),
      device: device['name'] as String? ?? 'Spotify Connect',
      privateSession: device['is_private_session'] == true,
    );
  }

  Future<List<SpotifyDevice>> devices() async {
    final data = spotifyMap(await session.request('GET', 'me/player/devices'));
    return [
      for (final item in spotifyItems(data['devices']))
        if (item case {
          'id': String id,
          'name': String name,
        } when item['is_restricted'] != true)
          (id: id, name: name, active: item['is_active'] == true),
    ];
  }

  Future<void> play({
    Iterable<String>? uris,
    int index = 0,
    String? playlist,
    String? deviceId,
  }) async {
    final track = uris?.elementAt(index);
    // Connect accepts at most 100 explicit tracks; keep the selected track in the window.
    final start = index < 100 ? 0 : index;
    await _start(
      session.request(
        'PUT',
        'me/player/play',
        query: deviceId == null ? null : {'device_id': deviceId},
        body: track == null
            ? null
            : playlist != null
            ? {
                'context_uri': playlist,
                'offset': {'uri': track},
              }
            : {
                'uris': uris!.skip(start).take(100).toList(),
                'offset': {'position': index - start},
              },
      ),
    );
  }

  Future<void> transfer(String deviceId) async {
    await session.request(
      'PUT',
      'me/player',
      body: {
        'device_ids': [deviceId],
      },
    );
  }

  Future<void> openInSpotify(SpotifyMetadataEntity item) async {
    final uri = normalizeSpotifyUri(item.uri, item.type);
    final link = Uri.https(
      'open.spotify.com',
      '/${item.type.name}/${uri.split(':').last}',
    );
    if (!await launchUrl(link, mode: LaunchMode.externalApplication)) {
      throw const SpotifyException('No se pudo abrir Spotify.');
    }
  }

  Future<void> pause() async {
    await session.request('PUT', 'me/player/pause');
    _startedHere = false;
  }

  Future<void> skip({required bool forward}) async {
    await _start(
      session.request('POST', 'me/player/${forward ? 'next' : 'previous'}'),
    );
  }

  Future<void> seek(Duration position) async {
    await session.request(
      'PUT',
      'me/player/seek',
      query: {'position_ms': '${position.inMilliseconds}'},
    );
  }
}
