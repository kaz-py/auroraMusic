import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart'
    show jamNormalizeCode;
import 'package:aurora_music/features/friends/data/friends_data.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_urls.dart';

class FriendUser {
  const FriendUser({required this.id, required this.username, this.avatarUrl});
  final String id;
  final String username;
  final String? avatarUrl;
}

/// Solicitud vista desde mi lado: [user] es la otra persona.
class FriendRequestView {
  const FriendRequestView({
    required this.id,
    required this.user,
    required this.incoming,
    required this.status,
    required this.createdAt,
  });
  final String id;
  final FriendUser user;
  final bool incoming;
  final String status;
  final DateTime createdAt;
}

enum SharedKind { track, playlist, jam }

/// Playlist recibida (ya validada).
class SharedPlaylist {
  const SharedPlaylist({
    required this.name,
    required this.tracks,
    this.artworkUrl,
  });
  final String name;
  final List<Track> tracks;
  final String? artworkUrl;
}

/// Las invitaciones a una Jam caducan a las 2 h de enviarse.
const jamInviteTtl = Duration(hours: 2);
const maxSharedPlaylistTracks = 500;
const _maxPlaylistBytes = 240000;

class SharedItem {
  const SharedItem({
    required this.id,
    required this.peer,
    required this.mine,
    required this.track,
    required this.createdAt,
    required this.seen,
    this.note,
    this.kind = SharedKind.track,
    this.playlist,
    this.jamCode,
  });
  final String id;

  /// La otra persona de la conversación, sea quien sea el que envió.
  final FriendUser peer;

  /// Lo envié yo.
  final bool mine;

  /// Solo para [SharedKind.track]; en los demás es un marcador vacío.
  final Track track;
  final String? note;
  final DateTime createdAt;
  final bool seen;
  final SharedKind kind;
  final SharedPlaylist? playlist;
  final String? jamCode;

  bool jamExpired([DateTime? now]) =>
      (now ?? DateTime.now()).difference(createdAt) > jamInviteTtl;

  SharedItem withSeen() => SharedItem(
    id: id,
    peer: peer,
    mine: mine,
    track: track,
    createdAt: createdAt,
    seen: true,
    note: note,
    kind: kind,
    playlist: playlist,
    jamCode: jamCode,
  );
}

/// Conversación con un amigo: último envío (cualquier sentido) y recibidos sin ver.
class FriendChat {
  const FriendChat({required this.peer, this.last, this.unseen = 0});
  final FriendUser peer;
  final SharedItem? last;
  final int unseen;
}

/// Ventana global de [FriendsService.refresh] y página de «anteriores».
const _recentSize = 50;
const _pageSize = 20;
const _maxNote = 200;

enum _Load { recipients, directory, inbox, all }

/// Amigos, solicitudes y canciones recibidas. Sin sesión no hace nada.
class FriendsService extends ChangeNotifier {
  FriendsService({
    required Listenable auth,
    required String? Function() currentUid,
    required FriendsData? Function(String uid) dataFor,
    required String? Function(String? avatarPath) avatarUrl,
  }) : _auth = auth,
       _uid = currentUid,
       _dataFor = dataFor,
       _avatarUrl = avatarUrl {
    _auth.addListener(_onAuth);
    _onAuth();
  }

  final Listenable _auth;
  final String? Function() _uid;
  final FriendsData? Function(String uid) _dataFor;
  final String? Function(String?) _avatarUrl;

  String? _boundUid;
  FriendsData? _data;
  Future<void>? _refreshing, _selecting;
  bool loaded = false, failed = false, _friendsLoaded = false;
  bool _inboxLoaded = false;
  String? get session => _boundUid;
  int _epoch = 0;
  bool _disposed = false;
  final _profiles = <String, FriendUser>{};

  List<FriendUser> friends = const [];
  List<FriendRequestView> incoming = const [];
  List<FriendRequestView> outgoing = const [];

  /// Envíos en los dos sentidos, del más nuevo al más viejo.
  List<SharedItem> messages = const [];
  bool _allLoaded = false;
  final _threadDone = <String>{};
  final _loadingOlder = <String>{};
  bool loading = false;
  int unseenCount = 0;

  bool get signedIn => _boundUid != null;

  void _onAuth() {
    final uid = _uid();
    if (uid == _boundUid) return;
    _teardown();
    _boundUid = uid;
    _data = uid == null ? null : _dataFor(uid);
    if (_data == null) {
      _boundUid = null;
      _notify();
      return;
    }
    _notify();
  }

  void _teardown() {
    _epoch++;
    _refreshing = _selecting = null;
    loaded = failed = _friendsLoaded = false;
    _inboxLoaded = false;
    _profiles.clear();
    friends = const [];
    incoming = outgoing = const [];
    messages = const [];
    _allLoaded = false;
    _threadDone.clear();
    _loadingOlder.clear();
    unseenCount = 0;
    loading = false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- carga ----

  Future<void> refresh() => _refreshing ??= _request(_Load.all);

  Future<void> loadDirectory() {
    _inboxLoaded = false;
    return _refreshing ??= _request(_Load.directory);
  }

  Future<void> loadInbox() async {
    final epoch = _epoch;
    await _refreshing;
    if (epoch != _epoch || _inboxLoaded || failed) return;
    await (_refreshing ??= _request(loaded ? _Load.inbox : _Load.all));
  }

  Future<void> ensureFriendsLoaded() {
    if (_friendsLoaded) return Future.value();
    return _refreshing ?? (_selecting ??= _request(_Load.recipients));
  }

  Future<void> _request(_Load scope) async {
    final epoch = _epoch;
    try {
      await Future<void>.microtask(() => _refresh(scope, epoch));
    } finally {
      if (epoch == _epoch) {
        if (scope == _Load.recipients) {
          _selecting = null;
        } else {
          _refreshing = null;
        }
      }
    }
  }

  Future<void> _refresh(_Load scope, int epoch) async {
    final data = _data, uid = _boundUid;
    if (epoch != _epoch || data == null || uid == null) return;
    failed = false;
    loading = true;
    _notify();
    try {
      if (scope != _Load.inbox) {
        final friendsOnly = scope == _Load.recipients;
        await _loadRequests(data, uid, epoch, friendsOnly: friendsOnly);
        if (epoch != _epoch) return;
        if (!friendsOnly) loaded = true;
      }
      if (scope == _Load.inbox || scope == _Load.all) {
        await _loadRecent(data, epoch);
        if (epoch != _epoch) return;
        _inboxLoaded = true;
      }
    } catch (_) {
      if (epoch == _epoch) failed = true;
    }
    if (epoch == _epoch) loading = false;
    _notify();
  }

  Future<void> _ensureProfiles(FriendsData data, Iterable<String> ids) async {
    final missing = ids.where((i) => !_profiles.containsKey(i)).toSet();
    if (missing.isEmpty) return;
    final epoch = _epoch;
    final rows = await data.profilesByIds(missing.toList());
    if (epoch != _epoch) return;
    for (final row in rows) {
      final user = _userFrom(row);
      if (user != null) _profiles[user.id] = user;
    }
  }

  FriendUser? _userFrom(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['username'];
    if (id is! String || name is! String) return null;
    final avatar = row['avatar_url'] ?? row['avatar_path'];
    return FriendUser(
      id: id,
      username: name,
      avatarUrl: _avatarUrl(avatar is String ? avatar : null),
    );
  }

  Future<void> _loadRequests(
    FriendsData data,
    String uid,
    int epoch, {
    bool friendsOnly = false,
  }) async {
    final rows = await data.listRequests(friendsOnly: friendsOnly);
    if (epoch != _epoch) return;
    final others = [
      for (final r in rows) (r['from_id'] == uid ? r['to_id'] : r['from_id']),
    ].whereType<String>();
    await _ensureProfiles(data, others);
    if (epoch != _epoch) return;
    final f = <FriendUser>[];
    final inc = <FriendRequestView>[];
    final out = <FriendRequestView>[];
    for (final r in rows) {
      final mine = r['from_id'] == uid;
      final other = _profiles[(mine ? r['to_id'] : r['from_id']) as String?];
      final status = r['status'];
      final id = r['id'];
      if (other == null || status is! String || id is! String) continue;
      if (status == 'accepted') {
        f.add(other);
      } else if (status == 'pending') {
        final v = FriendRequestView(
          id: id,
          user: other,
          incoming: !mine,
          status: status,
          createdAt: _date(r['created_at']),
        );
        (mine ? out : inc).add(v);
      }
    }
    f.sort(
      (a, b) => a.username.toLowerCase().compareTo(b.username.toLowerCase()),
    );
    friends = f;
    _friendsLoaded = true;
    final accepted = f.map((u) => u.id).toSet();
    messages = messages.where((m) => accepted.contains(m.peer.id)).toList();
    _updateBadge();
    if (friendsOnly) return;
    incoming = inc;
    outgoing = out;
  }

  /// Id de la otra persona de una fila, sea quien sea el que envió.
  String? _otherId(Map<String, dynamic> r) {
    final other = r['from_id'] == _boundUid ? r['to_id'] : r['from_id'];
    return other is String ? other : null;
  }

  List<SharedItem> _sorted(Iterable<SharedItem> items) =>
      [...items]..sort((a, b) {
        final byDate = b.createdAt.compareTo(a.createdAt);
        return byDate != 0 ? byDate : b.id.compareTo(a.id);
      });

  /// Ventana global de los últimos [_recentSize] envíos. Lo cargado antes de
  /// ella (páginas «anteriores» de un hilo) se conserva.
  Future<void> _loadRecent(FriendsData data, int epoch) async {
    final rows = await data.listShares(limit: _recentSize);
    if (epoch != _epoch) return;
    await _ensureProfiles(data, rows.map(_otherId).whereType<String>());
    if (epoch != _epoch) return;
    _allLoaded = rows.length < _recentSize;
    _mergeMessages(rows);
  }

  void _updateBadge() {
    unseenCount = messages
        .where(
          (m) =>
              !m.mine &&
              !m.seen &&
              !(m.kind == SharedKind.jam && m.jamExpired()),
        )
        .length;
  }

  void _mergeMessages(List<Map<String, dynamic>> rows) {
    final accepted = friends.map((u) => u.id).toSet();
    final fresh = [
      for (final row in rows)
        if (accepted.contains(_otherId(row))) ?_itemFrom(row),
    ];
    messages = _sorted(
      {
        for (final m in messages) m.id: m,
        for (final m in fresh) m.id: m,
      }.values,
    );
    _updateBadge();
  }

  /// Hilo con un amigo, del más nuevo al más viejo, sin Jams caducadas.
  List<SharedItem> threadWith(String peerId) => [
    for (final i in messages)
      if (i.peer.id == peerId && !(i.kind == SharedKind.jam && i.jamExpired()))
        i,
  ];

  bool hasOlderWith(String peerId) =>
      !_allLoaded && !_threadDone.contains(peerId);

  /// Carga una página más antigua del hilo con [peerId].
  Future<void> loadOlderWith(String peerId, {bool first = false}) async {
    final data = _data, epoch = _epoch;
    if (data == null ||
        (!first && !hasOlderWith(peerId)) ||
        !_loadingOlder.add(peerId)) {
      return;
    }
    try {
      // `messages` va del más nuevo al más viejo: el último del amigo es el
      // más viejo (cuenta también las Jams caducadas).
      final cursor = first
          ? null
          : messages.where((m) => m.peer.id == peerId).lastOrNull;
      final rows = await data.listShares(
        limit: _pageSize,
        peer: peerId,
        before: cursor?.createdAt,
        beforeId: cursor?.id,
      );
      if (epoch != _epoch) return;
      _mergeMessages(rows);
      if (rows.length < _pageSize) _threadDone.add(peerId);
    } catch (_) {
      // El botón «Cargar anteriores» sigue disponible para reintentar.
    } finally {
      if (epoch == _epoch) {
        _loadingOlder.remove(peerId);
        _notify();
      }
    }
  }

  /// Una conversación por amigo: primero las que tienen envíos (la más
  /// reciente arriba), luego las vacías por nombre.
  List<FriendChat> get chats {
    final used = <FriendChat>[], empty = <FriendChat>[];
    for (final f in friends) {
      final thread = threadWith(f.id);
      final chat = FriendChat(
        peer: f,
        last: thread.firstOrNull,
        unseen: thread.where((i) => !i.mine && !i.seen).length,
      );
      (chat.last == null ? empty : used).add(chat);
    }
    used.sort((a, b) => b.last!.createdAt.compareTo(a.last!.createdAt));
    empty.sort(
      (a, b) => a.peer.username.toLowerCase().compareTo(
        b.peer.username.toLowerCase(),
      ),
    );
    return [...used, ...empty];
  }

  DateTime _date(Object? v) =>
      DateTime.tryParse('$v')?.toLocal() ??
      DateTime.fromMillisecondsSinceEpoch(0);

  SharedItem? _itemFrom(Map<String, dynamic> r) {
    final mine = r['from_id'] == _boundUid;
    final peer = _profiles[_otherId(r)];
    final id = r['id'];
    if (peer == null || id is! String) return null;
    final kind = switch (r['kind']) {
      null || 'track' => SharedKind.track,
      'playlist' => SharedKind.playlist,
      'jam' => SharedKind.jam,
      _ => null,
    };
    if (kind == null) return null;
    final payload = r['track'];
    var track = const Track(id: '-', title: '', artist: '');
    SharedPlaylist? playlist;
    String? code;
    switch (kind) {
      case SharedKind.track:
        final t = trackFromShared(payload);
        if (t == null) return null;
        track = t;
      case SharedKind.playlist:
        playlist = playlistFromShared(payload);
        if (playlist == null) return null;
      case SharedKind.jam:
        code = jamCodeFromShared(payload);
        if (code == null) return null;
    }
    final note = r['note'];
    return SharedItem(
      id: id,
      peer: peer,
      mine: mine,
      track: track,
      kind: kind,
      playlist: playlist,
      jamCode: code,
      note: note is String && note.trim().isNotEmpty ? note.trim() : null,
      createdAt: _date(r['created_at']),
      seen: r['seen'] == true,
    );
  }

  // ---- acciones (devuelven mensaje de error o null) ----

  Future<List<FriendUser>> searchUsers(String prefix) async {
    final q = prefix.trim();
    final data = _data, uid = _boundUid;
    if (q.length < 3 || data == null || uid == null) return const [];
    final epoch = _epoch;
    final rows = await data.searchProfiles(q, excludeId: uid);
    if (epoch != _epoch) return const [];
    final users = [
      for (final r in rows) ?_userFrom(r),
    ].where((u) => u.id != uid).toList();
    for (final user in users) {
      _profiles[user.id] = user;
    }
    return users;
  }

  /// Estado de relación con [userId] para la búsqueda.
  String relationTo(String userId) {
    if (friends.any((u) => u.id == userId)) return 'friend';
    if (outgoing.any((r) => r.user.id == userId)) return 'sent';
    if (incoming.any((r) => r.user.id == userId)) return 'incoming';
    return 'none';
  }

  Future<String?> _run(
    Future<void> Function(FriendsData d) body, {
    String? peer,
  }) async {
    final epoch = _epoch;
    final data = _data;
    if (data == null) return 'Inicia sesión para usar Amigos.';
    try {
      await body(data);
      if (epoch != _epoch) return null;
      if (peer != null) {
        await loadOlderWith(peer, first: true);
      } else {
        await _loadRequests(data, _boundUid!, epoch);
        _notify();
      }
      return null;
    } on CloudApiException catch (e) {
      return switch (e.code) {
        'request_exists' => 'Ya hay una solicitud con esa persona.',
        'cannot_friend_self' => 'No puedes añadirte a ti mismo.',
        'user_not_found' => 'No existe ese usuario.',
        'not_friends' => 'Esa persona ya no está en tus amigos.',
        'profile_required' => 'Falta tu perfil de la nube. Vuelve a entrar.',
        'limit' => 'Demasiados envíos; prueba en un rato.',
        _ => e.message ?? 'No se pudo completar. Inténtalo de nuevo.',
      };
    } catch (_) {
      return 'Sin conexión. Inténtalo de nuevo.';
    }
  }

  Future<String?> sendRequest(String userId) {
    if (userId == _boundUid) {
      return Future.value('No puedes añadirte a ti mismo.');
    }
    final username = _profiles[userId]?.username;
    return _run((d) => d.insertRequest(userId, username: username));
  }

  Future<String?> accept(String requestId) =>
      _run((d) => d.setRequestStatus(requestId, 'accepted'));

  Future<String?> decline(String requestId) =>
      _run((d) => d.setRequestStatus(requestId, 'declined'));

  /// Cancela una solicitud enviada.
  Future<String?> cancelRequest(String requestId) =>
      _run((d) => d.deleteRequest(requestId));

  Future<String?> removeFriend(String userId) async {
    return _run((d) async {
      await d.removeFriend(userId);
    });
  }

  Future<String?> shareTrack(String friendId, Track track, {String? note}) {
    if (track.isLocal) {
      return Future.value('Las canciones locales no se pueden enviar.');
    }
    if (!friends.any((f) => f.id == friendId)) {
      return Future.value('Solo puedes enviar a tus amigos.');
    }
    return _run(
      (d) => d.insertShare(
        friendId,
        SharedKind.track.name,
        trackForShare(track),
        _cleanNote(note),
      ),
      peer: friendId,
    );
  }

  String? _cleanNote(String? note) {
    final n = note?.trim();
    return n == null || n.isEmpty ? null : _cut(n, _maxNote);
  }

  /// Envía una copia de la playlist (sin pistas locales ni pendientes).
  Future<String?> sharePlaylist(
    String friendId,
    String name,
    List<Track> tracks, {
    String? note,
  }) {
    if (!friends.any((f) => f.id == friendId)) {
      return Future.value('Solo puedes enviar a tus amigos.');
    }
    final payload = playlistForShare(name, tracks);
    if (payload == null) {
      return Future.value(
        'La lista no tiene canciones que se puedan enviar (las locales no viajan).',
      );
    }
    return _run(
      (d) => d.insertShare(
        friendId,
        SharedKind.playlist.name,
        payload,
        _cleanNote(note),
      ),
      peer: friendId,
    );
  }

  /// Invita a un amigo a la Jam [code] (solo código remoto válido).
  Future<String?> shareJamInvite(String friendId, String code) {
    final clean = jamNormalizeCode(code);
    if (clean == null) {
      return Future.value('Esta Jam no se puede compartir por código.');
    }
    if (!friends.any((f) => f.id == friendId)) {
      return Future.value('Solo puedes invitar a tus amigos.');
    }
    return _run(
      (d) =>
          d.insertShare(friendId, SharedKind.jam.name, {'code': clean}, null),
      peer: friendId,
    );
  }

  Future<void> markSeen(Iterable<String> ids) async {
    final data = _data;
    // Solo cuentan los recibidos: lo enviado nace «visto» para mí.
    final unseen = {
      for (final i in messages)
        if (!i.mine && !i.seen && ids.contains(i.id)) i.id,
    };
    if (data == null || unseen.isEmpty) return;
    messages = [
      for (final i in messages) unseen.contains(i.id) ? i.withSeen() : i,
    ];
    unseenCount = (unseenCount - unseen.length).clamp(0, 1 << 30);
    _notify();
    try {
      await data.markSeen(unseen.toList());
    } catch (_) {
      // El siguiente refresh reconcilia.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuth);
    _teardown();
    super.dispose();
  }
}

/// JSON mínimo que viaja: sin ruta local ni estado interno.
Map<String, Object?> trackForShare(Track t) => {
  'id': t.id,
  if (!t.id.startsWith('yt:')) 'videoId': ?YtDlpUrls.shareId(t),
  'title': _cut(t.title, 200),
  'artist': _cut(t.artist, 200),
  'durationMs': t.duration.inMilliseconds,
  'artworkUrl': _httpOrNull(t.artworkUrl),
  'album': t.album == null ? null : _cut(t.album!, 200),
  'genres': t.genres.take(5).map((g) => _cut(g, 40)).toList(),
};

String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

/// Artwork links travel inside shared tracks and are fetched by whoever opens
/// the chat, so only public https hosts are kept: never a loopback, a literal
/// IP or a local name, which would let a friend probe this machine's network.
String? _httpOrNull(String? url) {
  final u = url == null ? null : Uri.tryParse(url);
  return u != null &&
          u.scheme == 'https' &&
          url!.length <= 1000 &&
          _isPublicHost(u.host)
      ? url
      : null;
}

const _localSuffixes = ['.local', '.localhost', '.internal', '.lan', '.home'];

bool _isPublicHost(String host) {
  final name = host.toLowerCase();
  if (!name.contains('.') || name.contains(':')) return false;
  if (RegExp(r'^[0-9.]+$').hasMatch(name)) return false;
  return !_localSuffixes.any(name.endsWith);
}

/// Reconstruye una pista recibida; es entrada no confiable, así que se valida
/// y se descartan campos peligrosos (ruta local, enlaces no http).
Track? trackFromShared(Object? json) {
  if (json is! Map) return null;
  final id = json['id'], title = json['title'], artist = json['artist'];
  if (id is! String || title is! String || artist is! String) return null;
  if (id.isEmpty || id.length > 64 || title.isEmpty) return null;
  final ms = json['durationMs'];
  final artwork = json['artworkUrl'];
  final genres = json['genres'];
  return Track(
    id: id,
    pageUrl: YtDlpUrls.sharedPage(id, json['videoId']),
    title: _cut(title, 200),
    artist: _cut(artist, 200),
    duration: Duration(
      milliseconds: ms is num && ms.isFinite
          ? ms.toInt().clamp(0, 86400000)
          : 0,
    ),
    artworkUrl: artwork is String ? _httpOrNull(artwork) : null,
    album: json['album'] is String ? _cut(json['album'] as String, 200) : null,
    genres: genres is List
        ? genres.whereType<String>().take(5).map((g) => _cut(g, 40)).toList()
        : const [],
  );
}

/// JSON de una playlist para enviar; null si no queda ninguna pista válida
/// o el tamaño excede el límite.
Map<String, Object?>? playlistForShare(String name, List<Track> tracks) {
  final seen = <String>{};
  final list = <Map<String, Object?>>[];
  for (final t in tracks) {
    if (t.isLocal ||
        t.spotifyMatchPending ||
        t.id.isEmpty ||
        t.id.length > 64) {
      continue;
    }
    if (!seen.add(t.id)) continue;
    list.add(trackForShare(t));
    if (list.length >= maxSharedPlaylistTracks) break;
  }
  if (list.isEmpty) return null;
  final payload = <String, Object?>{
    'name': _cut(name.trim().isEmpty ? 'Playlist' : name.trim(), 100),
    'tracks': list,
  };
  return jsonEncode(payload).length > _maxPlaylistBytes ? null : payload;
}

/// Entrada no confiable: valida tipos, longitudes y que las pistas sean sanas.
SharedPlaylist? playlistFromShared(Object? json) {
  if (json is! Map) return null;
  final name = json['name'], raw = json['tracks'];
  if (name is! String || name.trim().isEmpty || raw is! List) return null;
  final seen = <String>{};
  final tracks = <Track>[];
  for (final item in raw.take(maxSharedPlaylistTracks)) {
    final t = trackFromShared(item);
    if (t != null && seen.add(t.id)) tracks.add(t);
  }
  if (tracks.isEmpty) return null;
  return SharedPlaylist(
    name: _cut(name.trim(), 100),
    tracks: tracks,
    artworkUrl: tracks.map((t) => t.artworkUrl).whereType<String>().firstOrNull,
  );
}

/// Código de Jam de una invitación recibida, o null si no es válido.
String? jamCodeFromShared(Object? json) {
  if (json is! Map) return null;
  final code = json['code'];
  return code is String ? jamNormalizeCode(code) : null;
}
