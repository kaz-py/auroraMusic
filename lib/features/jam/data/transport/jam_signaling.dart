import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';

/// One WebRTC signaling frame relayed by the Jam Durable Object.
class JamSignal {
  const JamSignal({required this.type, required this.from, this.to, this.data});

  final String type;
  final String from;
  final String? to;
  final Object? data;

  static const types = {
    'offer',
    'answer',
    'ice',
    'join',
    'leave',
    'kick',
    'connected',
  };

  /// Decodes a server frame. Anything malformed is discarded (never thrown to
  /// the UI).
  static JamSignal? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    final from = raw['from'];
    final to = raw['to'];
    if (type is! String ||
        !types.contains(type) ||
        from is! String ||
        !_safeId(from) ||
        (to != null && (to is! String || !_safeId(to)))) {
      return null;
    }
    return JamSignal(
      type: type,
      from: from,
      to: to as String?,
      data: raw['data'],
    );
  }

  Map<String, Object?> toJson() => {
    'type': type,
    if (to != null) 'to': to,
    if (data != null) 'data': data,
  };

  static bool _safeId(String value) =>
      RegExp(r'^[A-Za-z0-9_.:@|-]{1,128}$').hasMatch(value);
}

/// Signaling transport. Production uses the Durable Object WebSocket; tests
/// inject an in-memory fake.
abstract class JamSignaling {
  Stream<JamSignal> get messages;
  Future<void> connect();
  Future<void> send(JamSignal signal);
  Future<void> close();
}

/// `GET /jam/rooms/:code/ws` with the Aurora session access token in the Authorization
/// header (preferred by the Worker) and JSON signaling frames.
class IoJamSignaling implements JamSignaling {
  IoJamSignaling({
    required this.uri,
    required this.token,
    this.connectTimeout = const Duration(seconds: 12),
  });

  final Uri uri;
  final Future<String?> Function() token;
  final Duration connectTimeout;
  final _messages = StreamController<JamSignal>.broadcast();
  WebSocket? _socket;
  bool _closed = false;

  @override
  Stream<JamSignal> get messages => _messages.stream;

  @override
  Future<void> connect() async {
    if (_socket != null) return;
    final access = await token();
    if (access == null || access.isEmpty) {
      throw JamRemoteException(
        'network',
        'Inicia sesión para usar la Jam por internet.',
      );
    }
    try {
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Authorization': 'Bearer $access'},
      ).timeout(connectTimeout);
      _socket = socket;
      socket.listen(
        (data) {
          if (_closed) return;
          try {
            final parsed = jsonDecode(data as String);
            final signal = JamSignal.tryParse(parsed);
            if (signal != null && !_messages.isClosed) _messages.add(signal);
          } catch (_) {
            // Ignore malformed frames; the DO closes invalid senders.
          }
        },
        onDone: _finish,
        onError: (_) => _finish(),
        cancelOnError: true,
      );
    } catch (_) {
      throw JamRemoteException('network');
    }
  }

  void _finish() {
    if (_closed) return;
    _closed = true;
    unawaited(_messages.close());
  }

  @override
  Future<void> send(JamSignal signal) async {
    final socket = _socket;
    if (socket == null || _closed) throw JamRemoteException('network');
    try {
      socket.add(jsonEncode(signal.toJson()));
    } catch (_) {
      throw JamRemoteException('network');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    if (!_messages.isClosed) await _messages.close();
  }
}
