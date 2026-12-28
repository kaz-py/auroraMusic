import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/account/application/sync_overview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  test('counts the library and the changes waiting to be uploaded', () async {
    const track = Track(id: 'a', title: 'A', artist: 'Artist');
    final controller = await createTestController(
      tracks: const [track],
      playlists: const [
        MusicPlaylist(id: 'p', name: 'List', trackIds: ['a']),
      ],
    );
    addTearDown(() => closeTestController(controller));
    await controller.toggleFavorite(track);

    final overview = await readSyncOverview(controller);
    SyncRow row(SyncKind kind) =>
        overview.rows.singleWhere((r) => r.kind == kind);

    expect(row(SyncKind.favorites).count, 1);
    expect(row(SyncKind.favorites).pending, 1);
    expect(row(SyncKind.playlists).count, 1);
    expect(row(SyncKind.playlists).secondary, 1);
    expect(row(SyncKind.vetoes).pending, 0);
    expect(overview.pending, greaterThanOrEqualTo(1));
  });

  test('formats how long ago a change happened', () {
    final now = DateTime(2026, 3, 10, 12);
    String ago(DateTime at) => shortAgo(at, now: now);

    expect(ago(DateTime(2026, 3, 10, 11, 59, 50)), 'ahora');
    expect(ago(DateTime(2026, 3, 10, 11, 55)), 'hace 5 min');
    expect(ago(DateTime(2026, 3, 10, 10)), 'hace 2 h');
    expect(ago(DateTime(2026, 3, 9, 21, 40)), 'ayer 21:40');
    expect(ago(DateTime(2026, 3, 1)), '1/3');
  });
}
