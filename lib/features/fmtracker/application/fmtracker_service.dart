import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/suggestions_api.dart';
import 'package:aurora_music/features/sources/application/youtube_match.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/dj/application/fmtracker_recs.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_storage.dart';
import 'package:aurora_music/features/fmtracker/application/scrobbler.dart';
import 'package:aurora_music/features/fmtracker/application/listen.dart';

typedef FmSong = ({int id, String user, bool loved});
typedef FmPlaylist = ({int id, String title, bool hasTrack});

enum FmStatus { idle, working, ok, invalid, error }

/// Optional FMTracker account. Publishing requires explicit opt-in.
class FmTrackerService extends ChangeNotifier {
  FmTrackerService({
    required this.preferences,
    required this.tokenStore,
    required this.queueStore,
    FmTrackerClient? client,
    DateTime Function()? clock,
  }) : client = client ?? FmTrackerClient(),
       _now = clock ?? DateTime.now {
    scrobbler = Scrobbler(
      client: this.client,
      store: queueStore,
      readSession: _readSession,
      clock: _now,
      onChanged: () {
        if (!_disposed) notifyListeners();
      },
      onAuthFailed: _sessionLost,
    );
  }

  static const enabledKey = 'fmtracker.enabled';
  static const userKey = 'fmtracker.user';

  final SharedPreferences preferences;
  final TokenStore tokenStore;
  final ListenQueueStore queueStore;
  final FmTrackerClient client;
  late final Scrobbler scrobbler;
  final DateTime Function() _now;

  bool _hasSession = false, _secureUnavailable = false, _disposed = false;
  FmStatus status = FmStatus.idle;
  String? message;

  static const _oauthKey = 'fmtracker.oauth';
  bool get authorized => preferences.getBool(_oauthKey) ?? false;
  String? deviceCode;
  int _attempt = 0;
  bool get canRecommend => active && authorized;

  bool get enabled => preferences.getBool(enabledKey) ?? false;
  String? get username => preferences.getString(userKey);
  bool get hasSession => _hasSession;
  bool get secureUnavailable => _secureUnavailable;
  int get pending => scrobbler.pending;

  /// Cuenta conectada (permite leer estadísticas públicas).
  bool get connected => _hasSession && username != null;

  /// Conectada y con el interruptor encendido: puede enviar y pedir.
  bool get active => connected && enabled;

  /// Sesión guardada pero interruptor apagado: no se publica nada aún.
  bool get needsEnable => connected && !enabled;

  Future<String?> _readSession() async {
    try {
      return await tokenStore.read();
    } on Object {
      if (!_secureUnavailable && !_disposed) {
        _secureUnavailable = true;
        _set(FmStatus.error, 'No se pudo leer la sesión del almacén seguro.');
      }
      return null;
    }
  }

  void _set(FmStatus s, [String? text]) {
    status = s;
    message = text;
    if (!_disposed) notifyListeners();
  }

  /// Keep pending listens for reconnection to the same account only.
  Future<void> _sessionLost() async {
    try {
      await tokenStore.delete();
    } on Object {
      // nada que borrar
    }
    _hasSession = false;
    scrobbler.enabled = false;
    await preferences.setBool(enabledKey, false);
    _set(
      FmStatus.invalid,
      'FMTracker cerró tu sesión. Vuelve a conectar tu cuenta.',
    );
  }

  /// Al arrancar: lee el estado y, si estaba activo, reanuda la cola.
  Future<void> init() async {
    try {
      _hasSession = (await tokenStore.read()) != null;
    } on Object {
      _secureUnavailable = true; // sin almacenamiento seguro no se guarda nada
      _hasSession = false;
    }
    scrobbler.enabled = active;
    if (active) {
      await scrobbler.loadQueue();
      unawaited(scrobbler.flush());
    }
    notifyListeners();
  }

  /// `null` si no hay pista cargada o suena en Jam: se reinicia la sesión.
  void observe(
    Track? track, {
    required bool playing,
    required Duration position,
    required Duration duration,
  }) {
    if (!scrobbler.enabled) return;
    scrobbler.observe(
      track,
      playing: playing,
      position: position,
      duration: duration,
    );
  }

  Future<void> setEnabled(bool value) async {
    if (value && !connected) {
      _set(FmStatus.invalid, 'Conecta primero tu cuenta de FMTracker.');
      return;
    }
    await preferences.setBool(enabledKey, value);
    scrobbler.enabled = active;
    if (active) {
      await scrobbler.loadQueue();
      unawaited(scrobbler.flush());
    } else {
      await scrobbler.clear(); // al apagar no queda historial pendiente
    }
    notifyListeners();
  }

  void cancelAuthorization() {
    _attempt++;
    deviceCode = null;
    _set(FmStatus.idle);
  }

  Future<void> connect(String input, {bool device = false}) async {
    if (_disposed || status == FmStatus.working || connected) return;
    final value = input.trim();
    if (value.isEmpty || RegExp(r'\s').hasMatch(value)) {
      _set(
        FmStatus.invalid,
        device
            ? 'Indica el ID público de la aplicación.'
            : 'Introduce el token de reproductor.',
      );
      return;
    }
    if (_secureUnavailable) {
      _set(FmStatus.error, 'No hay almacenamiento seguro para FMTracker.');
      return;
    }
    final attempt = ++_attempt;
    bool cancelled() => _disposed || _attempt != attempt;
    _set(FmStatus.working);
    try {
      var token = value;
      if (device) {
        final grant = await client.authorize(value);
        if (cancelled()) return;
        deviceCode = grant.userCode;
        _set(FmStatus.working);
        final result = await client.waitForToken(value, grant, cancelled);
        if (cancelled() || result == null) return;
        token = result;
      }
      final name = await client.username(token);
      if (cancelled()) return;
      deviceCode = null;
      if (username != null && username != name) await scrobbler.clear();
      await preferences.setBool(enabledKey, false);
      await preferences.setString(userKey, name);
      await preferences.setBool(_oauthKey, device);
      await tokenStore.write(token);
      _hasSession = true;
      scrobbler.sessionReplaced();
      _set(FmStatus.ok, 'Conectado como $name.');
    } on FmTrackerException catch (e) {
      if (cancelled()) return;
      deviceCode = null;
      _set(e.status == 401 ? FmStatus.invalid : FmStatus.error, e.message);
    } on Object {
      if (cancelled()) return;
      deviceCode = null;
      _set(FmStatus.error, 'No se pudo guardar la sesión de FMTracker.');
    }
  }

  Future<void> signOut() async {
    if (status == FmStatus.working) return;
    _set(FmStatus.working);
    scrobbler.enabled = false;
    final token = await _readSession();
    final revoke = authorized;
    await preferences.setBool(enabledKey, false);
    await scrobbler.clear();
    try {
      await tokenStore.delete();
    } on Object {
      _set(
        FmStatus.error,
        'No se pudo borrar el token del almacén seguro. Inténtalo de nuevo.',
      );
      return;
    }
    _hasSession = false;
    await preferences.remove(userKey);
    await preferences.remove(_oauthKey);
    for (final key in preferences.getKeys().where(
      (k) => k.startsWith('fmtracker.stats.'),
    )) {
      await preferences.remove(key);
    }
    if (revoke && token != null) {
      try {
        await client.revoke(token);
      } on FmTrackerException {
        _set(
          FmStatus.error,
          'Sesión local borrada. Revoca el acceso también en FMTracker.',
        );
        return;
      }
    }
    _set(FmStatus.idle, 'Cuenta desconectada. Sesión y cola borradas.');
  }

  void _checkAccount(String user) {
    if (_disposed ||
        !connected ||
        username != user ||
        status == FmStatus.working) {
      throw const FmTrackerException(
        'Vuelve a conectar tu cuenta de FMTracker.',
      );
    }
  }

  Future<String> _libraryToken(String user) async {
    final token = await _readSession();
    _checkAccount(user);
    if (token == null) {
      throw const FmTrackerException('No se pudo leer la sesión de FMTracker.');
    }
    return token;
  }

  // Explicit saves are independent of the listening-history preference.
  Future<FmSong> librarySong(Track track) async {
    final user = username ?? '';
    final artist = listenArtist(track.artist);
    final title = listenTitle(track.title);
    if (artist == null || title == null) {
      throw const FmTrackerException(
        'Falta el artista o el título de la canción.',
      );
    }
    try {
      final data = await client.request(
        'tracks',
        await _libraryToken(user),
        query: {'artist': artist, 'title': title},
      );
      _checkAccount(user);
      if (data case {'id': final int id} when id > 0) {
        final you = data['you'];
        return (id: id, user: user, loved: you is Map && you['loved'] == true);
      }
      throw const FmTrackerException('Respuesta no válida de FMTracker.');
    } on FmTrackerException catch (e) {
      if (e.status != 404) rethrow;
      throw const FmTrackerException(
        'FMTracker aún no tiene esta canción en su catálogo.',
      );
    }
  }

  Future<void> setLoved(FmSong song, bool loved) async {
    await client.request(
      'me/loves/tracks/${song.id}',
      await _libraryToken(song.user),
      method: loved ? 'PUT' : 'DELETE',
    );
  }

  // Only a first-party login session can edit playlists. Never persist it
  // or replace the player token used for scrobbling.
  Future<String?> addToPlaylist(
    FmSong song,
    String password,
    Future<FmPlaylist?> Function(List<FmPlaylist>) choose,
  ) async {
    _checkAccount(song.user);
    final login = await client.request(
      'auth/login',
      null,
      method: 'POST',
      body: {'username': song.user, 'password': password},
    );
    final token = login['token'];
    if (token is! String || token.isEmpty) {
      throw const FmTrackerException(
        'FMTracker no devolvió una sesión válida.',
      );
    }
    String? added;
    try {
      _checkAccount(song.user);
      final user = login['user'];
      if (user is! Map || user['username'] != song.user) {
        throw const FmTrackerException('La sesión no corresponde a tu cuenta.');
      }
      final data = await client.request(
        'me/playlists',
        token,
        query: {'track': '${song.id}'},
      );
      final items = data['items'];
      if (items is! List) {
        throw const FmTrackerException('FMTracker no devolvió tus playlists.');
      }
      final playlists = <FmPlaylist>[];
      for (final item in items) {
        if (item case {
          'id': final int id,
          'title': final String title,
          'has': final bool has,
        } when id > 0 && title.trim().isNotEmpty) {
          playlists.add((id: id, title: title, hasTrack: has));
        } else {
          throw const FmTrackerException('Playlist de FMTracker no válida.');
        }
      }
      _checkAccount(song.user);
      final list = await choose(playlists);
      if (list != null && !list.hasTrack && playlists.contains(list)) {
        _checkAccount(song.user);
        await client.request(
          'playlists/${list.id}/tracks/${song.id}',
          token,
          method: 'PUT',
        );
        added = list.title;
      }
    } finally {
      try {
        await client.request('auth/logout', token, method: 'POST');
      } on FmTrackerException catch (e) {
        if (e.status != 401) {
          final result = added == null ? '' : 'Añadida a «$added». ';
          throw FmTrackerException(
            '${result}No se pudo confirmar el cierre de la sesión temporal de FMTracker.',
          );
        }
      }
    }
    return added;
  }

  Future<List<String>> artistTags(String artist) async {
    final token = await _readSession();
    if (!active || token == null) {
      throw const FmTrackerException('FMTracker inactivo.');
    }
    return client.artistGenres(artist, token);
  }

  /// Estadísticas de escucha con caché en preferencias (1 h). Lanza si no hay
  /// cuenta conectada o la red falla sin caché.
  Future<ListenStats> stats(StatsRange range, {bool force = false}) async {
    final user = username;
    final key = 'fmtracker.stats.$user.${range.name}';
    ListenStats? cached;
    DateTime? at;
    try {
      final raw = preferences.getString(key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map;
        at = DateTime.fromMillisecondsSinceEpoch(j['at'] as int);
        cached = ListenStats.fromJson(j['d']);
      }
    } on Object {
      cached = null;
    }
    if (!force &&
        cached != null &&
        at != null &&
        _now().difference(at) < const Duration(hours: 1)) {
      return cached;
    }
    if (!connected || user == null) {
      throw FmTrackerException('FMTracker no está conectado.');
    }
    try {
      final token = await _readSession();
      if (token == null) {
        throw const FmTrackerException('Conecta FMTracker en Ajustes.');
      }
      final s = await client.userStats(user, token, range, _now());
      if (username != user || !connected) {
        throw const FmTrackerException('Sesión cerrada.');
      }
      await preferences.setString(
        key,
        jsonEncode({'at': _now().millisecondsSinceEpoch, 'd': s.toJson()}),
      );
      return s;
    } on Object {
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Fuente de candidatos del DJ; se consulta solo si [active].
  RecSource recSource(YoutubeMatcher matcher) => FmTrackerRecsSource(
    client: client,
    matcher: matcher,
    enabled: () => canRecommend,
    readSession: _readSession,
  ).source;

  @override
  void dispose() {
    _disposed = true;
    scrobbler.dispose();
    super.dispose();
  }
}
