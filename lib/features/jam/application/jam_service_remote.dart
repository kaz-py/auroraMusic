import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/data/transport/jam_hub.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_jam_channel.dart';

/// Name of this platform as announced to the online transport.
String remoteDeviceName() => Platform.isAndroid
    ? 'android'
    : Platform.isWindows
    ? 'windows'
    : 'other';

/// Online Jam (cloud WebRTC transport). It reuses the LAN Jam protocol: the
/// host is still the source of truth and the Worker only authenticates the
/// signaling room.
extension JamServiceRemote on JamService {
  Future<void> hostRemote(
    JamTransport transport, {
    required String name,
  }) async {
    if (!transport.available) {
      throw JamException(
        transport.unavailableReason ?? 'Jam en línea no disponible.',
      );
    }
    name = jamCleanName(name, fallback: 'Anfitrión');
    await close();
    final generation = ++this.generation;
    stopRetry = false;
    try {
      final uid = await transport.signIn();
      final room = await transport.createRoom(
        name: name,
        device: remoteDeviceName(),
      );
      if (disposed || generation != this.generation) {
        unawaited(transport.closeRoom(room.code).catchError((Object _) {}));
        return;
      }
      this.transport = transport;
      this.room = room;
      this.uid = uid;
      invite = JamInvite.remote(code: room.code, expiresAt: room.expiresAt);
      connection = JamConnection.hosting;
      participantId = 'host';
      participants = [
        JamParticipant(
          id: 'host',
          name: name,
          role: JamRole.host,
          permissions: JamPermissions.all,
        ),
      ];
      if (localAvatar != null) avatars['host'] = localAvatar!;
      error = null;
      await startRemoteHub(transport, room);
      startBeat();
      changed();
    } catch (failure) {
      await closeRemoteSession();
      connection = JamConnection.closed;
      error = remoteErrorOf(failure);
      notifyChanged();
      throw JamException(error!);
    }
  }

  Future<void> startRemoteHub(JamTransport transport, JamRoomInfo room) async {
    final channel = transport.openChannel(room.code, asHost: true);
    if (channel is WebRtcJamChannel) {
      rules = rules.copyWith(maxGuests: rules.maxGuests.clamp(1, 14));
      channel.onAuthority = (previous, host, present) {
        if (disposed ||
            !isHost ||
            host != uid ||
            this.hub?.channel != channel) {
          return;
        }
        rules = rules.copyWith(
          open: channel.open,
          maxGuests: channel.maxGuests,
        );
        notifyChanged();
      };
    }
    final hub = JamHubHost(channel, hostUid: uid, now: clock);
    if (background) hub.pause();
    this.hub = hub;
    hub.arrivals.listen((peer) => unawaited(_admit(peer)));
    channel.online.listen((online) {
      if (disposed || !isHost || this.hub != hub) return;
      logState('host channel online=$online');
      if (online) {
        hubWatch?.cancel();
        retryAttempt = 0;
        error = null;
        broadcast();
      } else if (channel is WebRtcJamChannel && channel.endedByServer) {
        // A replaced socket must not close the new owner's room.
        this.transport = null;
        endRemote(channel.failure ?? 'La sesión de Jam terminó.');
        return;
      } else {
        error = channel.failure ?? 'Sin conexión; reconectando la Jam…';
        watchHub();
      }
      notifyChanged();
    });
    try {
      await channel.track();
    } catch (_) {
      if (this.hub == hub) {
        this.hub = null;
        await hub.close();
      }
      rethrow;
    }
  }

  /// The server already verified the identity (`from`); role, name and mute
  /// are read from the server's member list.
  Future<void> _admit(JamHubPeer peer) async {
    final id = peer.uid;
    try {
      final rows = await transport!.members(room!.code);
      final row = rows.where((m) => m.uid == id).firstOrNull;
      if (row == null || row.role == JamRole.host || !isHost) {
        await peer.close();
        return;
      }
      sockets.remove(id);
      sockets[id] = peer;
      final prior = participants.where((p) => p.id == id).firstOrNull;
      participants = [
        ...participants.where((p) => p.id != id),
        JamParticipant(
          id: id,
          name: jamCleanName(row.name),
          role: row.role,
          muted: row.muted,
          permissions: row.role == JamRole.coHost
              ? JamPermissions.all
              : prior?.role == JamRole.guest
              ? prior!.permissions
              : const JamPermissions(),
          listening: prior?.listening ?? true,
        ),
      ];
      peer.add(
        jsonEncode({
          'kind': 'welcome',
          'participantId': id,
          'resumeToken': 'remote',
        }),
      );
      peer.listen(
        (m) => receiveCommand(id, m),
        onDone: () => peerDisconnected(id, peer),
      );
      changed();
    } catch (_) {
      await peer.close();
    }
  }

  void startBeat() {
    beatTimer?.cancel();
    beatTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      heartbeatNow();
      if (background) announceBackground(true); // the notice expires alone
    });
  }

  void heartbeatNow() {
    final room = this.room;
    if (room == null) return;
    final session = generation;
    transport?.heartbeat(room.code).catchError((Object failure) {
      if (disposed || generation != session || this.room != room) return;
      logState('heartbeat failed: ${failure.runtimeType}');
      if (isHost) {
        watchHub();
      } else if (!background && connection == JamConnection.connected) {
        ping();
      }
    });
  }

  /// The online host tells guests that it goes to the background (`s` seconds
  /// of grace, 0 = already back). Only those coming from the host
  /// (JamGuestPeer) obey it. LAN does not need this: there is no presence.
  void announceBackground(bool background) {
    final hub = this.hub;
    if (hub == null || !isHost) return;
    hub.broadcast(jsonEncode({'kind': 'bg', 's': background ? 60 : 0}));
  }

  /// If the host channel is still down after returning, it is reopened.
  void watchHub() {
    final hub = this.hub;
    if (!isHost ||
        disposed ||
        hub?.channel.isOnline == true ||
        hubWatch?.isActive == true) {
      return;
    }
    final session = generation;
    final delay = hubRecoveryDelay * (1 << retryAttempt.clamp(0, 3));
    logState('host retry in ${delay.inMilliseconds}ms');
    hubWatch = Timer(delay, () async {
      if (disposed ||
          generation != session ||
          this.hub != hub ||
          !isHost ||
          hub?.channel.isOnline == true) {
        return;
      }
      final transport = this.transport, room = this.room;
      if (transport == null || room == null) return;
      this.hub = null;
      try {
        await hub?.close(); // guests resume with their `hello`
        if (disposed || generation != session || !isHost) return;
        await startRemoteHub(transport, room);
        if (disposed || generation != session || !isHost) return;
        retryAttempt = 0;
        error = null;
        logState('host channel recovered');
        broadcast();
      } catch (failure) {
        if (disposed || generation != session || !isHost) return;
        retryAttempt++;
        error = remoteErrorOf(failure);
        logState('host recovery failed: ${failure.runtimeType}');
        watchHub();
      }
      notifyChanged();
    });
  }
}
