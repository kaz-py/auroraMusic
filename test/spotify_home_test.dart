import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/song_card.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_storage.dart';
import 'package:aurora_music/features/library/presentation/playlist_views/playlist_photo_menu.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/features/shell/presentation/spotify_home.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/spotify_fixture.dart';

const _review = ValueKey('spotify-connect-review');

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_review),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/ui-review').create(recursive: true);
    await File(
      'build/ui-review/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    for (final font in {
      'Newsreader': 'assets/fonts/newsreader/Newsreader-Variable.ttf',
      'Inter': 'assets/fonts/inter/Inter-Variable.ttf',
      'IBM Plex Mono': 'assets/fonts/ibm_plex_mono/IBMPlexMono-Regular.ttf',
      'Manrope': 'assets/fonts/manrope/Manrope-Variable.ttf',
      'Geist Mono': 'assets/fonts/geist_mono/GeistMono-Variable.ttf',
      'DM Sans': 'assets/fonts/dm_sans/DMSans-Variable.ttf',
      'DM Mono': 'assets/fonts/dm_mono/DMMono-Regular.ttf',
      'Fraunces': 'assets/fonts/fraunces/Fraunces-Variable.ttf',
      'Bricolage Grotesque':
          'assets/fonts/bricolage_grotesque/BricolageGrotesque-Variable.ttf',
      'Plus Jakarta Sans':
          'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
      'Aurora Symbols':
          'assets/fonts/material_symbols_outlined/MaterialSymbolsOutlined.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  Future<AppController> mount(
    WidgetTester tester,
    OfflineSpotify http, {
    String theme = 'atelier',
    bool enabled = true,
    FmTrackerService? tracker,
  }) async {
    final controller = (await tester.runAsync(
      () => createTestController(
        spotifyConnect: SpotifyConnect(http.session),
        fmtracker: tracker,
        preferences: {
          'spotifyEnabled': enabled,
          'themeKind': enabled ? theme : 'modern',
        },
      ),
    ))!;
    addTearDown(
      () => tester.runAsync(() async {
        await controller.closed;
        await controller.supportDirectory.delete(recursive: true);
      }),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    tester.view
      ..physicalSize = enabled ? const Size(360, 740) : const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [controllerProvider.overrideWith((ref) => controller)],
        child: const RepaintBoundary(key: _review, child: AuroraApp()),
      ),
    );
    await tester.pumpAndSettle();
    if (!enabled) {
      tester.widget<ShellNav>(find.byType(ShellNav)).navigate(7);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Cola y reproducción automática').first);
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(find.text('Usar Spotify por defecto'));
      await tester.pumpAndSettle();
    }
    return controller;
  }

  for (final spotify in [true, false]) {
    testWidgets(
      '${spotify ? 'Spotify' : 'YouTube Music'} syncs likes only when connected and playlists on request',
      (tester) async {
        final http = OfflineSpotify()
          ..onQuery = (call) => switch (call.uri.path) {
            '/v1/me/player' => response(null, status: 204),
            '/v1/me/playlists' => response({
              'items': [
                {'uri': playlistUri, 'name': 'Weekend'},
              ],
            }),
            '/v1/me/library/contains' => response([false]),
            '/v1/me/library' => response(null, status: 204),
            _ when call.method == 'GET' => response({
              'items': [
                {'item': trackData()},
              ],
            }),
            _ => response({'snapshot_id': 'rev'}),
          };
        SharedPreferences.setMockInitialValues({});
        final requests = <FmRequest>[];
        final tracker = FmTrackerService(
          preferences: await SharedPreferences.getInstance(),
          tokenStore: SecureTokenStore(),
          queueStore: MemoryListenQueueStore(),
          client: FmTrackerClient(
            transport: (request) async {
              if (request.uri.path == '/v1/me') {
                return const FmResponse(200, '{"username":"ana"}');
              }
              requests.add(request);
              return switch (request.uri.path) {
                '/v1/tracks' => const FmResponse(
                  200,
                  '{"id":42,"you":{"loved":false}}',
                ),
                '/v1/auth/login' => const FmResponse(
                  200,
                  '{"token":"temporary","user":{"username":"ana"}}',
                ),
                '/v1/me/playlists' => const FmResponse(
                  200,
                  '{"items":[{"id":5,"title":"Already saved","has":true},{"id":7,"title":"Road trip","has":false}]}',
                ),
                _ => const FmResponse(204, ''),
              };
            },
          ),
        );
        await tracker.init();
        final c = await mount(tester, http, enabled: spotify, tracker: tracker);
        const track = Track(
          id: 'yt:abcdefghijk',
          title: 'Offline song (Official Video)',
          artist: 'Offline artist - Topic',
          pageUrl: 'https://music.youtube.com/watch?v=abcdefghijk',
        );
        if (spotify) {
          await tester.tap(find.text('Weekend'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Añadir a Me gusta'));
        } else {
          showSongCard(
            tester.element(find.byType(ShellNav)),
            c,
            track,
            const Offset(24, 64),
          );
          await tester.pumpAndSettle();
          expect(find.text('FMTracker'), findsOneWidget);
          await tester.runAsync(
            () => tester.tap(find.text('Añadir a favoritos')),
          );
        }
        await tester.pumpAndSettle();
        expect(requests, isEmpty);
        expect(tracker.enabled, isFalse);
        expect(tracker.connected, isFalse);
        await _capture(tester, spotify ? 'spotify-offer' : 'youtube-offer');
        await tester.tap(find.widgetWithText(SnackBarAction, 'FMTracker'));
        await tester.pumpAndSettle();
        expect(find.text('Conectar FMTracker'), findsOneWidget);
        expect(requests, isEmpty);
        final token = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(token, 'player');
        final connect = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Conectar'),
        );
        await tester.ensureVisible(connect);
        await tester.tap(connect);
        await tester.pumpAndSettle();
        expect(tracker.connected, isTrue);
        expect(tracker.enabled, isFalse);
        expect(requests.single.uri.queryParameters, {
          'artist': 'Offline artist',
          'title': 'Offline song',
        });
        expect(requests.single.headers['Authorization'], 'Bearer player');
        await _capture(
          tester,
          spotify ? 'spotify-fmtracker' : 'youtube-fmtracker',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Me gusta'),
          ),
        );
        await tester.pumpAndSettle();
        expect(requests.last.method, 'PUT');
        expect(requests.last.uri.path, '/v1/me/loves/tracks/42');
        expect(requests.last.body, isNull);
        if (spotify) {
          await tester.tap(find.byTooltip('Opciones de Offline song'));
          await tester.pumpAndSettle();
          expect(find.text('Guardar en FMTracker'), findsOneWidget);
          await tester.tap(find.text('Añadir a playlist'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Weekend').last);
        } else {
          await tester.runAsync(() async {
            await c.createPlaylist('Weekend');
            await c.addToPlaylist(c.playlists.single, track);
          });
        }
        await tester.pumpAndSettle();
        expect(requests, hasLength(2));
        await tester.tap(find.widgetWithText(SnackBarAction, 'FMTracker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Añadir a playlist'));
        await tester.pumpAndSettle();
        final password = find.byType(TextField).last;
        expect(tester.widget<TextField>(password).obscureText, isTrue);
        await tester.enterText(password, 'test-only');
        await tester.tap(find.text('Ver playlists'));
        await tester.pumpAndSettle();
        expect(find.text('Ya está en esta lista'), findsOneWidget);
        expect(
          tester
              .widget<ListTile>(find.widgetWithText(ListTile, 'Already saved'))
              .enabled,
          isFalse,
        );
        expect(requests.last.uri.queryParameters, {'track': '42'});
        await tester.tap(find.text('Road trip'));
        await tester.pumpAndSettle();
        expect(requests.skip(3).map((r) => '${r.method} ${r.uri.path}'), [
          'POST /v1/auth/login',
          'GET /v1/me/playlists',
          'PUT /v1/playlists/7/tracks/42',
          'POST /v1/auth/logout',
        ]);
        expect(requests[3].headers, isNot(contains('Authorization')));
        expect(
          requests
              .skip(4)
              .every((r) => r.headers['Authorization'] == 'Bearer temporary'),
          isTrue,
        );
        expect(await tracker.tokenStore.read(), 'player');
        expect(find.text('Añadida a «Road trip» en FMTracker'), findsOneWidget);
        requests.clear();
        if (spotify) {
          await tester.tap(find.byTooltip('Quitar de Me gusta'));
          await tester.pumpAndSettle();
          expect(requests, isEmpty);
          await tester.tap(find.byTooltip('Añadir a Me gusta'));
        } else {
          await tester.runAsync(() => c.toggleFavorite(track));
          expect(requests, isEmpty);
          await tester.runAsync(() => c.toggleFavorite(track));
          await tester.pump();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        await tester.pumpAndSettle();
        expect(requests.map((r) => '${r.method} ${r.uri.path}'), [
          'GET /v1/tracks',
          'PUT /v1/me/loves/tracks/42',
        ]);
        expect(find.byType(AlertDialog), findsNothing);
        if (!spotify) {
          showPlaylistPhotoMenu(
            tester.element(find.byType(ShellNav)),
            c,
            c.playlists.single,
            const Offset(24, 64),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Enviar a FMTracker'));
          await tester.pumpAndSettle();
          expect(find.text('Ver playlists'), findsOneWidget);
          await _capture(tester, 'fmtracker-playlist');
          await tester.enterText(find.byType(TextField).last, 'test-only');
          await tester.tap(find.text('Ver playlists'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Road trip'));
          await tester.pumpAndSettle();
          expect(requests.skip(2).map((r) => r.uri.path), [
            '/v1/auth/login',
            '/v1/me/playlists',
            '/v1/tracks',
            '/v1/playlists/7/tracks/42',
            '/v1/auth/logout',
          ]);
        }
        if (!spotify) {
          showSongCard(
            tester.element(find.byType(ShellNav)),
            c,
            track,
            const Offset(24, 64),
          );
          await tester.pumpAndSettle();
          await _capture(tester, 'youtube-song-card');
          expect(find.text('Descargar audio'), findsOneWidget);
          await tester.tap(
            find
                .descendant(
                  of: find.byType(Wrap),
                  matching: find.text('FMTracker'),
                )
                .last,
          );
          await tester.pumpAndSettle();
          expect(find.text('Guardar en FMTracker'), findsOneWidget);
          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'FMTracker counts confirmed Connect playback once and honors opt-out',
    (tester) async {
      final http = OfflineSpotify();
      var now = DateTime.utc(2026, 12, 28);
      var seconds = 0;
      var playing = true;
      var privateSession = false;
      var uri = trackUri;
      http.onQuery = (call) {
        if (call.uri.path != '/v1/me/player') return response({'items': []});
        if (uri.isEmpty) return response(null, status: 204);
        return response({
          'is_playing': playing,
          'device': {'is_private_session': privateSession},
          'progress_ms': seconds * 1000,
          'item': trackData(
            uri: uri,
            name: uri == trackUri ? 'First' : 'Second',
          )..['duration_ms'] = 80000,
        });
      };
      final requests = <FmRequest>[];
      SharedPreferences.setMockInitialValues({});
      final tracker = FmTrackerService(
        preferences: await SharedPreferences.getInstance(),
        tokenStore: SecureTokenStore(),
        queueStore: MemoryListenQueueStore(),
        clock: () => now,
        client: FmTrackerClient(
          transport: (request) async {
            if (request.uri.path == '/v1/me') {
              return const FmResponse(200, '{"username":"ana"}');
            }
            requests.add(request);
            if (request.uri.path == '/v1/now-playing') {
              return const FmResponse(204, '');
            }
            return const FmResponse(200, '{"results":["accepted"]}');
          },
        ),
      );
      await tracker.init();
      await tracker.connect('sessionkey1234567890abcdef');
      await tracker.setEnabled(true);
      final c = await mount(tester, http, tracker: tracker);
      final submissions = requests.where((r) => r.uri.path == '/v1/scrobbles');
      Future<void> advance(int elapsed, int position) async {
        seconds = position;
        final delta = Duration(seconds: elapsed);
        now = now.add(delta);
        await tester.pump(delta);
        await tester.pump();
      }

      await advance(4, 4);
      expect(requests.single.uri.path, '/v1/now-playing');
      expect(jsonDecode(requests.single.body!)['title'], 'First');
      await advance(10, 4); // The UI clock moved; the device did not.
      playing = false;
      await advance(10, 4);
      expect(requests.last.method, 'DELETE');
      await advance(20, 4);
      playing = true;
      await advance(20, 4);
      await advance(4, 24); // A seek must not count as 20 seconds of listening.
      await advance(10, 34);
      await c.audio
          .pause(); // An idle local backend must not clear the Connect session.
      await advance(10, 44);
      await advance(10, 54);
      expect(submissions, isEmpty);
      await advance(10, 64);
      await advance(10, 74);
      final submission = submissions.single;
      final payload = jsonDecode(submission.body!)['scrobbles'].single as Map;
      expect(payload['artist'], 'Offline artist');
      expect(payload['title'], 'First');
      expect(payload['album'], 'Offline album');
      expect(payload['duration_ms'], 80000);
      expect(submission.body, isNot(contains('spotify:')));
      expect(submission.body, isNot(contains('access-')));
      uri = trackUri.replaceFirst('1', '2');
      await advance(6, 0);
      await advance(4, 4);
      expect(jsonDecode(requests.last.body!)['title'], 'Second');
      expect(submissions, hasLength(1));
      uri = '';
      await advance(10, 0);
      expect(requests.last.method, 'DELETE');

      final cleared = requests.length;
      privateSession = true;
      uri = trackUri;
      await advance(20, 0);
      await advance(4, 4);
      await advance(10, 14);
      expect(requests, hasLength(cleared));
      privateSession = false;
      uri = trackUri.replaceFirst(':track:', ':episode:');
      await advance(10, 0);
      await advance(4, 4);
      await advance(10, 14);
      expect(requests, hasLength(cleared));

      await tracker.setEnabled(false);
      final before = requests.length;
      uri = trackUri;
      await advance(20, 0);
      await advance(20, 20);
      await advance(20, 40);
      expect(requests, hasLength(before));
      await tester.tap(find.byType(NavigationDestination).last);
      await tester.pumpAndSettle();
      expect(find.text('FMTracker'), findsOneWidget);
      await tester.tap(find.text('Servicios en línea de Aurora'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('online-check')), findsOneWidget);
    },
  );

  testWidgets(
    'settings select Spotify for a linked account and can remove the session',
    (tester) async {
      final http = OfflineSpotify()
        ..onQuery = (call) => switch (call.uri.path) {
          '/v1/me' => response({'id': 'user'}),
          '/v1/me/player' => response(null, status: 204),
          _ => response({'items': []}),
        };
      final controller = await mount(tester, http, enabled: false);
      expect(find.textContaining('Ahora usas YouTube Music'), findsOneWidget);
      await _capture(tester, 'spotify-provider-toggle');
      await tester.tap(find.text('Usar Spotify por defecto'));
      await tester.pumpAndSettle();
      expect(controller.spotifyEnabled, isTrue);
      expect(find.byType(SpotifyHome), findsOneWidget);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desconectar Spotify'));
      await tester.pumpAndSettle();
      expect(controller.spotifyEnabled, isFalse);
      expect(http.session.connected, isFalse);
      expect(find.byType(ShellNav), findsOneWidget);
    },
  );

  testWidgets(
    'unlinked users can cancel client setup without changing providers',
    (tester) async {
      final http = OfflineSpotify(linked: false);
      final controller = await mount(tester, http, enabled: false);
      await tester.tap(find.text('Usar Spotify por defecto'));
      await tester.pumpAndSettle();
      expect(find.text(SpotifyConnect.redirect), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(controller.spotifyEnabled, isFalse);
      expect(http.tokens, isEmpty);
    },
  );

  testWidgets(
    'restored Spotify mode browses, likes, edits playlists and starts Connect without local audio',
    (tester) async {
      var liked = false;
      var playing = false;
      final http = OfflineSpotify();
      http.onQuery = (call) {
        switch (call.uri.path) {
          case '/v1/me/player':
            return playing
                ? response({
                    'item': trackData(),
                    'is_playing': true,
                    'progress_ms': 22000,
                    'device': {'name': 'Office'},
                  })
                : response(null, status: 204);
          case '/v1/me/playlists':
            return response({
              'items': [
                {
                  'uri': playlistUri,
                  'name': 'Weekend',
                  'owner': {'display_name': 'Aurora'},
                },
              ],
            });
          case '/v1/me/tracks':
            return response({
              'items': [
                if (liked) {'track': trackData()},
              ],
            });
          case '/v1/search':
            return response(searchData());
          case '/v1/me/library/contains':
            return response([liked]);
          case '/v1/me/library':
            liked = call.method == 'PUT';
            return response(null, status: 204);
          case '/v1/me/player/play':
            playing = true;
            return response(null, status: 204);
          case '/v1/me/player/pause':
            playing = false;
            return response(null, status: 204);
          default:
            expect(call.uri.path, endsWith('/items'));
            return call.method == 'GET'
                ? response({
                    'items': [
                      {'item': trackData()},
                    ],
                  })
                : response({'snapshot_id': 'rev'});
        }
      };
      final controller = await mount(tester, http);
      expect(find.byType(SpotifyHome), findsOneWidget);
      await tester.tap(find.text('Weekend'));
      await tester.pumpAndSettle();
      expect(find.text('Offline artist'), findsOneWidget);
      await tester.tap(find.byTooltip('Añadir a Me gusta'));
      await tester.pumpAndSettle();
      expect(liked, isTrue);
      await tester.tap(find.byType(NavigationDestination).at(2));
      await tester.pumpAndSettle();
      expect(find.text('Offline song'), findsOneWidget);
      await tester.tap(find.byTooltip('Opciones de Offline song'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir a playlist'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekend'));
      await tester.pumpAndSettle();
      expect(jsonDecode(http.calls.last.body!), {
        'uris': [trackUri],
      });
      await tester.tap(find.byType(NavigationDestination).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Offline');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Quitar de Me gusta'), findsOneWidget);
      await tester.tap(find.text('Offline song'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pausar Spotify'), findsOneWidget);
      expect(controller.audio.isPlaying, isFalse);
      expect(playing, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _capture(tester, 'spotify-connect-search');
      await tester.tap(find.byType(NavigationDestination).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usar Spotify por defecto'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(playing, isFalse);
      expect(controller.spotifyEnabled, isFalse);
      expect(find.byType(SpotifyHome), findsNothing);
    },
  );

  for (final theme in ['atelier', 'modern', 'brasa', 'slush']) {
    testWidgets(
      '$theme: narrow enlarged UI, desktop navigation and unavailable device',
      (tester) async {
        final http = OfflineSpotify()
          ..onQuery = (call) => switch (call.uri.path) {
            '/v1/me/player' => response(null, status: 204),
            '/v1/me/player/play' => response({}, status: 404),
            '/v1/me/player/devices' => response({'devices': []}),
            _ => response({
              'items': [
                {'name': 'Long playlist name ' * 6, 'uri': playlistUri},
              ],
            }),
          };
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await mount(tester, http, theme: theme);
        expect(find.textContaining('Long playlist name'), findsOneWidget);
        await tester.tap(find.byTooltip('Reproducir en Spotify'));
        await tester.pumpAndSettle();
        expect(find.textContaining('No hay dispositivos'), findsOneWidget);
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(NavigationDestination).last);
        await tester.pumpAndSettle();
        expect(find.text('Desconectar Spotify'), findsOneWidget);
        if (theme == 'modern') {
          await _capture(tester, 'spotify-connect-settings');
        }
        tester.view.physicalSize = const Size(1200, 800);
        await tester.pumpAndSettle();
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
