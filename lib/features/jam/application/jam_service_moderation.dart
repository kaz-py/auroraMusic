import 'dart:async';
import 'dart:convert';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';

/// Host moderation and room settings (online mode mirrors them on the server).
extension JamServiceModeration on JamService {
  void requireHost() {
    if (!isHost) throw const JamException('Solo el anfitrión puede hacer eso.');
  }

  Future<void> kick(String id, {bool ban = false}) async {
    requireHost();
    if (id == 'host') return;
    final peer = sockets[id];
    if (isRemote) await transport!.kick(room!.code, id, ban: ban);
    jamSendTo(peer, jsonEncode({'kind': 'kicked'}));
    sockets.remove(id);
    unawaited(peer?.close());
    participants = [
      for (final p in participants)
        if (p.id == id) p.copyWith(connected: false) else p,
    ];
    changed();
  }

  Future<void> setMuted(String id, bool muted) async {
    requireHost();
    if (isRemote) await transport!.setMuted(room!.code, id, muted);
    participants = [
      for (final p in participants) p.id == id ? p.copyWith(muted: muted) : p,
    ];
    changed();
  }

  Future<void> setCoHost(String id, bool on) async {
    requireHost();
    if (isRemote) await transport!.setCoHost(room!.code, id, on);
    participants = [
      for (final p in participants)
        if (p.id == id)
          p.copyWith(
            role: on ? JamRole.coHost : JamRole.guest,
            permissions: on ? JamPermissions.all : const JamPermissions(),
          )
        else
          p,
    ];
    changed();
  }

  Future<void> setRules(JamRules next) async {
    requireHost();
    if (isRemote) {
      await transport!.setAccess(
        room!.code,
        open: next.open,
        maxGuests: next.maxGuests,
      );
    }
    rules = next;
    changed();
  }

  /// Changes the room code; the previous one stops working.
  Future<void> rotateCode() async {
    requireHost();
    if (!isRemote) throw const JamException('Solo disponible en Jam en línea.');
    final code = await transport!.rotateCode(room!.code);
    room = JamRoomInfo(
      code: code,
      hostUid: room!.hostUid,
      expiresAt: room!.expiresAt,
    );
    invite = JamInvite.remote(code: code, expiresAt: room!.expiresAt);
    changed();
  }
}
