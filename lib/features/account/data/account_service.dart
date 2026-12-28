import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/auth_storage.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/account/data/discord_auth_service.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';

/// Overridden at startup (main.dart) with the controller's instance.
final accountServiceProvider = ChangeNotifierProvider<AccountService>(
  // main.dart overrides it; without configuration (tests) it is unavailable.
  (ref) => AccountService(),
);

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.username,
    this.avatarUrl,
  });
  final String id;
  final String username;
  final String? avatarUrl;
}

/// Error with a message ready to show (never contains credentials).
class AccountException implements Exception {
  const AccountException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Translates cloud/network failures to Spanish messages.
AccountException mapAccountError(Object e) {
  if (e is AccountException) return e;
  if (e is AuthException) return AccountException(e.message);
  if (e is CloudApiException) {
    return AccountException(e.message ?? 'No se pudo completar la operación.');
  }
  if (e is SocketException || e is TimeoutException || e is HttpException) {
    return const AccountException(
      'Sin conexión. Revisa tu red e inténtalo de nuevo.',
    );
  }
  final text = e.toString().toLowerCase();
  if (text.contains('username_taken') ||
      text.contains('username') ||
      text.contains('database error saving new user') ||
      text.contains('23505')) {
    return const AccountException('Ese nombre de usuario ya está en uso.');
  }
  if (text.contains('invalid_grant') ||
      text.contains('unauthorized') ||
      text.contains('caduc')) {
    return const AccountException('La sesión caducó. Vuelve a iniciar sesión.');
  }
  if (text.contains('rate') || text.contains('limit')) {
    return const AccountException('Demasiados intentos. Espera un momento.');
  }
  if (text.contains('socket') ||
      text.contains('connection') ||
      text.contains('failed host lookup') ||
      text.contains('network')) {
    return const AccountException(
      'Sin conexión. Revisa tu red e inténtalo de nuevo.',
    );
  }
  return const AccountException('No se pudo completar la operación.');
}

/// Avatar storage port (falsifiable in tests; no longer used for the cloud,
/// whose avatar is the Discord profile URL).
abstract class AvatarStorage {
  Future<void> upload(String path, Uint8List png);
  Future<void> remove(String path);
  Future<void> setProfilePath(String? path);
}

/// Uploads the new file, points the profile to it and only then deletes the
/// previous one (if anything fails earlier the old avatar stays intact).
Future<String> replaceAvatar({
  required AvatarStorage storage,
  required String uid,
  required String? previous,
  required Uint8List png,
  required int millis,
}) async {
  final path = '$uid/$millis.png';
  await storage.upload(path, png);
  try {
    await storage.setProfilePath(path);
  } catch (_) {
    try {
      await storage.remove(path);
    } catch (_) {}
    rethrow;
  }
  if (previous != null && previous != path) {
    try {
      await storage.remove(previous);
    } catch (_) {} // harmless orphan; the change must still succeed
  }
  return path;
}

/// Account facade over the Discord OAuth service and the Worker profile.
class AccountService extends ChangeNotifier {
  AccountService({
    CloudConfig? config,
    FlutterSecureStorage? storage,
    AuthService? auth,
    CloudHttpTransport? http,
  }) : config = config ?? CloudConfig.fromEnvironment,
       _http = http ?? const IoCloudHttpTransport(),
       _storage = storage {
    final resolved = this.config;
    if (auth != null) {
      _auth = auth;
    } else if (resolved != null) {
      _auth = DiscordAuthService(
        config: resolved,
        http: this.http,
        storage: SecureTokenStorage(
          storage: _storage ?? const FlutterSecureStorage(),
        ),
      );
    }
    final service = _auth;
    if (service != null && resolved != null) {
      service.changes.listen((_) => unawaited(_onAuthChange()));
      _api = CloudApi(config: resolved, auth: service, http: this.http);
    }
  }

  final CloudConfig? config;
  final CloudHttpTransport _http;
  final FlutterSecureStorage? _storage;
  AuthService? _auth;
  CloudApi? _api;

  AccountProfile? _profile;
  String? _upsertedKey;

  bool get available => _auth != null && config != null;
  bool get signedIn => _auth?.signedIn ?? false;
  AccountProfile? get profile => _profile;
  CloudApi? get api => _api;

  CloudHttpTransport get http => _http;

  /// Restores the stored session (if any) and creates the Worker profile.
  Future<void> init() async {
    final auth = _auth;
    if (auth == null) return;
    await auth.init();
    if (auth.signedIn) await _syncProfile();
    notifyListeners();
  }

  Future<void> _onAuthChange() async {
    if (_auth?.signedIn ?? false) {
      await _syncProfile();
    } else {
      _profile = null;
      _upsertedKey = null;
    }
    notifyListeners();
  }

  Future<void> _syncProfile({bool force = false}) async {
    final identity = _auth?.identity;
    if (identity == null) return;
    _profile = AccountProfile(
      id: identity.id,
      username: identity.username,
      avatarUrl: identity.avatarUrl,
    );
    final api = _api;
    if (api == null) return;
    final key =
        '${identity.id}|${identity.username}|${identity.avatarUrl ?? ''}';
    if (!force && key == _upsertedKey) return;
    try {
      await api.putJson(
        '/me',
        body: {
          'username': identity.username,
          if (identity.avatarUrl != null) 'avatar_url': identity.avatarUrl,
        },
      );
      _upsertedKey = key;
    } catch (_) {
      // Offline: the profile is retried on recovery and before syncing.
    }
  }

  /// Makes sure `/me` exists (required by sync/friends writes).
  Future<void> ensureProfile() => _syncProfile();

  Future<void> signIn() async {
    final auth = _auth;
    if (auth == null) {
      throw const AccountException(
        'Los servicios en la nube no están configurados en esta compilación.',
      );
    }
    await auth.signIn();
    await _syncProfile(force: true);
    notifyListeners();
  }

  Future<void> signOut() async {
    await _auth?.signOut();
    _profile = null;
    _upsertedKey = null;
    notifyListeners();
  }

  /// The account photo comes from Discord; changing it here is not supported.
  Future<void> setAvatar(Uint8List png) async {
    throw const AccountException(
      'La foto de la cuenta se cambia desde tu proveedor de identidad.',
    );
  }

  Future<void> removeAvatar() async {
    final current = _profile;
    final api = _api;
    if (current == null || api == null) return;
    await api.putJson(
      '/me',
      body: {'username': current.username, 'avatar_url': null},
    );
    _profile = AccountProfile(id: current.id, username: current.username);
    _upsertedKey = '${current.id}|${current.username}|';
    notifyListeners();
  }

  /// Profile pictures are already HTTPS URLs from `/me` or `/friends`.
  String? avatarUrlFor(String? path) {
    if (path == null || path.isEmpty) return null;
    final uri = Uri.tryParse(path);
    return uri != null && uri.scheme == 'https' ? path : null;
  }

  @override
  void dispose() {
    unawaited(_auth?.dispose());
    super.dispose();
  }
}
