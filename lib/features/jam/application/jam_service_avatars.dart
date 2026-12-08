import 'dart:convert';
import 'dart:typed_data';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';

/// Avatar exchange: each guest sends its picture to the host, which fans it
/// out to the guests that announced support.
extension JamServiceAvatars on JamService {
  /// Changes the local avatar: the host broadcasts it; a guest sends it to the
  /// host as an `avatar` command (own frame limit, see [JamServiceCommands]).
  void setLocalAvatar(Uint8List? bytes) {
    localAvatar = bytes;
    if (isHost) {
      _setAvatar('host', bytes);
    } else if (connected) {
      sendMyAvatar();
    }
  }

  /// Announces avatar support to the host (empty data when there is no
  /// picture). An old host answers `error: invalid` (does not close); that is
  /// detected with [avatarProbe] and avatars stop being sent on that link.
  void sendMyAvatar() {
    if (isHost || hostLacksAvatar) return;
    final bytes = localAvatar;
    avatarProbe = true;
    jamSendTo(
      client,
      jsonEncode({
        'kind': 'avatar',
        'data': bytes == null ? '' : base64Encode(bytes),
      }),
    );
  }

  void _setAvatar(String id, Uint8List? bytes) {
    if (bytes == null) {
      if (avatars.remove(id) == null) return;
    } else {
      avatars[id] = bytes;
    }
    final data = _avatarMessage(id);
    for (final entry in sockets.entries) {
      if (entry.key != id && avatarPeers.contains(entry.key)) {
        jamSendTo(entry.value, data);
      }
    }
    notifyChanged();
  }

  String _avatarMessage(String id) => jsonEncode({
    'kind': 'avatar',
    'id': id,
    'data': avatars[id] == null ? '' : base64Encode(avatars[id]!),
  });

  void _sendAvatarsTo(String id) {
    for (final other in avatars.keys) {
      if (other != id) jamSendTo(sockets[id], _avatarMessage(other));
    }
  }

  /// Handles an `avatar` command from a guest (host side).
  void receiveAvatarCommand(String id, Map<String, dynamic> data) {
    // An invalid avatar is ignored without an error or closing the session.
    if (id != 'host' && avatarPeers.add(id)) _sendAvatarsTo(id);
    if (data['data'] == '') {
      if (id != 'host') _setAvatar(id, null);
    } else {
      final bytes = jamAvatarFromBase64(data['data']);
      if (bytes != null && id != 'host') _setAvatar(id, bytes);
    }
  }
}
