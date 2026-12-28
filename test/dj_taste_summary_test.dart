import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/dj/application/taste_summary.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = Track(id: 'a', title: 'A', artist: 'Ana', genres: ['Folk']);
const _b = Track(id: 'b', title: 'B', artist: 'Beto', genres: ['Rock']);
const _c = Track(id: 'c', title: 'C', artist: 'Carla', genres: ['Jazz']);

void main() {
  test('no signals gives an empty summary', () {
    final summary = summarizeTaste(
      library: const [_a, _b],
      favoriteIds: const {},
      playlists: const [],
      history: const [],
    );
    expect(summary.isEmpty, isTrue);
  });

  test('favorites outweigh seeds, history and playlists', () {
    final summary = summarizeTaste(
      library: const [_a, _b, _c],
      favoriteIds: const {'b'},
      playlists: const [
        MusicPlaylist(id: 'p', name: 'P', trackIds: ['c']),
      ],
      history: const [_a],
    );
    expect(summary.artists.map((a) => a.name), ['Beto', 'Ana', 'Carla']);
    expect(summary.genres, ['Rock', 'Folk', 'Jazz']);
  });

  test('seed artists count and the limits apply', () {
    final summary = summarizeTaste(
      library: const [_a, _b, _c],
      favoriteIds: const {},
      playlists: const [],
      history: const [],
      seedArtists: const ['carla', 'Nobody'],
      maxArtists: 1,
    );
    expect(summary.artists.single.name, 'Carla');
  });

  test('candidate source', () {
    const lists = [
      MusicPlaylist(id: 'p', name: 'P', trackIds: ['a']),
    ];
    expect(candidateSource(_a, lists), CandidateSource.playlist);
    expect(candidateSource(_b, lists), CandidateSource.library);
    expect(
      candidateSource(_a, lists, discovered: true),
      CandidateSource.youtube,
    );
  });
}
