import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_peer.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';

/// LAN hosting: binds an HTTP server on a private address and upgrades
/// authenticated WebSocket requests into guest peers.
extension JamServiceHosting on JamService {
  Future<void> host({
    required String address,
    required String name,
    Duration lifetime = const Duration(hours: 4),
  }) async {
    if (!isJamAddress(address, allowLoopback: allowLoopback) ||
        lifetime <= Duration.zero ||
        lifetime > const Duration(hours: 4)) {
      throw const JamException(
        'Selecciona una dirección privada de tu red local.',
      );
    }
    name = jamText(name, max: 32);
    await close();
    final generation = ++this.generation;
    try {
      final server = await _bindLan(InternetAddress(address));
      if (disposed || generation != this.generation) {
        await server.close(force: true);
        return;
      }
      this.server = server;
      server.idleTimeout = const Duration(seconds: 10);
      invite = JamInvite(
        address: address,
        port: server.port,
        sessionId: jamRandomSecret(16),
        accessToken: jamRandomSecret(),
        expiresAt: clock().add(lifetime),
      );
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
      server.listen(
        (request) {
          unawaited(
            _accept(request).catchError((Object _) async {
              try {
                request.response.statusCode = HttpStatus.forbidden;
                await request.response.close();
              } catch (_) {}
            }),
          );
        },
        onError: (_) {
          error = JamService.connectionHelp;
          notifyChanged();
        },
      );
      expiryTimer = Timer(lifetime, () {
        unawaited(close());
      });
      changed();
    } catch (_) {
      connection = JamConnection.closed;
      error = JamService.connectionHelp;
      notifyChanged();
      throw const JamException(JamService.connectionHelp);
    }
  }

  Future<HttpServer> _bindLan(InternetAddress address) async {
    try {
      return await HttpServer.bind(address, lanPort, backlog: 16);
    } on SocketException {
      return HttpServer.bind(address, 0, backlog: 16);
    }
  }

  Future<void> _accept(HttpRequest request) async {
    final session = invite;
    final remote = request.connectionInfo?.remoteAddress.address;
    if (pendingUpgrades >= 16 ||
        session == null ||
        !isHost ||
        !session.expiresAt.isAfter(clock()) ||
        remote == null ||
        !isJamAddress(remote, allowLoopback: allowLoopback) ||
        request.method != 'GET' ||
        request.uri.path != '/jam/${session.sessionId}' ||
        request.uri.hasQuery ||
        request.headers.value('origin') != null ||
        !_equalSecret(
          request.headers.value('authorization') ?? '',
          'Bearer ${session.accessToken}',
        ) ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    pendingUpgrades++;
    String? reservedId;
    try {
      final name = jamText(
        Uri.decodeComponent(request.headers.value('x-aurora-name') ?? ''),
        max: 32,
      );
      final requestedId = request.headers.value('x-aurora-participant');
      final requestedResume = request.headers.value('x-aurora-resume');
      String id;
      if (requestedId != null || requestedResume != null) {
        if (requestedId == null ||
            requestedResume == null ||
            requestedId == 'host' ||
            requestedId.length != 16 ||
            requestedResume.length != 43 ||
            !resumeTokens.containsKey(requestedId) ||
            !participants.any((person) => person.id == requestedId) ||
            joiningIds.contains(requestedId) ||
            !_equalSecret(resumeTokens[requestedId] ?? '', requestedResume) ||
            sockets.containsKey(requestedId)) {
          throw const JamException('Reconexión inválida.');
        }
        id = requestedId;
      } else {
        if (participants.length + pendingUpgrades > 16) {
          throw const JamException(
            'La Jam llegó a su límite de participantes.',
          );
        }
        id = jamRandomSecret(12);
      }
      joiningIds.add(id);
      reservedId = id;
      final socket = WebSocketPeer(await WebSocketTransformer.upgrade(request));
      if (!isHost || invite != session) {
        await socket.close();
        return;
      }
      sockets[id] = socket;
      resumeTokens.putIfAbsent(id, () => jamRandomSecret());
      final prior = participants.where((p) => p.id == id).firstOrNull;
      participants = [
        ...participants.where((p) => p.id != id),
        JamParticipant(
          id: id,
          name: name,
          permissions: prior?.permissions ?? const JamPermissions(),
        ),
      ];
      socket.add(
        jsonEncode({
          'kind': 'welcome',
          'participantId': id,
          'resumeToken': resumeTokens[id],
        }),
      );
      socket.listen(
        (message) => receiveCommand(id, message),
        onDone: () => peerDisconnected(id, socket),
        onError: (_) => peerDisconnected(id, socket),
      );
      changed();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
      } catch (_) {}
    } finally {
      if (reservedId != null) joiningIds.remove(reservedId);
      pendingUpgrades--;
    }
  }
}

bool _equalSecret(String left, String right) {
  if (left.isEmpty || left.length != right.length || left.length > 128) {
    return false;
  }
  var difference = 0;
  for (var i = 0; i < left.length; i++) {
    difference |= left.codeUnitAt(i) ^ right.codeUnitAt(i);
  }
  return difference == 0;
}
