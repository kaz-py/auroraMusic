import 'dart:convert';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_peer.dart';

/// Decodes a Jam wire frame, rejecting oversized or non-object payloads.
Map<String, dynamic> jamDecodeMessage(
  Object? message, {
  required int maxBytes,
}) {
  if (message is! String ||
      message.length > maxBytes ||
      utf8.encode(message).length > maxBytes) {
    throw const JamException('invalid');
  }
  try {
    return jamMap(jsonDecode(message));
  } catch (_) {
    throw const JamException('invalid');
  }
}

/// Sends [data] through [socket] when it is open; false when it was dropped.
bool jamSendTo(JamPeer? socket, String data) =>
    socket != null && socket.isOpen && socket.add(data);

/// Maps a protocol error code to the message shown to the user.
String jamCommandError(Object? code) => switch (code) {
  'permissions' => 'El anfitrión no habilitó ese permiso.',
  'rate' => 'Demasiadas solicitudes. Espera unos segundos.',
  'full' => 'La cola compartida llegó al límite de 200 canciones.',
  'limit' => 'Llegaste al límite de canciones que puedes agregar.',
  'muted' => 'El anfitrión te silenció.',
  _ => 'La solicitud de Jam no es válida.',
};
