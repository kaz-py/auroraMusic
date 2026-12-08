import 'package:aurora_music/features/account/application/account_wiring.dart';
import 'package:aurora_music/core/feature_flags.dart';
import 'package:aurora_music/core/online_status.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'jam_sync_test.dart' show peer;
import 'support/fake_jam_backend.dart';
import 'support/fakes.dart';

void main() {
  // This exercises the real production switch: cloud enabled by default.
  setUp(() => cloudServicesOverride = false);
  tearDown(() => cloudServicesOverride = true);

  test('el interruptor general de producción está activado', () {
    // If the cloud is turned off again, this test reminds us to revisit.
    expect(kCloudEnabled, isTrue);
  });

  test('apagado, ni se prueba el servidor ni se crea la cuenta', () async {
    final c = await createTestController();
    addTearDown(() => closeTestController(c));
    var probes = 0;
    c.online = OnlineStatus(
      preferences: c.preferences,
      enabled: false,
      probe: (_) async {
        probes++;
        return true;
      },
    );

    expect(await c.online.available(force: true), isFalse);
    await connectAccount(c);

    expect(probes, 0);
    expect(c.accounts, isNull, reason: 'no se creó la cuenta de la nube');
    expect(c.sync, isNull);
  });

  test(
    'apagado, la Jam funciona en red local y explica lo de internet',
    () async {
      final backend = FakeJamBackend();
      final host = await peer(backend);
      host.app.online = OnlineStatus(
        preferences: host.app.preferences,
        enabled: false,
      );

      expect(host.jam.remoteAvailable, isFalse);
      expect(host.jam.remoteProblem, contains('red local'));

      expect(await host.jam.startHosting(name: 'Ana'), isTrue);
      expect(
        host.jam.service.invite!.isRemote,
        isFalse,
        reason: 'va por la LAN',
      );
      expect(backend.rooms, isEmpty);
      await host.jam.service.disconnect();

      expect(
        await host.jam.startHosting(name: 'Ana', mode: JamHostMode.online),
        isFalse,
      );
      expect(host.jam.error, contains('desactivada temporalmente'));
    },
  );
}
