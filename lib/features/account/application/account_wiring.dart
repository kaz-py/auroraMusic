import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/cloud_snapshot_remote.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/account/domain/snapshot.dart';

/// Creates account + sync and links them to the controller: with a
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
    c.sync = SnapshotSyncService(
      accounts: accounts,
      preferences: c.preferences,
      onPulled: c.reloadLibrary,
      remote: CloudSnapshotRemote(api: api, preferences: c.preferences),
      store: LibrarySnapshotStore(
        database: c.database,
        preferences: c.preferences,
        vetoRows: () => c.djVetoRows,
        applyVetoes: (items) => _applyVetoes(c, items),
      ),
    );
  }
  bindAccountProfile(c, accounts);
  // Sync reacts to sign-in on its own.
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
  }

  c.online.onRecovered(() => unawaited(connect()));
  unawaited(connect());
}

void bindAccountProfile(AppController c, AccountService accounts) {
  String? lastAvatar;
  String? previousUid;
  var generation = 0;
  accounts.addListener(() {
    final p = accounts.profile;
    if (previousUid != p?.id) {
      final signingIn = previousUid == null && p != null;
      previousUid = p?.id;
      generation++;
      c.listenClaim.value = null;
      c.database.listensRevision.value++;
      if (signingIn) {
        final count = c.database.engine.anonymousPlays().toInt();
        if (count > 0) {
          c.listenClaim.value = (
            uid: p.id,
            name: p.username,
            count: count,
            generation: generation,
          );
        }
      }
    }
    if (p == null) return;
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
}

/// Applies the vetoes/dislikes that won the snapshot merge to the DJ feedback
/// already persisted on this device.
Future<void> _applyVetoes(
  AppController controller,
  List<SnapshotItem> items,
) async {
  final wantedTracks = <String, Track>{};
  final wantedArtists = <String, String>{};
  for (final item in items) {
    if (item.deleted) continue;
    final type = item.payload['type'];
    if (type == 'track') {
      final id = item.payload['track_id'];
      if (id is! String || id.isEmpty) continue;
      wantedTracks[id] = Track(
        id: id,
        title: item.payload['title'] is String
            ? item.payload['title']! as String
            : id,
        artist: item.payload['artist'] is String
            ? item.payload['artist']! as String
            : '',
      );
    } else if (type == 'artist') {
      final artist = item.payload['artist'];
      if (artist is! String || artist.trim().isEmpty) continue;
      wantedArtists[artist.trim().toLowerCase()] = artist.trim();
    }
  }
  for (final track in controller.dislikedTracks) {
    if (!wantedTracks.containsKey(track.id)) {
      await controller.undoDislike(track);
    }
  }
  for (final entry in wantedTracks.entries) {
    if (!controller.dislikedTracks.any((track) => track.id == entry.key)) {
      await controller.dislikeTrack(entry.value);
    }
  }
  for (final artist in controller.vetoedArtists) {
    if (!wantedArtists.containsKey(artist.trim().toLowerCase())) {
      await controller.undoVetoArtist(artist);
    }
  }
  for (final artist in wantedArtists.values) {
    if (!controller.vetoedArtists.any(
      (current) => current.trim().toLowerCase() == artist.toLowerCase(),
    )) {
      await controller.vetoArtist(artist);
    }
  }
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
