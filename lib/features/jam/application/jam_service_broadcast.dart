import 'dart:convert';
import 'package:aurora_music/features/jam/application/jam_peer.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';

/// State propagation to guests and notification of local listeners.
extension JamServiceBroadcast on JamService {
  /// Bumps the revision, broadcasts the new state and notifies listeners.
  void changed() {
    revision++;
    broadcast();
    notifyChanged();
  }

  void broadcast() {
    if (!isHost) return;
    _pruneParticipants();
    avatars.removeWhere((id, _) => !participants.any((p) => p.id == id));
    final data = jsonEncode({
      'kind': 'state',
      'revision': revision,
      'mode': mode.name,
      'queue': queue.map((e) => e.toJson()).toList(),
      'participants': participants.map((p) => p.toJson()).toList(),
      'playback': playback?.toJson(),
      'rules': rules.toJson(),
    });
    for (final socket in sockets.values) {
      jamSendTo(socket, data);
    }
  }

  /// Online mode does not keep absent participants without songs (cap 16).
  void _pruneParticipants() {
    if (!isRemote) return;
    participants = [
      for (final p in participants)
        if (p.id == 'host' ||
            p.connected ||
            queue.any((e) => e.addedBy == p.id))
          p,
    ];
  }

  /// Marks a guest as disconnected when its socket closes while hosting.
  void peerDisconnected(String id, JamPeer socket) {
    if (sockets[id] != socket) return;
    sockets.remove(id);
    avatarPeers.remove(id);
    participants = participants
        .map((p) => p.id == id ? p.copyWith(connected: false) : p)
        .toList();
    if (isHost) changed();
  }
}
