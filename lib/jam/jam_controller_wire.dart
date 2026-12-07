import '../core/models.dart';
import 'jam_controller.dart';
import 'jam_models.dart';

/// Converts local tracks to wire tracks and remembers them in the bridge.
List<JamTrack> jamWireTracks(JamController controller, Iterable<Track> tracks) {
  final online = <JamTrack>[], local = <JamTrack>[];
  for (final t in tracks) {
    try {
      final wire = JamTrack.fromTrack(t);
      controller.bridge.remember(t);
      (wire.localOnly ? local : online).add(wire);
    } on JamException {
      continue;
    }
  }
  return [...online, ...local]; // local only plays on this device
}
