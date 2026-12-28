import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/features/shell/presentation/spotify_home.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
  }) async {
    final controller = (await tester.runAsync(
      () => createTestController(
        spotifyConnect: SpotifyConnect(http.session),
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
