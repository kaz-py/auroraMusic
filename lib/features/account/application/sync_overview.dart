import 'dart:math';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/data/library_snapshot_store.dart';
import 'package:aurora_music/features/account/data/sync_store.dart';
import 'package:aurora_music/features/dj/application/taste_summary.dart';

/// The data types a snapshot carries.
enum SyncKind { favorites, playlists, history, taste, vetoes }

/// What one data type holds on this device and what still has to go up.
class SyncRow {
  const SyncRow({
    required this.kind,
    required this.count,
    this.secondary = 0,
    this.pending = 0,
    this.changedAt,
  });

  final SyncKind kind;

  /// Favorites, playlists, heard songs, taste artists or vetoed artists.
  final int count;

  /// Songs in playlists, taste genres or vetoed songs.
  final int secondary;
  final int pending;

  /// Newest pending change; null when nothing is pending or it has no date.
  final DateTime? changedAt;
}

class SyncOverview {
  const SyncOverview(this.rows);
  final List<SyncRow> rows;

  int get pending => rows.fold(0, (sum, row) => sum + row.pending);
}

/// Large enough to count every artist and genre of a library.
const _countAll = 1 << 20;

/// Reads the per-type counts from the library and the pending changes from the
/// local sync marks. It writes nothing.
Future<SyncOverview> readSyncOverview(AppController c) async {
  final meta = {
    for (final kind in LibrarySnapshotStore.mainKinds)
      kind: await c.database.readSyncMeta(kind),
  };
  SyncRow row(SyncKind kind, int count, [int secondary = 0]) {
    final dirty = [
      for (final entry in meta[kind.name]!.values)
        if (entry.dirty) entry,
    ];
    final newest = dirty.fold(0, (at, entry) => max(at, entry.updatedAt));
    return SyncRow(
      kind: kind,
      count: count,
      secondary: secondary,
      pending: dirty.length,
      changedAt: newest > 0
          ? DateTime.fromMillisecondsSinceEpoch(newest)
          : null,
    );
  }

  final taste = summarizeTaste(
    library: c.tracks,
    favoriteIds: c.favoriteIds,
    playlists: c.playlists,
    history: c.recentTracks,
    maxArtists: _countAll,
    maxGenres: _countAll,
  );
  final uid = c.accounts?.profile?.id;
  final store = c.sync?.store;
  return SyncOverview([
    row(SyncKind.favorites, c.favoriteIds.length),
    row(
      SyncKind.playlists,
      c.playlists.length,
      c.playlists.fold(0, (sum, p) => sum + p.trackIds.length),
    ),
    row(
      SyncKind.history,
      meta['history']!.values.where((entry) => !entry.deleted).length,
    ),
    row(SyncKind.taste, taste.artists.length, taste.genres.length),
    SyncRow(
      kind: SyncKind.vetoes,
      count: c.vetoedArtists.length,
      secondary: c.dislikedTracks.length,
      pending: uid != null && store is LibrarySnapshotStore
          ? store.pendingVetoes(uid)
          : 0,
    ),
  ]);
}

/// «hace 2 min», «hace 1 h», «ayer 21:40» or the date.
String shortAgo(DateTime at, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final elapsed = today.difference(at);
  if (elapsed.inMinutes < 1) return 'ahora';
  if (elapsed.inHours < 1) return 'hace ${elapsed.inMinutes} min';
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (days == 0) return 'hace ${elapsed.inHours} h';
  if (days == 1) {
    return 'ayer ${at.hour}:${at.minute.toString().padLeft(2, '0')}';
  }
  return '${at.day}/${at.month}';
}
