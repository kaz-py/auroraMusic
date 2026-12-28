import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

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
    'moderate',
    'access',
    'transfer',
    'claim',
    'ack',
    'roomState',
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

/// Cloud API URLs are `https`, but `WebSocket.connect` only takes `ws`/`wss`.
Uri jamWebSocketUri(Uri uri) => switch (uri.scheme) {
  'https' => uri.replace(scheme: 'wss'),
  'http' => uri.replace(scheme: 'ws'),
  _ => uri,
};

/// `GET /jam/rooms/:code/ws` with the Aurora session access token in the
/// Authorization header (preferred by the Worker) and JSON signaling frames.
///
/// With [reconnect] (the host, which listens for as long as the room lives) a
/// lost socket is reopened with backoff and [messages] stays open.
class IoJamSignaling implements JamSignaling {
  IoJamSignaling({
    required this.uri,
    required this.token,
    this.reconnect = false,
    this.connectTimeout = const Duration(seconds: 12),
    this.pingInterval = const Duration(seconds: 25),
    this.retryDelay = const Duration(seconds: 1),
  });

  static const _maxRetryDelay = Duration(seconds: 30);

  /// Bounded so a dead room does not spend the Worker's request budget.
  static const _maxRetries = 30;

  /// Close reasons that end the room or this participant's part in it.
  static const _finalReasons = {'expired', 'connected', 'left'};
  static const _kickedCode = 4003;

  final Uri uri;
  final Future<String?> Function() token;
  final bool reconnect;
  final Duration connectTimeout;
  final Duration pingInterval;
  final Duration retryDelay;
  final _messages = StreamController<JamSignal>.broadcast();
  WebSocket? _socket;
  void Function()? onDisconnect;
  bool endedByServer = false;
  Timer? _retry;
  bool _closed = false;

  @override
  Stream<JamSignal> get messages => _messages.stream;

  @override
  Future<void> connect() async {
    if (_socket != null) return;
    final socket = await _open();
    if (_closed) {
      await socket.close();
      throw JamRemoteException('network');
    }
    _listen(socket);
  }

  Future<WebSocket> _open() async {
    final String? access;
    try {
      access = await token().timeout(connectTimeout);
    } catch (_) {
      throw JamRemoteException('network');
    }
    if (access == null || access.isEmpty) {
      throw JamRemoteException(
        'network',
        'Inicia sesión para usar la Jam por internet.',
      );
    }
    try {
      return await WebSocket.connect(
        jamWebSocketUri(uri).toString(),
        headers: {'Authorization': 'Bearer $access'},
      ).timeout(connectTimeout);
    } catch (_) {
      throw JamRemoteException('network');
    }
  }

  void _listen(WebSocket socket) {
    // Keeps NAT mappings alive and notices a dead link.
    socket.pingInterval = pingInterval;
    _socket = socket;
    debugPrint('[aurora.jam] signaling connected');
    socket.listen(
      (data) {
        if (_closed) return;
        try {
          final signal = JamSignal.tryParse(jsonDecode(data as String));
          if (signal != null) _messages.add(signal);
        } catch (_) {
          // Ignore malformed frames; the DO closes invalid senders.
        }
      },
      onDone: () => _lost(socket),
      onError: (_) => _lost(socket),
      cancelOnError: true,
    );
  }

  void _lost(WebSocket socket) {
    if (_closed || !identical(socket, _socket)) return;
    _socket = null;
    endedByServer =
        socket.closeCode == _kickedCode ||
        _finalReasons.contains(socket.closeReason);
    debugPrint(
      '[aurora.jam] signaling lost code=${socket.closeCode} terminal=$endedByServer',
    );
    onDisconnect?.call();
    if (!reconnect || endedByServer) {
      _finish();
    } else {
      _scheduleRetry(0);
    }
  }

  void _scheduleRetry(int attempt) {
    if (attempt >= _maxRetries) return _finish();
    var delay = retryDelay * (1 << (attempt < 5 ? attempt : 5));
    if (delay > _maxRetryDelay) delay = _maxRetryDelay;
    debugPrint(
      '[aurora.jam] signaling retry ${attempt + 1} in ${delay.inMilliseconds}ms',
    );
    _retry = Timer(delay, () async {
      try {
        final socket = await _open();
        if (_closed) {
          await socket.close();
        } else {
          _listen(socket);
        }
      } on JamRemoteException {
        if (!_closed) _scheduleRetry(attempt + 1);
      }
    });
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
    _retry?.cancel();
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    if (!_messages.isClosed) await _messages.close();
  }
}
