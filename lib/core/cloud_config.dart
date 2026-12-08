import 'dart:io';

/// Configuration of the Aurora cloud backend and its Discord OAuth client.
///
/// Everything is compiled with `--dart-define`, so a build without credentials
/// simply reports [environmentProblem] instead of crashing. Discord is a
/// public OAuth 2.0 client: only the client id is used, never a secret.
class CloudConfig {
  const CloudConfig({
    required this.cloudUrl,
    required this.discordClientId,
    this.loopbackPort = defaultLoopbackPort,
  });

  /// Fixed loopback port on desktop: Discord matches the registered redirect
  /// URI exactly, so a random port would be rejected.
  static const int defaultLoopbackPort = 53682;

  /// Android cannot receive a loopback callback from the browser app, so it
  /// uses the custom scheme registered in the manifest.
  static const String androidRedirectUri = 'aurora://auth-callback';

  static const String discordAuthorizeUrl =
      'https://discord.com/oauth2/authorize';
  static const String discordTokenUrl = 'https://discord.com/api/oauth2/token';

  static const List<String> scopes = ['identify'];

  final String cloudUrl;
  final String discordClientId;
  final int loopbackPort;

  static const _url = String.fromEnvironment('AURORA_CLOUD_URL');
  static const _client = String.fromEnvironment('AURORA_DISCORD_CLIENT_ID');
  static const _port = String.fromEnvironment('AURORA_DISCORD_LOOPBACK_PORT');

  /// Configuration compiled into this build, or null when something is missing.
  static CloudConfig? get fromEnvironment => tryParse(
    _url,
    _client,
    loopbackPort: int.tryParse(_port) ?? defaultLoopbackPort,
  );

  /// Readable reason why there is no configuration (null when ready). It never
  /// includes the values themselves.
  static String? get environmentProblem => validate(
    _url,
    _client,
    loopbackPort: int.tryParse(_port) ?? defaultLoopbackPort,
  );

  static CloudConfig? tryParse(
    String cloudUrl,
    String discordClientId, {
    int loopbackPort = defaultLoopbackPort,
  }) => validate(cloudUrl, discordClientId, loopbackPort: loopbackPort) == null
      ? CloudConfig(
          cloudUrl: _cleanUrl(cloudUrl),
          discordClientId: discordClientId.trim(),
          loopbackPort: loopbackPort,
        )
      : null;

  /// Rejects HTTP, credentials in the URL, query strings and invalid client ids.
  static String? validate(
    String cloudUrl,
    String discordClientId, {
    int loopbackPort = defaultLoopbackPort,
  }) {
    if (cloudUrl.trim().isEmpty || discordClientId.trim().isEmpty) {
      return 'Los servicios en la nube no están configurados. Compila con '
          'AURORA_CLOUD_URL y AURORA_DISCORD_CLIENT_ID. La Jam por red local '
          'sigue disponible.';
    }
    final cloud = _parseBase(cloudUrl);
    if (cloud == null) {
      return 'AURORA_CLOUD_URL debe ser https:// y sin credenciales.';
    }
    if (!RegExp(r'^[0-9]{10,32}$').hasMatch(discordClientId.trim())) {
      return 'AURORA_DISCORD_CLIENT_ID no es válido.';
    }
    if (loopbackPort < 1 || loopbackPort > 65535) {
      return 'AURORA_DISCORD_LOOPBACK_PORT debe estar entre 1 y 65535.';
    }
    return null;
  }

  static Uri? _parseBase(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    return uri;
  }

  static String _cleanUrl(String value) {
    var text = value.trim();
    while (text.endsWith('/')) {
      text = text.substring(0, text.length - 1);
    }
    return text;
  }

  Uri get cloudBase => Uri.parse(cloudUrl);

  /// Exact redirect URI configured in the Discord Developer Portal.
  Uri get redirectUri => Platform.isAndroid
      ? Uri.parse(androidRedirectUri)
      : Uri.parse('http://127.0.0.1:$loopbackPort/callback');

  Uri get discordAuthorizeEndpoint => Uri.parse(discordAuthorizeUrl);
  Uri get discordTokenEndpoint => Uri.parse(discordTokenUrl);
  Uri get sessionEndpoint => cloudBase.resolve('/v1/auth/discord');
  Uri get refreshEndpoint => cloudBase.resolve('/v1/auth/refresh');
  Uri get logoutEndpoint => cloudBase.resolve('/v1/auth/logout');

  @override
  bool operator ==(Object other) =>
      other is CloudConfig &&
      other.cloudUrl == cloudUrl &&
      other.discordClientId == discordClientId &&
      other.loopbackPort == loopbackPort;

  @override
  int get hashCode => Object.hash(cloudUrl, discordClientId, loopbackPort);
}
