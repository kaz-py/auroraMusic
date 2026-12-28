import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an online invite never expires but a local one does', () {
    final past = DateTime.utc(2026, 1, 1);
    final now = DateTime.utc(2026, 1, 2);
    expect(
      JamInvite.remote(code: 'ABCD2345', expiresAt: past).isValidAt(now),
      isTrue,
    );
    final local = JamInvite(
      address: '192.168.1.5',
      port: 4000,
      sessionId: 's' * 22,
      accessToken: 't' * 43,
      expiresAt: past,
    );
    expect(local.isValidAt(now), isFalse);
    expect(local.isValidAt(DateTime.utc(2025, 12, 31)), isTrue);
  });
}
