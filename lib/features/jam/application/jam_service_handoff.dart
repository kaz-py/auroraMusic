import 'dart:async';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';

/// Host handover in online mode: the previous host announces the new one and
/// the target claims the room on the server.
extension JamServiceHandoff on JamService {
  void receiveHandoffNotice(String to, String from) {
    // The notice may arrive twice (from the host and from the server).
    if (to != uid || transport == null || isHost || handingOff) return;
    handingOff = true;
    final epoch = generation;
    unawaited(() async {
      try {
        final claimed = await transport!.claimHost(room!.code);
        if (disposed || generation != epoch || claimed.hostUid != uid) return;
        await becomeHost(
          claimed,
          previousHostUid: room!.hostUid == 'unknown' ? from : room!.hostUid,
        );
      } catch (failure) {
        error = remoteErrorOf(failure);
        notifyChanged();
      } finally {
        handingOff = false;
      }
    }());
  }

  /// After 60 s without a host, the server decides whether this guest (the
  /// oldest one) may inherit the room.
  Future<void> claimAbandoned() async {
    hostLostTimer = null;
    final transport = this.transport, room = this.room;
    if (transport == null ||
        room == null ||
        isHost ||
        stopRetry ||
        handingOff) {
      return;
    }
    handingOff = true;
    final epoch = generation;
    try {
      final claimed = await transport.claimHost(room.code);
      if (disposed || generation != epoch || claimed.hostUid != uid) return;
      await becomeHost(claimed, previousHostUid: room.hostUid);
    } catch (_) {
      error = 'El anfitrión sigue ausente. Puedes esperar o salir de la Jam.';
      notifyChanged();
    } finally {
      handingOff = false;
    }
  }

  /// Assumes the room with the last snapshot received: the previous host goes
  /// from `host` to its uid and the new host takes the `host` id.
  Future<void> becomeHost(
    JamRoomInfo room, {
    required String previousHostUid,
  }) async {
    final transport = this.transport!;
    if (isHost || disposed || room.hostUid != uid) return;
    generation++;
    final myId = participantId;
    await client?.close();
    client = null;
    pingTimer?.cancel();
    retryTimer?.cancel();
    hostLostTimer?.cancel();
    hostLostTimer = null;
    String swap(String id) => id == 'host'
        ? previousHostUid
        : id == myId
        ? 'host'
        : id;
    participants =
        [
              for (final p in participants)
                p.copyWith(
                  role: p.id == myId
                      ? JamRole.host
                      : p.id == 'host'
                      ? JamRole.coHost
                      : null,
                ),
            ]
            .map(
              (p) => JamParticipant(
                id: swap(p.id),
                name: p.name,
                connected: p.connected,
                permissions: p.id == myId ? JamPermissions.all : p.permissions,
                role: p.role,
                muted: p.id == myId ? false : p.muted,
                listening: p.listening,
              ),
            )
            .toList();
    final moved = {for (final e in avatars.entries) swap(e.key): e.value};
    avatars
      ..clear()
      ..addAll(moved);
    if (localAvatar != null) avatars['host'] = localAvatar!;
    queue = [
      for (final e in queue)
        JamQueueEntry(
          id: e.id,
          track: e.track,
          addedBy: swap(e.addedBy),
          status: e.status,
          up: e.up,
          down: e.down,
          suggestedFor: e.suggestedFor == null ? null : swap(e.suggestedFor!),
        ),
    ];
    participantId = 'host';
    this.room = room;
    uid = uid.isEmpty ? myId : uid;
    invite = JamInvite.remote(code: room.code, expiresAt: room.expiresAt);
    connection = JamConnection.hosting;
    error = null;
    await startRemoteHub(transport, room);
    startBeat();
    changed();
  }
}
