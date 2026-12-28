/// OAuth tokens kept only in secure storage. Never logged or rendered.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.tokenType = 'Bearer',
    this.scope = '',
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String tokenType;
  final String scope;

  bool isExpiring(
    DateTime now, {
    Duration skew = const Duration(seconds: 60),
  }) => !expiresAt.isAfter(now.add(skew));

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toUtc().millisecondsSinceEpoch,
    'token_type': tokenType,
    'scope': scope,
  };

  static AuthTokens? fromJson(Object? value) {
    if (value is! Map) return null;
    final access = value['access_token'];
    final refresh = value['refresh_token'];
    final expires = value['expires_at'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        expires is! num) {
      return null;
    }
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        expires.toInt(),
        isUtc: true,
      ),
      tokenType: value['token_type'] is String
          ? value['token_type'] as String
          : 'Bearer',
      scope: value['scope'] is String ? value['scope'] as String : '',
    );
  }
}

/// Public identity returned by the Worker after Discord sign-in.
class CloudIdentity {
  const CloudIdentity({
    required this.id,
    required this.username,
    this.email,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String? email;
  final String? avatarUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'avatar_url': avatarUrl,
  };

  static CloudIdentity? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final username = value['username'];
    if (id is! String || id.isEmpty || username is! String) return null;
    return CloudIdentity(
      id: id,
      username: username,
      email: value['email'] is String ? value['email'] as String : null,
      avatarUrl: value['avatar_url'] is String
          ? value['avatar_url'] as String
          : null,
    );
  }
}

/// Persists tokens and the cached identity. Production uses secure storage.
abstract class TokenStorage {
  Future<AuthTokens?> readTokens();
  Future<void> writeTokens(AuthTokens tokens);
  Future<CloudIdentity?> readIdentity();
  Future<void> writeIdentity(CloudIdentity identity);
  Future<void> clear();
}

/// A cloud auth failure with a message ready for the interface.
class AuthException implements Exception {
  const AuthException(this.message, {this.retryable = false});

  final String message;

  /// True for transient network/server failures that must not discard tokens.
  final bool retryable;

  @override
  String toString() => message;
}

/// Authentication contract. Implemented by `DiscordAuthService`; tests use fakes.
abstract class AuthService {
  /// False when the build lacks cloud or Discord configuration.
  bool get available;
  String? get unavailableReason;

  bool get signedIn;
  CloudIdentity? get identity;

  /// Fires after sign-in, sign-out, identity changes and token refreshes.
  Stream<void> get changes;

  /// Restores the stored session and refreshes it if needed.
  Future<void> init();

  /// Starts the Discord Authorization Code + PKCE flow in the browser.
  Future<void> signIn();

  /// Revokes the Aurora refresh token when possible and clears local state.
  Future<void> signOut();

  /// Valid access token, refreshing it when it is about to expire.
  Future<String?> accessToken({bool forceRefresh = false});

  Future<void> dispose();
}
