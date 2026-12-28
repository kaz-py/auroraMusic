// SPDX-License-Identifier: AGPL-3.0-only
// Adapted from NuclearPlayer/nuclear-plugin-something; see third_party/nuclear_spotify/NOTICE.
import 'dart:async';
import 'dart:collection';

import 'package:aurora_music/features/sources/data/spotify_session.dart';
import 'package:aurora_music/features/sources/domain/spotify_models.dart';
export 'package:aurora_music/features/sources/domain/spotify_models.dart';

class SpotifyMetadataProvider {
  SpotifyMetadataProvider({SpotifySession? session, DateTime Function()? clock})
    : _session = session ?? SpotifySession.shared,
      _clock = clock ?? DateTime.now;

  final SpotifySession _session;
  final DateTime Function() _clock;
  final _cache = <String, ({DateTime fetched, SpotifyMetadataPage page})>{};
  final _pending = <String, Future<SpotifyMetadataPage>>{};
  final _waiting = Queue<Completer<void>>();
  int _active = 0;
  bool _closed = false;
  static const _closedError = SpotifyMetadataException('Proveedor cerrado.');

  Future<SpotifyMetadataPage> search(
    String query, {
    SpotifyEntityType type = SpotifyEntityType.track,
    int limit = 10,
    int offset = 0,
  }) async {
    if (_closed) throw _closedError;
    _validatePage(limit, offset);
    query = query.trim();
    if (query.isEmpty || query.length > 300) {
      throw const SpotifyMetadataException(
        'Escribe una búsqueda de entre 1 y 300 caracteres.',
      );
    }
    if (offset >= 1000) {
      throw const SpotifyMetadataException('Página de Spotify inválida.');
    }
    final params = {
      'q': query,
      'type': type.name,
      'limit': '${limit.clamp(1, 10).clamp(1, 1000 - offset)}',
      'offset': '$offset',
    };
    final key = '${_session.revision}:${Uri(queryParameters: params).query}';
    final cached = _cache[key];
    if (cached != null &&
        _clock().difference(cached.fetched) < const Duration(minutes: 5)) {
      return cached.page;
    }
    final pending = _pending[key];
    if (pending != null) return pending;
    if (_pending.length >= 100) {
      throw const SpotifyMetadataException(
        'Hay demasiadas consultas pendientes. Intenta nuevamente.',
      );
    }
    return _pending[key] = _get('search', params)
        .then((data) {
          final page = _page(
            spotifyMap(data['${type.name}s']),
            type,
            offset,
            search: true,
          );
          if (!_closed) {
            _cache.remove(key);
            if (_cache.length >= 128) _cache.remove(_cache.keys.first);
            _cache[key] = (fetched: _clock(), page: page);
          }
          return page;
        })
        .whenComplete(() {
          _pending.remove(key);
        });
  }

  Future<SpotifyMetadataDetails> details(
    SpotifyMetadataEntity entity, {
    int offset = 0,
    int limit = 50,
  }) async {
    if (_closed) throw _closedError;
    _validatePage(limit, offset);
    if (entity.type == SpotifyEntityType.track) {
      normalizeSpotifyUri(entity.uri, entity.type);
      return SpotifyMetadataDetails(
        entity: entity,
        tracks: offset == 0 && entity.track != null ? [entity.track!] : [],
        total: entity.track == null ? 0 : 1,
      );
    }
    final page = await trackPage(entity, offset: offset, limit: limit);
    return SpotifyMetadataDetails(
      entity: entity,
      tracks: [
        for (final item in page.items)
          if (item.track != null) item.track!,
      ],
      total: page.total,
      nextOffset: page.nextOffset,
    );
  }

  Future<SpotifyMetadataPage> trackPage(
    SpotifyMetadataEntity entity, {
    int offset = 0,
    int limit = 40,
  }) async {
    if (_closed) throw _closedError;
    _validatePage(limit, offset);
    final id = normalizeSpotifyUri(entity.uri, entity.type).split(':').last;
    if (entity.type == SpotifyEntityType.artist) {
      // Personal access has no artist top-tracks endpoint.
      return search(
        'artist:"${entity.name.replaceAll('"', '')}"',
        offset: offset,
        limit: limit,
      );
    }
    final album = entity.type == SpotifyEntityType.album;
    final data = await _get(
      album ? 'albums/$id/tracks' : 'playlists/$id/items',
      {'offset': '$offset', 'limit': '${limit.clamp(1, 50)}'},
    );
    return _page(
      data,
      SpotifyEntityType.track,
      offset,
      album: album ? entity : null,
    );
  }

  SpotifyMetadataPage _page(
    Map<String, dynamic> data,
    SpotifyEntityType type,
    int offset, {
    SpotifyMetadataEntity? album,
    bool search = false,
  }) {
    final raw = data['items'];
    if (raw is! List) {
      throw const SpotifyMetadataException(
        'Spotify cambió el formato de sus metadatos.',
      );
    }
    final items = <SpotifyMetadataEntity>[];
    for (final entry in raw) {
      final record = spotifyMap(entry);
      final value = search
          ? record
          : album == null
          ? record['item'] ?? record['track']
          : {
              ...record,
              'album': {
                'name': album.name,
                'images': [
                  if (album.artworkUrl != null) {'url': album.artworkUrl},
                ],
              },
            };
      final item = mapSpotifyEntity(value, type);
      if (item != null) items.add(item);
    }
    final next = offset + raw.length;
    return SpotifyMetadataPage(
      items: items,
      total: data['total'] is int ? data['total'] as int : next,
      offset: offset,
      nextOffset:
          raw.isNotEmpty && data['next'] != null && (!search || next < 1000)
          ? next
          : null,
    );
  }

  void _validatePage(int limit, int offset) {
    if (limit < 1 || limit > 100 || offset < 0 || offset > 100000) {
      throw const SpotifyMetadataException('Página de Spotify inválida.');
    }
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query,
  ) async {
    if (_active >= 3) {
      final waiter = Completer<void>();
      _waiting.add(waiter);
      await waiter.future;
    } else {
      _active++;
    }
    try {
      if (_closed) throw _closedError;
      final value = await _session.request('GET', path, query: query);
      if (_closed) throw _closedError;
      return spotifyMap(value);
    } on SpotifyMetadataException {
      rethrow;
    } on Exception {
      throw const SpotifyMetadataException(
        'No se pudo conectar con los metadatos de Spotify.',
      );
    } finally {
      if (_waiting.isEmpty) {
        _active--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  void close() {
    _closed = true;
    _cache.clear();
    for (final waiter in _waiting) {
      waiter.completeError(_closedError);
    }
    _waiting.clear();
  }
}
