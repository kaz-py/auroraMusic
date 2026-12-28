import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_suggestions.dart';

/// Host-side command handling and the client-side command senders.
extension JamServiceCommands on JamService {
  /// Validates and dispatches one frame received from a guest socket.
  void receiveCommand(String id, Object? message) {
    try {
      if (!isHost || invite == null || !invite!.isValidAt(clock())) {
        return;
      }
      _takeRequest(id);
      // Only the avatar (base64 of up to 24 KiB) may exceed 8 KiB.
      final isAvatar =
          message is String && message.startsWith('{"kind":"avatar"');
      final data = jamDecodeMessage(message, maxBytes: isAvatar ? 40960 : 8192);
      _command(id, data);
    } on JamException catch (failure) {
      jamSendTo(
        sockets[id],
        jsonEncode({
          'kind': 'error',
          'code':
              {
                'permissions',
                'rate',
                'full',
                'limit',
                'muted',
              }.contains(failure.message)
              ? failure.message
              : 'invalid',
        }),
      );
      if (failure.message == 'rate') {
        unawaited(sockets[id]?.close(WebSocketStatus.policyViolation));
      }
    } catch (_) {
      jamSendTo(sockets[id], jsonEncode({'kind': 'error', 'code': 'invalid'}));
    }
  }

  void _command(String id, Map<String, dynamic> data) {
    final participant = participants
        .where((p) => p.id == id && p.connected)
        .firstOrNull;
    if (participant == null) throw const JamException('permissions');
    if (isRemote &&
        participant.muted &&
        !const {'ping', 'listen', 'leave', 'avatar'}.contains(data['kind'])) {
      throw const JamException('muted');
    }
    switch (data['kind']) {
      case 'add':
        jamKeys(data, {'kind', 'track', 'suggested'});
        addToQueue(id, participant, data);
      case 'suggest':
        jamKeys(data, {'kind', 'items'});
        receiveSuggestions(id, participant, data);
      case 'vote':
        jamKeys(data, {'kind', 'entryId', 'v'});
        receiveVote(id, participant, data);
      case 'voteskip':
        jamKeys(data, {'kind'});
        receiveVoteSkip(id, participant);
      case 'pause':
        jamKeys(data, {'kind', 'play'});
        if (!participant.permissions.pause || data['play'] is! bool) {
          throw const JamException('permissions');
        }
        unawaited(onPlayPause?.call(data['play'] as bool));
      case 'avatar':
        jamKeys(data, {'kind', 'data'});
        receiveAvatarCommand(id, data);
      case 'listen':
        jamKeys(data, {'kind', 'on'});
        if (data['on'] is! bool) throw const JamException('invalid');
        participants = [
          for (final p in participants)
            p.id == id ? p.copyWith(listening: data['on'] as bool) : p,
        ];
        changed();
      case 'remove':
        jamKeys(data, {'kind', 'entryId'});
        removeFromQueue(id, participant, data);
      case 'reorder':
        jamKeys(data, {'kind', 'entryId', 'to'});
        reorderQueue(id, participant, data);
      case 'skip':
        jamKeys(data, {'kind'});
        if (!participant.permissions.skip) {
          throw const JamException('permissions');
        }
        unawaited(
          onSkip?.call().catchError((Object _) {
            error = 'No se pudo avanzar la reproducción.';
            notifyChanged();
          }),
        );
      case 'ping':
        jamKeys(data, {'kind', 'sent'});
        final sent = jamInt(data['sent'], max: 8640000000000000);
        jamSendTo(
          sockets[id],
          jsonEncode({
            'kind': 'pong',
            'sent': sent,
            'serverTimeMs': clock().millisecondsSinceEpoch,
          }),
        );
      case 'leave':
        jamKeys(data, {'kind'});
        // Keep public author information for existing queue entries,
        // invalidate reconnect permission.
        resumeTokens.remove(id);
        unawaited(sockets[id]?.close());
      default:
        throw const JamException('invalid');
    }
  }

  void addTrack(JamTrack track) =>
      _sendCommand({'kind': 'add', 'track': track.toJson()});
  void remove(String entryId) =>
      _sendCommand({'kind': 'remove', 'entryId': entryId});
  void reorder(String entryId, int to) =>
      _sendCommand({'kind': 'reorder', 'entryId': entryId, 'to': to});
  void skip() => _sendCommand({'kind': 'skip'});

  /// Publishes this device's suggestions (max. 5, every 60 s).
  void publishSuggestions(List<JamSuggestion> items) => _sendCommand({
    'kind': 'suggest',
    'items': [for (final i in items.take(jamSuggestionsPerPerson)) i.toJson()],
  });
  void voteSkip() => _sendCommand({'kind': 'voteskip'});

  /// [v]: 1 in favour, -1 against, 0 removes the vote.
  void vote(String entryId, int v) =>
      _sendCommand({'kind': 'vote', 'entryId': entryId, 'v': v});
  void requestPlayPause(bool play) =>
      _sendCommand({'kind': 'pause', 'play': play});
  void announceListening(bool on) {
    if (connected && !isHost) _sendCommand({'kind': 'listen', 'on': on});
  }

  /// Suggestions ("A continuación"): only the host adds them.
  void addSuggested(JamTrack track) {
    if (!isHost) return;
    _command('host', {
      'kind': 'add',
      'track': track.toJson(),
      'suggested': true,
    });
  }

  void _sendCommand(Map<String, dynamic> command) {
    if (!connected) {
      throw const JamException(
        'Vuelve a conectar con la Jam para modificar la cola.',
      );
    }
    if (isHost) {
      _takeRequest('host');
      _command('host', command);
    } else {
      if (!jamSendTo(client, jsonEncode(command))) {
        throw const JamException(JamService.connectionHelp);
      }
    }
  }

  void _takeRequest(String id) {
    final rates = this.rates.putIfAbsent(id, () => []);
    rates.removeWhere(
      (time) => clock().difference(time) >= const Duration(seconds: 5),
    );
    if (rates.length >= 10) throw const JamException('rate');
    rates.add(clock());
  }

  void setPermissions(String id, JamPermissions permissions) {
    if (!isHost || id == 'host') {
      throw const JamException('Solo el anfitrión puede cambiar permisos.');
    }
    participants = participants
        .map(
          (person) => person.id == id
              ? person.copyWith(permissions: permissions)
              : person,
        )
        .toList();
    changed();
  }

  void setMode(JamMode value) {
    if (!isHost) {
      throw const JamException('Solo el anfitrión puede cambiar el modo.');
    }
    mode = value;
    changed();
  }

  void publishPlayback({
    String? entryId,
    required bool playing,
    required int positionMs,
  }) {
    if (!isHost) return;
    if (entryId != null && !queue.any((e) => e.id == entryId)) return;
    playback = JamPlayback(
      sequence: (playback?.sequence ?? 0) + 1,
      entryId: entryId,
      isPlaying: playing,
      positionMs: positionMs.clamp(0, 86400000),
      serverTimeMs: clock().millisecondsSinceEpoch,
    );
    final message = jsonEncode({
      'kind': 'playback',
      'playback': playback!.toJson(),
    });
    for (final socket in sockets.values) {
      jamSendTo(socket, message);
    }
    notifyChanged();
  }
}
