import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a participant can vote down and withdraw the vote', () async {
    final host = JamService(allowLoopback: true);
    addTearDown(host.close);
    await host.host(address: '127.0.0.1', name: 'Host');
    host.addTrack(
      JamTrack.fromTrack(
        const Track(
          id: 'yt:abcdefghijk',
          title: 'Song',
          artist: 'Artist',
          pageUrl: 'https://www.youtube.com/watch?v=abcdefghijk',
        ),
      ),
    );
    final id = host.queue.single.id;
    host.vote(id, -1);
    expect(host.queue.single.down, [host.participantId]);
    expect(host.queue.single.score, -1);
    host.vote(id, 0);
    expect(host.queue.single.down, isEmpty);
    expect(() => host.vote(id, -2), throwsA(isA<JamException>()));
  });
}
