import 'package:aurora_music/features/fmtracker/application/fmtracker_stats.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('artist lookup encodes the name and deduplicates genres', () async {
    final client = FmTrackerClient(
      transport: (r) async {
        expect(r.uri.path, '/v1/artists');
        expect(r.uri.queryParameters['name'], 'R&B / Pop');
        return const FmResponse(
          200,
          '{"genres":[{"name":" Rock "},{"name":"rock"},{"name":"Jazz"}]}',
        );
      },
    );
    expect(await client.artistGenres('R&B / Pop', 'token'), ['rock', 'jazz']);
  });
}
