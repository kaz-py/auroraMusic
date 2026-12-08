import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/application/presence_service.dart';
import 'package:aurora_music/features/account/application/sync_service.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_sync_remote.dart';

/// Creates account + sync + presence and links them to the controller: with a
/// session, the displayed name is the cloud username and its avatar replaces the
/// local one.
Future<void> connectAccount(AppController c) async {
  // Cloud services disabled (kCloudEnabled): no account is created; the rest of
  // Aurora does not depend on it.
  if (!c.online.enabled) return;
  final config = CloudConfig.fromEnvironment;
  final accounts = AccountService(config: config);
  c.accounts = accounts;
  final api = accounts.api;
  if (api != null) {
    c.sync = SyncService(
      accounts: accounts,
      database: c.database,
      preferences: c.preferences,
      onPulled: c.reloadLibrary,
      remote: CloudSyncRemote(api: api, preferences: c.preferences),
    );
    c.presence = CloudPresenceService(api: api);
  }
  String? lastAvatar;
  accounts.addListener(() {
    final p = accounts.profile;
    if (p == null) {
      c.presence?.setForeground(false);
      return;
    }
    if (p.username.isNotEmpty) unawaited(c.setProfileName(p.username));
    final url = p.avatarUrl;
    if (url != null && url != lastAvatar) {
      lastAvatar = url;
      unawaited(
        _downloadAvatar(
          url,
        ).then((b) => b == null ? null : c.setProfileAvatar(b)),
      );
    }
  });
  // Sync reacts to sign-in on its own; presence waits for a signed session.
  c.sync?.start();
  // Nothing here waits for the network: without a server (paused, no quota or
  // no connection) Aurora starts the same and retries on its own.
  Future<void> connect() async {
    if (!await c.online.available()) return;
    await accounts.init().timeout(
      const Duration(seconds: 10),
      onTimeout: () {},
    );
    if (!accounts.signedIn) return;
    await accounts.ensureProfile();
    c.presence?.start();
  }

  c.online.onRecovered(() => unawaited(connect()));
  unawaited(connect());
}

/// Downloads the public avatar PNG (https only, ≤ 64 KiB).
Future<Uint8List?> _downloadAvatar(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return null;
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final res = await (await http.getUrl(
      uri,
    )).close().timeout(const Duration(seconds: 15));
    if (res.statusCode != 200 || res.contentLength > 65536) return null;
    final out = BytesBuilder(copy: false);
    await for (final chunk in res) {
      out.add(chunk);
      if (out.length > 65536) return null;
    }
    return out.takeBytes();
  } catch (_) {
    return null;
  } finally {
    http.close(force: true);
  }
}
