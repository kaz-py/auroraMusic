import 'dart:async';
import 'dart:convert';

import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/data/transport/jam_hub.dart';
import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_peer.dart';

/// [JamChannel] over WebRTC data channels, starred around the host.
///
/// The Durable Object only relays signaling (offer/answer/ICE). Once the `jam`
/// channel is open the guest closes the signaling socket; the host keeps it for
/// new guests while the room is live. The `jam` channel carries the existing
/// protocol frames unchanged, so [JamHubHost] keeps validating them.
class WebRtcJamChannel implements JamChannel {
  WebRtcJamChannel({
    required this.signaling,
    required this.selfId,
    required this.asHost,
    WebRtcPeerFactory? factory,
    this.guestName = 'Invitado',
    this.connectTimeout = const Duration(seconds: 30),
  }) : factory = factory ?? const FlutterWebRtcPeerFactory();

  final JamSignaling signaling;
  final String selfId;
  final bool asHost;
  final WebRtcPeerFactory factory;
  final String guestName;
  final Duration connectTimeout;

  final _in = StreamController<JamEnvelope>.broadcast();
  final _presence = StreamController<JamPresenceEvent>.broadcast();
  final _online = StreamController<bool>.broadcast();
  final _chat = StreamController<String>.broadcast();

  final _peers = <String, WebRtcPeer>{};
  final _names = <String, String>{};
  final _joinedAt = <String, DateTime>{};
  final _subscriptions = <StreamSubscription<dynamic>>[];

  bool _isOnline = false;
  bool _tracked = false;
  bool _closed = false;
  String? _failure;
  String? _hostId;
  final _guestReady = Completer<void>();

  @override
  Stream<JamEnvelope> get incoming => _in.stream;
  @override
  Stream<JamPresenceEvent> get presence => _presence.stream;
  @override
  Stream<bool> get online => _online.stream;
  @override
  bool get isOnline => _isOnline && !_closed;
  bool get endedByServer => switch (signaling) {
    IoJamSignaling io => io.endedByServer,
    _ => false,
  };
  @override
  String? get failure => _failure;

  /// In-memory Jam chat (never persisted).
  Stream<String> get chat => _chat.stream;

  /// Members the host has seen connect, used by [CloudJamTransport.members].
  final _pending = <String, Completer<void>>{};
  int _nextRequest = 0;
  int _revision = -1;
  String? authority;
  bool open = true;
  int maxGuests = 14;
  final _roles = <String, ({JamRole role, bool muted})>{};
  void Function(String? previous, String host, bool present)? onAuthority;

  Future<void> request(
    String type, {
    String? to,
    Map<String, Object?> fields = const {},
  }) async {
    if (_closed) throw JamRemoteException('network');
    final id = 'r${++_nextRequest}';
    final done = Completer<void>();
    _pending[id] = done;
    try {
      await signaling.send(
        JamSignal(
          type: type,
          from: '',
          to: to,
          data: {'requestId': id, ...fields},
        ),
      );
      await done.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw JamRemoteException(
          'network',
          'El servidor no confirmó el cambio.',
        ),
      );
    } finally {
      _pending.remove(id);
    }
  }

  void _rejectPending() {
    for (final done in _pending.values) {
      done.completeError(JamRemoteException('network'));
    }
    _pending.clear();
  }

  void _roomState(Object? data) {
    if (data case {
      'revision': int revision,
      'hostId': String host,
      'members': List rows,
      'open': bool access,
      'maxGuests': int limit,
    }) {
      if (revision <= _revision ||
          !jamIdPattern.hasMatch(host) ||
          limit < 1 ||
          limit > 14 ||
          rows.length > 15) {
        return;
      }
      final roles = <String, ({JamRole role, bool muted})>{};
      for (final row in rows) {
        if (row case {
          'uid': String uid,
          'muted': bool muted,
          'coHost': bool coHost,
        }) {
          if (!jamIdPattern.hasMatch(uid) || roles.containsKey(uid)) return;
          roles[uid] = (
            role: uid == host
                ? JamRole.host
                : coHost
                ? JamRole.coHost
                : JamRole.guest,
            muted: muted,
          );
        } else {
          return;
        }
      }
      if (!roles.containsKey(selfId)) return;
      final previous = authority;
      _revision = revision;
      authority = host;
      open = access;
      maxGuests = limit;
      _roles
        ..clear()
        ..addAll(roles);
      for (final uid in roles.keys) {
        _joinedAt.putIfAbsent(uid, DateTime.now);
      }
      onAuthority?.call(previous, host, roles.containsKey(host));
      if (!asHost && previous != null && previous != host && host != selfId) {
        _fail('Cambió el anfitrión. Reconectando…');
      }
    }
  }

  List<JamMemberRow> get members => [
    for (final uid in _revision < 0 ? _names.keys : _roles.keys)
      JamMemberRow(
        uid: uid,
        name: uid == selfId ? guestName : _names[uid] ?? 'Invitado',
        role: _roles[uid]?.role ?? JamRole.guest,
        muted: _roles[uid]?.muted ?? false,
        joinedAt: _joinedAt[uid] ?? DateTime.now(),
      ),
  ];

  @override
  Future<void> track() async {
    if (_tracked) return;
    _tracked = true;
    if (signaling case IoJamSignaling io) io.onDisconnect = _rejectPending;
    _subscriptions.add(
      signaling.messages.listen(
        _onSignal,
        onError: (Object _) => _rejectPending(),
        onDone: () {
          _rejectPending();
          if (!_closed) _fail('Se cerró la conexión con la sala.');
        },
      ),
    );
    await signaling.connect();
    if (asHost) {
      _setOnline(true);
      return;
    }
    try {
      await signaling.send(
        JamSignal(type: 'join', from: '', data: {'name': guestName}),
      );
      await _guestReady.future.timeout(connectTimeout);
      _setOnline(true);
      // Tell the DO WebRTC succeeded, then drop the signaling socket.
      unawaited(_finishSignaling());
    } on JamRemoteException {
      rethrow;
    } catch (_) {
      throw JamRemoteException(
        'ice',
        _failure ??
            'Sin conexión directa (ICE): no se pudo establecer el canal.',
      );
    }
  }

  Future<void> _finishSignaling() async {
    try {
      await signaling.send(JamSignal(type: 'connected', from: ''));
    } catch (_) {}
  }

  void _onSignal(JamSignal signal) {
    if (_closed) return;
    switch (signal.type) {
      case 'ack':
        if (signal.from != 'server') return;
        if (signal.data case {'requestId': String id, 'ok': bool ok}) {
          final done = _pending.remove(id);
          if (done == null) return;
          if (ok) {
            done.complete();
          } else {
            final data = signal.data as Map;
            done.completeError(
              JamRemoteException(data['error'] as String? ?? 'invalid'),
            );
          }
        }
      case 'roomState':
        if (signal.from == 'server') _roomState(signal.data);
      case 'leave':
        if (asHost) {
          _dropPeer(signal.from, 'El invitado salió.');
        }
      case 'join':
        if (!asHost) return;
        unawaited(_acceptGuest(signal));
      case 'offer':
        if (asHost || authority != null && authority != signal.from) return;
        unawaited(_acceptOffer(signal));
      case 'answer':
      case 'ice':
        unawaited(_peers[signal.from]?.handle(signal));
      case 'kick':
        _fail('Te expulsaron de la Jam.');
      case 'connected':
        break;
    }
  }

  Future<void> _acceptGuest(JamSignal signal) async {
    // A replacement socket with the same authenticated uid sends no leave.
    final prior = _peers.remove(signal.from);
    if (prior != null) unawaited(prior.close());
    final name = _nameFrom(signal);
    _names[signal.from] = name;
    _joinedAt[signal.from] = DateTime.now();
    final peer = factory.create(signal.from);
    _peers[signal.from] = peer;
    _bind(signal.from, peer);
    try {
      await peer.startAsHost(
        send: (outgoing) async {
          if (_closed || _peers[signal.from] != peer) return;
          try {
            await signaling.send(outgoing);
          } on JamRemoteException catch (failure) {
            if (!_closed && _peers[signal.from] == peer) {
              _dropPeer(signal.from, failure.message);
            }
          }
        },
      );
    } catch (_) {
      if (_closed || _peers[signal.from] != peer) return;
      _dropPeer(
        signal.from,
        'Sin conexión directa (ICE): no se pudo crear el canal.',
      );
    }
  }

  Future<void> _acceptOffer(JamSignal signal) async {
    if (_hostId != null) return;
    _hostId = signal.from;
    _names[signal.from] = 'Anfitrión';
    final peer = factory.create(signal.from);
    _peers[signal.from] = peer;
    _bind(signal.from, peer);
    try {
      await peer.startAsGuest(offer: signal, send: signaling.send);
    } catch (_) {
      _fail('Sin conexión directa (ICE): no se pudo crear el canal.');
    }
  }

  void _bind(String peerId, WebRtcPeer peer) {
    bool current() => !_closed && identical(_peers[peerId], peer);
    _subscriptions.add(
      peer.jam.listen((text) {
        if (!current()) return;
        if (!asHost) {
          // The guest only accepts frames from the actual host.
          if (_hostId == null || peerId != _hostId) return;
        } else {
          _learnName(peerId, text);
        }
        final envelope = JamEnvelope.tryParse({
          'f': peerId,
          't': '*',
          'm': text,
        });
        if (envelope != null && !_in.isClosed) _in.add(envelope);
      }),
    );
    _subscriptions.add(
      peer.chat.listen((text) {
        if (current() && !_chat.isClosed) _chat.add(text);
      }),
    );
    _subscriptions.add(
      peer.errors.listen((message) {
        if (!current()) return;
        _failure = message;
        if (asHost) {
          _dropPeer(peerId, message);
        } else {
          _fail(message);
        }
      }),
    );
    unawaited(
      peer.connected
          .then((_) {
            if (!current()) return;
            if (asHost) {
              if (!_presence.isClosed) {
                _presence.add(JamPresenceEvent(peerId, joined: true));
              }
              _setOnline(true);
            } else {
              if (!_guestReady.isCompleted) _guestReady.complete();
            }
          })
          .catchError((Object error) {
            if (!current()) return;
            final message = error is JamException
                ? error.message
                : 'Sin conexión directa (ICE): no se pudo establecer el canal.';
            _failure = message;
            if (asHost) {
              _dropPeer(peerId, message);
            } else {
              _fail(message);
            }
          }),
    );
  }

  void _learnName(String peerId, String text) {
    if (!text.startsWith('{"kind":"hello"') || text.length > 256) return;
    try {
      final data = jsonDecode(text);
      if (data is Map && data['name'] is String) {
        final name = jamCleanName(data['name'] as String);
        _names[peerId] = name;
      }
    } catch (_) {}
  }

  String _nameFrom(JamSignal signal) {
    final data = signal.data;
    if (data is Map && data['name'] is String) {
      return jamCleanName(data['name'] as String);
    }
    return 'Invitado';
  }

  void _dropPeer(String peerId, String message) {
    _failure ??= message;
    _names.remove(peerId);
    final peer = _peers.remove(peerId);
    if (!_presence.isClosed) {
      _presence.add(JamPresenceEvent(peerId, joined: false));
    }
    unawaited(peer?.close());
  }

  void _fail(String message) {
    _failure = message;
    _setOnline(false);
    if (!asHost && !_guestReady.isCompleted) {
      _guestReady.completeError(JamRemoteException('ice', message));
    }
  }

  void _setOnline(bool value) {
    if (_closed) return;
    if (_isOnline == value) return;
    _isOnline = value;
    if (!_online.isClosed) _online.add(value);
  }

  @override
  Future<void> send(JamEnvelope envelope) async {
    if (_closed) throw JamRemoteException('network');
    if (!asHost) {
      final host = _peers[_hostId];
      if (host == null) throw JamRemoteException('ice', _failure);
      await host.sendJam(envelope.text);
      return;
    }
    final targets = envelope.to == '*'
        ? _peers.values.toList()
        : [if (_peers[envelope.to] != null) _peers[envelope.to]!];
    if (targets.isEmpty && envelope.to != '*') {
      // A peer that has not finished connecting will receive it later.
      return;
    }
    await Future.wait([
      for (final peer in targets) peer.sendJam(envelope.text),
    ]);
  }

  Future<void> sendChat(String text) async {
    if (_closed) return;
    final peers = asHost ? _peers.values.toList() : [_peers[_hostId]];
    for (final peer in peers) {
      if (peer == null) continue;
      try {
        await peer.sendChat(text);
      } catch (_) {}
    }
  }

  /// Closes one guest's channel (host kick). The server is told too, so a
  /// blocked guest ([ban]) cannot rejoin with the room code.
  Future<void> closePeer(String uid, {bool ban = false}) async {
    if (asHost) {
      try {
        await signaling.send(
          JamSignal(
            type: 'kick',
            from: '',
            to: uid,
            data: ban ? {'ban': true} : null,
          ),
        );
      } catch (_) {
        // The guest is dropped locally either way.
      }
    }
    _dropPeer(uid, 'Te expulsaron de la Jam.');
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _rejectPending();
    onAuthority = null;
    if (signaling case IoJamSignaling io) io.onDisconnect = null;
    if (!asHost && !_guestReady.isCompleted) {
      _guestReady.completeError(JamRemoteException('network'));
    }
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    for (final peer in [..._peers.values]) {
      await peer.close();
    }
    _peers.clear();
    await signaling.close();
    for (final controller in [_in, _presence, _online, _chat]) {
      if (!controller.isClosed) await controller.close();
    }
  }
}
