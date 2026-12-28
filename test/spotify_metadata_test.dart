import 'dart:async';
import 'dart:io';

import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/sources/application/spotify_browser_controller.dart';
import 'package:aurora_music/features/sources/application/spotify_metadata_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/spotify_fixture.dart';

void main() {
  late OfflineSpotify http;
  late SpotifyMetadataProvider provider;
  late DateTime now;

  setUp(() {
    http = OfflineSpotify();
    now = DateTime.utc(2026);
    provider = SpotifyMetadataProvider(session: http.session, clock: () => now);
  });
  tearDown(() => provider.close());

  test(
    'maps Web API tracks, explicitly supplied genres and safe artwork',
    () async {
      final data = trackData()..['genres'] = [' Jazz ', 'Jazz', ''];
      data['album']['images'] = [
        {'url': 'http://example.org/insecure'},
        {'url': 'https://example.org/art.png'},
      ];
      http.onQuery = (_) => response(searchData(items: [data]));
      final page = await provider.search(' artist & title ', limit: 50);
      final request = http.calls.single;
      expect(request.method, 'GET');
      expect(request.uri.path, '/v1/search');
      expect(request.uri.queryParameters, {
        'q': 'artist & title',
        'type': 'track',
        'limit': '10',
        'offset': '0',
      });
      final track = page.items.single.track!;
      expect(track.spotifyUri, trackUri);
      expect(track.spotifyMatchPending, isTrue);
      expect(track.artist, 'Offline artist');
      expect(track.album, 'Offline album');
      expect(track.genres, ['Jazz']);
      expect(track.artworkUrl, 'https://example.org/art.png');
      expect(track.duration, const Duration(seconds: 123));
      expect(track.pageUrl, isNull);
      expect(
        mapSpotifyEntity(trackData(), SpotifyEntityType.track)!.track!.genres,
        isEmpty,
      );
    },
  );

  test('artist, album and playlist results retain type and owner', () async {
    for (final uri in [artistUri, albumUri, playlistUri]) {
      final type = SpotifyEntityType.values.byName(uri.split(':')[1]);
      http.onQuery = (call) => response({
        '${type.name}s': {
          'items': [
            {
              'name': 'Result',
              'uri': uri,
              'owner': {'display_name': 'Owner'},
            },
          ],
        },
      });
      final entity = (await provider.search('Result', type: type)).items.single;
      expect(entity.uri, uri);
      expect(entity.type, type);
      expect(entity.track, isNull);
      if (type == SpotifyEntityType.playlist) expect(entity.subtitle, 'Owner');
    }
  });

  test(
    'deduplicates pending searches, expires cached pages and bounds cache',
    () async {
      await Future.wait([provider.search('one'), provider.search('one')]);
      await provider.search('one');
      expect(http.calls, hasLength(1));
      now = now.add(const Duration(minutes: 6));
      await provider.search('one');
      expect(http.calls, hasLength(2));
      for (var i = 0; i < 128; i++) {
        await provider.search('item $i');
      }
      await provider.search('one');
      expect(http.calls, hasLength(131));
      await http.session.disconnect();
      await expectLater(
        provider.search('one'),
        throwsA(isA<SpotifyMetadataException>()),
      );
    },
  );

  test('limits concurrency and cancels queued searches when closed', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    http.onQuery = (call) async {
      if (http.calls.length == 3) started.complete();
      await release.future;
      return response(searchData());
    };
    final requests = List.generate(6, (i) => provider.search('track $i'));
    final expectations = requests
        .map(
          (request) =>
              expectLater(request, throwsA(isA<SpotifyMetadataException>())),
        )
        .toList();
    await started.future;
    provider.close();
    await Future.wait(expectations.skip(3));
    release.complete();
    await Future.wait(expectations);
    expect(http.calls, hasLength(3));
  });

  test(
    'input validation prevents requests outside the search window',
    () async {
      for (final action in [
        () => provider.search(' '),
        () => provider.search('x' * 301),
        () => provider.search('x', offset: 1000),
        () => provider.search('x', limit: 0),
        () => provider.details(
          const SpotifyMetadataEntity(
            type: SpotifyEntityType.album,
            uri: 'https://other.example/album/abc',
            name: 'item',
          ),
        ),
      ]) {
        await expectLater(action(), throwsA(isA<SpotifyMetadataException>()));
      }
      expect(http.calls, isEmpty);
      expect(http.tokens, isEmpty);
    },
  );

  test(
    'malformed pages and network errors are sanitized and not cached',
    () async {
      for (final failure in [
        () => response({
          'tracks': {'items': 'sensitive'},
        }),
        () => response({'error': 'sensitive'}, status: 503),
        () => throw const SocketException('sensitive'),
      ]) {
        http.onQuery = (_) => failure();
        await expectLater(
          provider.search('query'),
          throwsA(
            isA<SpotifyMetadataException>().having(
              (e) => e.message,
              'message',
              isNot(contains('sensitive')),
            ),
          ),
        );
      }
      http.onQuery = null;
      expect(
        (await provider.search('query')).items.single.name,
        'Offline song',
      );
    },
  );

  test(
    'transport rejects oversized streamed responses before parsing',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        request.response.write('data exceeding the limit');
        request.response.close();
      });
      const transport = IoCloudHttpTransport(maxResponseBytes: 8);
      await expectLater(
        transport.send('GET', Uri.parse('http://127.0.0.1:${server.port}/')),
        throwsA(isA<HttpException>()),
      );
    },
  );

  test(
    'playlist paging skips null, local and episode entries using the raw offset',
    () async {
      http.onQuery = (_) => response({
        'total': 15,
        'next': 'https://api.spotify.com/v1/playlists/next',
        'items': [
          {'item': null},
          {'item': trackData()..['is_local'] = true},
          {'item': trackData(uri: trackUri.replaceFirst('track', 'episode'))},
          {'item': trackData()},
          {'track': trackData(name: 'Legacy response')},
        ],
      });
      final details = await provider.details(
        const SpotifyMetadataEntity(
          type: SpotifyEntityType.playlist,
          uri: playlistUri,
          name: 'List',
        ),
        offset: 3,
      );
      expect(
        http.calls.single.uri.path,
        '/v1/playlists/${playlistUri.split(':').last}/items',
      );
      expect(details.tracks.map((t) => t.title), [
        'Offline song',
        'Legacy response',
      ]);
      expect(details.nextOffset, 8);
      expect(details.total, 15);
    },
  );

  test('album details attach parent artwork to simplified tracks', () async {
    http.onQuery = (_) => response({
      'items': [trackData()..remove('album')],
    });
    final details = await provider.details(
      const SpotifyMetadataEntity(
        type: SpotifyEntityType.album,
        uri: albumUri,
        name: 'Record',
        artworkUrl: 'https://example.org/a',
      ),
    );
    expect(details.tracks.single.album, 'Record');
    expect(details.tracks.single.artworkUrl, 'https://example.org/a');
    expect(details.hasMore, isFalse);
  });

  test(
    'artist details use track search with artist filter on Personal',
    () async {
      final details = await provider.details(
        const SpotifyMetadataEntity(
          type: SpotifyEntityType.artist,
          uri: artistUri,
          name: 'Offline artist',
        ),
      );
      expect(
        http.calls.single.uri.queryParameters['q'],
        'artist:"Offline artist"',
      );
      expect(details.tracks.single.spotifyUri, trackUri);
    },
  );

  test('browser detail failure is independent from search', () async {
    http.onQuery = (call) => call.uri.path.contains('/albums/')
        ? response({}, status: 503)
        : response(searchData());
    final browser = SpotifyBrowserController(provider: provider);
    addTearDown(browser.dispose);
    await browser.search('x');
    final opening = browser.openDetails(
      const SpotifyMetadataEntity(
        type: SpotifyEntityType.album,
        uri: albumUri,
        name: 'Album',
      ),
    );
    expect(browser.detailLoading, isTrue);
    await opening;
    expect(browser.detailLoading, isFalse);
    expect(browser.detailError, isNotNull);
    expect(browser.error, isNull);
    expect(browser.items, hasLength(1));
    browser.closeDetails();
    expect(browser.detailError, isNull);
  });

  test(
    'browser ignores late old searches and deduplicates page items',
    () async {
      final old = Completer<CloudHttpResponse>();
      final oldStarted = Completer<void>();
      http.onQuery = (call) {
        if (call.uri.queryParameters['q'] == 'old') {
          oldStarted.complete();
          return old.future;
        }
        return response(
          searchData(more: call.uri.queryParameters['offset'] == '0'),
        );
      };
      final browser = SpotifyBrowserController(provider: provider);
      addTearDown(browser.dispose);
      final first = browser.search('old');
      await oldStarted.future;
      await browser.search('new');
      old.complete(response(searchData(items: [trackData(name: 'Old stale')])));
      await first;
      expect(browser.query, 'new');
      expect(browser.items.single.name, 'Offline song');
      await browser.loadMore();
      expect(browser.items, hasLength(1));
      expect(browser.loading, isFalse);
      expect(browser.page!.hasMore, isFalse);
    },
  );

  test('browser exposes a safe error and clears empty searches', () async {
    http.onQuery = (_) => response({}, status: 500);
    final browser = SpotifyBrowserController(provider: provider);
    addTearDown(browser.dispose);
    final search = browser.search('x');
    expect(browser.loading, isTrue);
    await search;
    expect(browser.loading, isFalse);
    expect(browser.error, isNotNull);
    await browser.search('');
    expect(browser.items, isEmpty);
    expect(browser.error, isNull);
  });
}
