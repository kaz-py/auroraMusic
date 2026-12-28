import 'dart:convert';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/spotify_fixture.dart';

void main() {
  late OfflineSpotify http;
  late SpotifyConnect spotify;
  const local = Track(
    id: 'yt:refill000001',
    title: 'Local',
    artist: 'Artist',
    pageUrl: 'https://music.youtube.com/watch?v=refill000001',
    duration: Duration(minutes: 3),
  );

  setUp(() {
    http = OfflineSpotify();
    spotify = SpotifyConnect(http.session);
  });

  test(
    'playlists, private creation and edits use current item contracts',
    () async {
      http.onQuery = (_) => response({
        'items': [
          {'name': 'Sample', 'uri': playlistUri},
        ],
        'total': 42,
        'next': 'more',
      });
      final lists = await spotify.library(playlists: true, offset: 40);
      expect(lists.items.single.name, 'Sample');
      expect(lists.nextOffset, 41);
      expect(http.calls.single.uri.queryParameters['offset'], '40');
      await spotify.createPlaylist('  Jazz ');
      await spotify.changePlaylist(playlistUri, trackUri, add: true);
      await spotify.changePlaylist(playlistUri, trackUri, add: false);
      final path = '/v1/playlists/${playlistUri.split(':').last}/items';
      expect(http.calls.map((call) => '${call.method} ${call.uri.path}'), [
        'GET /v1/me/playlists',
        'POST /v1/me/playlists',
        'POST $path',
        'DELETE $path',
      ]);
      expect(jsonDecode(http.calls[1].body!), {
        'name': 'Jazz',
        'public': false,
      });
      expect(jsonDecode(http.calls[2].body!), {
        'uris': [trackUri],
      });
      expect(jsonDecode(http.calls[3].body!), {
        'items': [
          {'uri': trackUri},
        ],
      });
    },
  );

  test(
    'saved tracks and likes round-trip through the Spotify library',
    () async {
      final second = trackUri.replaceFirst('1', '2');
      http.onQuery = (call) => switch (call.uri.path) {
        '/v1/me/tracks' => response({
          'items': [
            {'track': trackData()},
            {'track': null},
          ],
        }),
        '/v1/me/library/contains' => response([false, true]),
        _ => response(null, status: 204),
      };
      expect(
        (await spotify.library(playlists: false)).items.single.uri,
        trackUri,
      );
      expect(await spotify.liked([trackUri, second]), {second});
      await spotify.setLiked(trackUri, true);
      await spotify.setLiked(trackUri, false);
      expect(http.calls[1].uri.queryParameters['uris'], '$trackUri,$second');
      expect(http.calls.skip(2).map((c) => c.method), ['PUT', 'DELETE']);
      for (final call in http.calls.skip(2)) {
        expect(call.uri.path, '/v1/me/library');
        expect(call.uri.queryParameters['uris'], trackUri);
      }
    },
  );

  test(
    'Connect filters unavailable devices and uses track and playlist contexts',
    () async {
      http.onQuery = (call) => switch (call.uri.path) {
        '/v1/me/player/devices' => response({
          'devices': [
            {'id': null, 'name': 'Unknown'},
            {'id': 'blocked', 'name': 'Private', 'is_restricted': true},
            {'id': 'device', 'name': 'Office', 'is_active': true},
          ],
        }),
        '/v1/me/player' when call.method == 'GET' => response({
          'item': trackData(),
          'is_playing': true,
          'device': {'name': 'Office'},
          'progress_ms': 12000,
        }),
        _ => response(null, status: 204),
      };
      expect((await spotify.devices()).single, (
        id: 'device',
        name: 'Office',
        active: true,
      ));
      await spotify.transfer('device');
      expect(jsonDecode(http.calls.last.body!), {
        'device_ids': ['device'],
      });
      await spotify.play(
        uris: [trackUri],
        playlist: playlistUri,
        deviceId: 'device',
      );
      expect(http.calls.last.uri.queryParameters['device_id'], 'device');
      expect(jsonDecode(http.calls.last.body!), {
        'context_uri': playlistUri,
        'offset': {'uri': trackUri},
      });
      await spotify.play(uris: [trackUri]);
      expect(jsonDecode(http.calls.last.body!), {
        'uris': [trackUri],
        'offset': {'position': 0},
      });
      final state = await spotify.playback();
      expect(state!.item?.name, 'Offline song');
      expect(state.device, 'Office');
      expect(state.playing, isTrue);
      expect(state.position, const Duration(seconds: 12));
      await spotify.seek(const Duration(seconds: 5));
      expect(http.calls.last.uri.queryParameters['position_ms'], '5000');
      await spotify.skip(forward: true);
      await spotify.skip(forward: false);
      await spotify.pause();
      await spotify.play();
      expect(http.calls.skip(6).map((c) => '${c.method} ${c.uri.path}'), [
        'POST /v1/me/player/next',
        'POST /v1/me/player/previous',
        'PUT /v1/me/player/pause',
        'PUT /v1/me/player/play',
      ]);
      expect(http.calls.last.body, isNull);
    },
  );

  test(
    'no active device and Premium errors never start a local fallback',
    () async {
      http.onQuery = (_) => response(null, status: 204);
      expect(await spotify.playback(), isNull);
      http.onQuery = (_) => response({
        'error': {'reason': 'NO_ACTIVE_DEVICE'},
      }, status: 404);
      await expectLater(
        spotify.play(),
        throwsA(isA<SpotifyException>().having((e) => e.status, 'status', 404)),
      );
      http.onQuery = (_) => response({
        'error': {'reason': 'PREMIUM_REQUIRED'},
      }, status: 403);
      await expectLater(
        spotify.play(),
        throwsA(
          isA<SpotifyException>().having(
            (e) => e.message,
            'reason',
            contains('Premium'),
          ),
        ),
      );
      expect(spotify.startedHere, isFalse);
      expect(http.session.connected, isTrue);
    },
  );

  test(
    'switch stops local playback, keeps the queue and blocks media actions',
    () async {
      final audio = FakeAudio();
      final c = await createTestController(
        audio: audio,
        tracks: [local],
        spotifyConnect: spotify,
      );
      addTearDown(() => closeTestController(c));
      expect(c.spotifyEnabled, isFalse);
      await c.playTrack(local);
      expect(audio.isPlaying, isTrue);
      audio.position = const Duration(seconds: 21);
      http.onQuery = (_) => response({'id': 'premium-user'});
      await c.setSpotifyEnabled(true);
      expect(c.spotifyEnabled, isTrue);
      expect(c.preferences.getBool('spotifyEnabled'), isTrue);
      expect(audio.isPlaying, isFalse);
      expect(c.preferences.getInt('position'), 21000);
      final before = audio.loadCount;
      await c.resumePlayback();
      await c.playQueueAt(0);
      await c.playTrack(local);
      await c.beginJamPlayback();
      expect(c.jamPlaybackActive, isFalse);
      expect(audio.isPlaying, isFalse);
      expect(audio.loadCount, before);
      await c.setSpotifyEnabled(false);
      await c.resumePlayback();
      expect(audio.isPlaying, isTrue);
      expect(audio.position, const Duration(seconds: 21));
      expect(c.preferences.getBool('spotifyEnabled'), isFalse);
    },
  );

  test(
    'free profile and an active Jam cannot displace local playback',
    () async {
      final c = await createTestController(spotifyConnect: spotify);
      addTearDown(() => closeTestController(c));
      http.onQuery = (_) => response({'product': 'free'});
      await expectLater(
        c.setSpotifyEnabled(true),
        throwsA(isA<SpotifyException>()),
      );
      expect(c.spotifyEnabled, isFalse);
      await c.beginJamPlayback();
      http.onQuery = (_) => response({'id': 'user'});
      await expectLater(
        c.setSpotifyEnabled(true),
        throwsA(isA<SpotifyException>()),
      );
      expect(c.jamPlaybackActive, isTrue);
      expect(c.spotifyEnabled, isFalse);
      await c.endJamPlayback();
    },
  );
}
