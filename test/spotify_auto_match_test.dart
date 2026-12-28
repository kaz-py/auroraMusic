import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// YouTube solo conoce «Hit Song» de «Artist».
class _YoutubeSource extends FakeSource {
  @override
  Future<SearchPage> searchPage(
    String query,
    SearchKind kind, {
    String? continuation,
  }) async => SearchPage(
    tracks: query.contains('Hit Song')
        ? const [
            Track(
              id: 'yt:abcdefghijk',
              title: 'Hit Song',
              artist: 'Artist',
              duration: Duration(minutes: 3),
              pageUrl: 'https://www.youtube.com/watch?v=abcdefghijk',
            ),
          ]
        : const [],
  );
}

void main() {
  test(
    'playing a pending track retries a cached miss and persists its Japanese match',
    () async {
      const pending = Track(
        id: 'spotify:track:pending',
        title: 'Usseewa',
        artist: 'Ado',
        duration: Duration(minutes: 2, seconds: 47),
        spotifyMatchPending: true,
      );
      final source = FakeSource();
      final c = await createTestController(tracks: [pending], source: source);
      addTearDown(() => closeTestController(c));
      await c.playTrack(pending);
      expect(c.audio.isPlaying, isFalse);
      expect(c.error, contains('elige su video de YouTube'));
      source.searchMatches = const [
        Track(
          id: 'yt:abcdefghijk',
          title: 'うっせぇわ',
          artist: 'Ado - Topic',
          duration: Duration(seconds: 167),
          pageUrl: 'https://www.youtube.com/watch?v=abcdefghijk',
        ),
      ];
      await c.playQueueAt(0);
      expect(c.audio.isPlaying, isTrue);
      expect(c.error, isNull);
      expect(c.currentTrack?.id, pending.id);
      expect(c.currentTrack?.title, 'Usseewa');
      expect(c.currentTrack?.pageUrl, source.searchMatches.single.pageUrl);
      expect(
        (await c.database.readTracks()).single.isPendingSpotifyMatch,
        isFalse,
      );
    },
  );
  test(
    'legacy friend imports recover audio for playback and playlist retries',
    () async {
      const song = Track(
        id: 'spotify_list_old',
        title: 'Hit Song',
        artist: 'Artist',
      );
      const imported = Track(
        id: 'old-import',
        title: 'Hit Song',
        artist: 'Artist',
      );
      final c = await createTestController(
        tracks: [song, imported],
        source: _YoutubeSource(),
        playlists: [
          MusicPlaylist(
            id: 'friend',
            name: 'From a friend',
            origin: PlaylistOrigin.friend,
            trackIds: [song.id, imported.id],
          ),
        ],
      );
      addTearDown(() => closeTestController(c));
      await c.playTrack(song);
      expect(c.audio.isPlaying, isTrue);
      expect(
        c.currentTrack?.pageUrl,
        'https://www.youtube.com/watch?v=abcdefghijk',
      );
      await c.downloadPlaylist('friend', [song, imported]);
      while (c.downloads.any((job) => job.isActive)) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(c.downloads, hasLength(2));
      expect(
        c.downloads.every((job) => job.status == DownloadStatus.completed),
        isTrue,
      );
      expect(
        (await c.database.readTracks()).every(
          (t) => t.pageUrl != null && t.isLocal,
        ),
        isTrue,
      );
    },
  );

  test('playlist queue resolves Spotify and skips an unmatched song', () async {
    const tracks = [
      Track(
        id: 'missing',
        title: 'Missing',
        artist: 'Nobody',
        spotifyMatchPending: true,
      ),
      Track(
        id: 'hit',
        title: 'Hit Song',
        artist: 'Artist',
        spotifyMatchPending: true,
      ),
    ];
    final c = await createTestController(
      source: _YoutubeSource(),
      tracks: tracks,
    );
    addTearDown(() => closeTestController(c));
    await c.downloadPlaylist('spotify', tracks);
    while (c.downloads.any((j) => j.isActive)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.downloads.last.status, DownloadStatus.failed);
    expect(c.downloads.last.error, contains('coincidencia'));
    final hit = c.downloads.first;
    expect(hit.status, DownloadStatus.completed);
    expect(hit.track.pageUrl, 'https://www.youtube.com/watch?v=abcdefghijk');
    expect(hit.track.isPendingSpotifyMatch, isFalse);
    expect(c.tracks.singleWhere((t) => t.isLocal).id, 'hit');
  });

  test('lo importado de Spotify se empareja solo con YouTube', () async {
    final c = await createTestController(source: _YoutubeSource());
    addTearDown(() => closeTestController(c));
    (int, int)? finished;
    c.onSpotifyMatchFinished = (matched, total) => finished = (matched, total);

    await c.importSpotifyPlaylists([
      const SpotifyImportPlaylist(
        name: 'Lista',
        tracks: [
          SpotifyImportTrack(title: 'Hit Song', artist: 'Artist'),
          SpotifyImportTrack(title: 'Sin versión', artist: 'Nadie'),
        ],
      ),
    ]);
    for (var i = 0; i < 100 && finished == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(finished, (1, 2));
    final byTitle = {for (final t in c.tracks) t.title: t};
    expect(byTitle['Hit Song']!.isPendingSpotifyMatch, isFalse);
    expect(
      byTitle['Hit Song']!.pageUrl,
      'https://www.youtube.com/watch?v=abcdefghijk',
    );
    // Sin coincidencia fiable queda pendiente para elegirla a mano.
    expect(byTitle['Sin versión']!.isPendingSpotifyMatch, isTrue);
    expect(c.spotifyMatching, isFalse);
  });
}
