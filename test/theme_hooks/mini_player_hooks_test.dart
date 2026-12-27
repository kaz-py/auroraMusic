import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';

import '../support/fakes.dart';

Track _t(String id) => Track(
  id: id,
  title: 'Title $id',
  artist: 'Artist $id',
  artworkUrl: 'https://covers.test/$id.jpg',
  duration: const Duration(minutes: 3),
);

void main() {
  test('upcoming exposes the next three queue tracks', () async {
    final tracks = [
      for (final id in ['a', 'b', 'c', 'd', 'e']) _t(id),
    ];
    final c = await createTestController(tracks: tracks);
    addTearDown(() => closeTestController(c));
    c.queue = tracks;
    c.queueIndex = 0;

    var state = MiniPlayerState.fromController(c);
    expect(state.upcoming.map((e) => e.track.id), ['b', 'c', 'd']);
    expect(state.upcoming.first.title, 'Title b');
    expect(state.upcoming.first.artist, 'Artist b');
    expect(state.upcoming.first.artworkUrl, 'https://covers.test/b.jpg');

    c.queueIndex = 3;
    state = MiniPlayerState.fromController(c);
    expect(state.upcoming.map((e) => e.track.id), ['e']);

    c.queueIndex = 4;
    expect(MiniPlayerState.fromController(c).upcoming, isEmpty);

    c.queueIndex = 0;
    c.shuffle = true;
    expect(MiniPlayerState.fromController(c).upcoming, isEmpty);
  });

  group('suppressFor', () {
    Future<void> mount(
      WidgetTester tester,
      dynamic controller, {
      MiniPlayerSuppressor? suppressFor,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox()),
              MiniPlayerHost(
                controller: controller,
                section: 0,
                rail: false,
                placement: MiniPlayerPlacement.body,
                themes: {
                  for (final kind in const [
                    'atelier',
                    'modern',
                    'brasa',
                    'slush',
                  ])
                    kind: MiniPlayerTheme(
                      build: (context, state, actions, {required wide}) =>
                          const SizedBox(key: ValueKey('mini'), height: 56),
                    ),
                },
                onOpenPlayer: () {},
                onTogglePlay: () {},
                suppressFor: suppressFor,
              ),
            ],
          ),
        ),
      ),
    );

    testWidgets('never suppresses by default and hides when asked', (
      tester,
    ) async {
      final track = _t('a');
      final controller = (await tester.runAsync(
        () => createTestController(tracks: [track]),
      ))!;
      addTearDown(() => closeTestController(controller));
      controller.queue = [track];
      controller.queueIndex = 0;

      await mount(tester, controller);
      expect(find.byKey(const ValueKey('mini')), findsOneWidget);

      await mount(
        tester,
        controller,
        suppressFor: (_, _, {required rail}) => true,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('mini')), findsNothing);
    });
  });

  test('only Modern suppresses the mini player (in Studio)', () {
    for (final kind in AuroraThemeKind.values) {
      expect(
        shellChromeFor(kind).miniPlayerSuppressor,
        kind == AuroraThemeKind.modern ? isNotNull : isNull,
        reason: '$kind',
      );
    }
  });
}
