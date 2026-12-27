import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/jam_flows.dart';
import 'package:aurora_music/features/jam/presentation/jam_page.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_idle.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_invite.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_phone.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _desktop = Size(1440, 900);
const _phone = Size(360, 740);

const _track = Track(
  id: 'a',
  title: 'Luz de agosto',
  artist: 'Marea Baja',
  pageUrl: 'https://youtu.be/a',
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<JamController> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = (await tester.runAsync(
    () => createTestController(
      tracks: const [_track],
      preferences: {'themeKind': 'modern'},
    ),
  ))!;
  final container = ProviderContainer(
    overrides: [controllerProvider.overrideWith((ref) => c)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AuroraApp()),
  );
  await _settle(tester);
  tester.widget<ShellNav>(find.byType(ShellNav)).navigate(9);
  await _settle(tester);
  return tester.widget<JamPage>(find.byType(JamPage)).jam!;
}

void _host(JamController jam) {
  jam.service
    ..connection = JamConnection.hosting
    ..participantId = 'host'
    ..invite = JamInvite.remote(
      code: 'K7M2QX',
      expiresAt: DateTime.now().add(const Duration(hours: 5)),
    )
    ..participants = const [
      JamParticipant(id: 'host', name: 'Vos', role: JamRole.host),
      JamParticipant(id: 'p2', name: 'lu.mendez'),
    ]
    ..queue = [
      JamQueueEntry(
        id: 'q1',
        addedBy: 'host',
        track: JamTrack.fromTrack(_track),
        status: JamEntryStatus.queued,
      ),
    ]
    ..notifyChanged();
}

Future<void> _close(WidgetTester tester, JamController jam) async {
  jam.service.connection = JamConnection.closed;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
}

void main() {
  for (final size in [_desktop, _phone]) {
    testWidgets('Modern Jam idle page shows the start and join cards $size', (
      tester,
    ) async {
      final jam = await _open(tester, size);
      expect(find.byType(ModernJamIdle), findsOneWidget);
      expect(find.text('Iniciar una Jam'), findsWidgets);
      expect(find.text('Unirme a una Jam'), findsOneWidget);
      expect(find.text('Unirme'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester, jam);
    });
  }

  testWidgets('Modern Jam session uses the phone board layout on a phone', (
    tester,
  ) async {
    final jam = await _open(tester, _phone);
    _host(jam);
    await _settle(tester);
    expect(find.byType(ModernJamPhone), findsOneWidget);
    expect(find.text('Anfitrión'), findsOneWidget);
    expect(find.text('K7M2QX'), findsOneWidget);
    expect(find.text('Invitar'), findsOneWidget);
    expect(find.text('Cola compartida'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, jam);
  });

  testWidgets('Modern invite and add sheets replace the shared ones', (
    tester,
  ) async {
    final jam = await _open(tester, _desktop);
    _host(jam);
    await _settle(tester);
    final context = tester.element(find.byType(JamPage));
    showJamInviteSheet(context, jam);
    await _settle(tester);
    expect(find.byType(ModernJamInviteSheet), findsOneWidget);
    expect(find.text('Compartir enlace'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ModernJamInviteSheet))).pop();
    await _settle(tester);

    showJamAddSheet(context, jam);
    await _settle(tester);
    expect(find.byType(ModernJamAddSheet), findsOneWidget);
    expect(find.text('Favoritos y recientes'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, jam);
  });

  testWidgets('Modern session panel uses the compact board blocks', (
    tester,
  ) async {
    final jam = await _open(tester, _desktop);
    _host(jam);
    await _settle(tester);
    showJamPanel(tester.element(find.byType(JamPage)), jam);
    await _settle(tester);
    expect(find.byType(ModernJamPhone), findsOneWidget);
    expect(find.text('Para entrar'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _close(tester, jam);
  });
}
