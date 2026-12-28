import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_page.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _sizes = [Size(1440, 900), Size(360, 740)];

const _tracks = [
  Track(
    id: 'a',
    title: 'Luz de agosto',
    artist: 'Marea Baja',
    genres: ['Folk'],
    pageUrl: 'https://youtu.be/a',
  ),
  Track(
    id: 'b',
    title: 'Cables y jazmines',
    artist: 'Los Andenes',
    pageUrl: 'https://youtu.be/b',
  ),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<AppController> _open(WidgetTester tester, Size size, int section) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = (await tester.runAsync(
    () => createTestController(
      tracks: _tracks,
      preferences: {'themeKind': 'modern'},
    ),
  ))!;
  await tester.runAsync(() => c.toggleFavorite(_tracks.first));
  final container = ProviderContainer(
    overrides: [controllerProvider.overrideWith((ref) => c)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AuroraApp()),
  );
  await _settle(tester);
  tester.widget<ShellNav>(find.byType(ShellNav)).navigate(section);
  await _settle(tester);
  return c;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
}

void main() {
  for (final size in _sizes) {
    testWidgets('Modern DJ page fits $size', (tester) async {
      await _open(tester, size, 8);
      expect(find.text('Tu DJ'), findsOneWidget);
      expect(find.text('Con historial'), findsOneWidget);
      expect(find.text('Lo que pesa en tu gusto'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Arranque en frío'));
      await _settle(tester);
      expect(find.byKey(const ValueKey('dj-cold-start')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester);
    });

    testWidgets('Modern Jam session fits $size', (tester) async {
      await _open(tester, size, 9);
      final service = tester.widget<JamPage>(find.byType(JamPage)).jam!.service;
      service
        ..connection = JamConnection.hosting
        ..participantId = 'host'
        ..invite = JamInvite.remote(
          code: 'K7M2QX',
          expiresAt: DateTime.now().add(const Duration(hours: 5)),
        )
        ..participants = const [
          JamParticipant(id: 'host', name: 'Vos', role: JamRole.host),
        ]
        ..queue = [
          JamQueueEntry(
            id: 'q1',
            addedBy: 'host',
            track: JamTrack.fromTrack(_tracks.first),
            status: JamEntryStatus.queued,
          ),
        ]
        ..notifyChanged();
      await _settle(tester);
      expect(find.text('Para entrar'), findsOneWidget);
      expect(find.text('K7M2QX'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Cola compartida'),
        200,
        scrollable: find
            .ancestor(
              of: find.text('Para entrar'),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      expect(find.text('Cola compartida'), findsOneWidget);
      expect(tester.takeException(), isNull);
      service.connection = JamConnection.closed;
      await _close(tester);
    });
  }
}
