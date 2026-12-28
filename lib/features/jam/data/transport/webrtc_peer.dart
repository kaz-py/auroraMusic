import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:aurora_music/features/jam/data/transport/ice_candidate_gate.dart';
import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';

/// One WebRTC peer connection with two reliable, ordered data channels.
abstract class WebRtcPeer {
  Stream<String> get jam;
  Stream<String> get chat;
  Stream<String> get errors;

  /// Completes when the `jam` channel is open (or fails with an ICE error).
  Future<void> get connected;
  bool get isConnected;

  Future<void> startAsHost({required void Function(JamSignal) send});
  Future<void> startAsGuest({
    required JamSignal offer,
    required void Function(JamSignal) send,
  });
  Future<void> handle(JamSignal signal);
  Future<void> sendJam(String text);
  Future<void> sendChat(String text);
  Future<void> close();
}

/// Creates peers; tests inject a fake to exercise routing without the plugin.
abstract class WebRtcPeerFactory {
  WebRtcPeer create(String peerId);
}

const _jamLabel = 'jam';
const _chatLabel = 'chat';

/// Production factory using `flutter_webrtc`.
class FlutterWebRtcPeerFactory implements WebRtcPeerFactory {
  const FlutterWebRtcPeerFactory();

  @override
  WebRtcPeer create(String peerId) => FlutterWebRtcPeer(peerId: peerId);
}

/// Only public STUN is used. There is no TURN relay (the LAN Jam remains the
/// fallback when ICE cannot connect).
const _iceServers = [
  {'urls': 'stun:stun.l.google.com:19302'},
];

typedef PeerConnectionFactory =
    Future<RTCPeerConnection> Function(Map<String, dynamic> configuration);

class FlutterWebRtcPeer implements WebRtcPeer {
  FlutterWebRtcPeer({
    required this.peerId,
    this.connect = createPeerConnection,
  });

  final String peerId;
  final PeerConnectionFactory connect;
  final _jam = StreamController<String>.broadcast();
  final _chat = StreamController<String>.broadcast();
  final _errors = StreamController<String>.broadcast();
  final _connected = Completer<void>();

  late final _remoteCandidates = IceCandidateGate<RTCIceCandidate>(
    (candidate) =>
        unawaited(_pc?.addCandidate(candidate).catchError((Object _) {})),
  );
  IceCandidateGate<JamSignal>? _localCandidates;
  RTCPeerConnection? _pc;
  RTCDataChannel? _jamChannel;
  RTCDataChannel? _chatChannel;
  bool _closed = false;
  bool _failed = false;

  @override
  Stream<String> get jam => _jam.stream;
  @override
  Stream<String> get chat => _chat.stream;
  @override
  Stream<String> get errors => _errors.stream;
  @override
  Future<void> get connected => _connected.future;
  @override
  bool get isConnected => _connected.isCompleted && !_failed;

  Future<RTCPeerConnection> _connection(void Function(JamSignal) send) async {
    final pc = await connect({'iceServers': _iceServers});
    _pc = pc;
    final local = _localCandidates = IceCandidateGate<JamSignal>(send);
    pc.onIceCandidate = (candidate) {
      final value = candidate.candidate;
      if (value == null || value.isEmpty) return;
      local.add(
        JamSignal(
          type: 'ice',
          from: '',
          to: peerId,
          data: {
            'candidate': value,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        ),
      );
    };
    pc.onDataChannel = _adopt;
    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _fail(JamRemoteException('ice').message);
      }
    };
    pc.onIceConnectionState = (state) {
      if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _fail(JamRemoteException('ice').message);
      }
    };
    return pc;
  }

  @override
  Future<void> startAsHost({required void Function(JamSignal) send}) async {
    final pc = await _connection(send);
    _jamChannel = await pc.createDataChannel(_jamLabel, RTCDataChannelInit());
    _chatChannel = await pc.createDataChannel(_chatLabel, RTCDataChannelInit());
    _bind(_jamChannel!, label: _jamLabel);
    _bind(_chatChannel!, label: _chatLabel);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    send(
      JamSignal(
        type: 'offer',
        from: '',
        to: peerId,
        data: {'sdp': offer.sdp, 'type': offer.type ?? 'offer'},
      ),
    );
    _localCandidates?.open();
  }

  @override
  Future<void> startAsGuest({
    required JamSignal offer,
    required void Function(JamSignal) send,
  }) async {
    final pc = await _connection(send);
    final data = offer.data is Map ? offer.data as Map : const {};
    final sdp = data['sdp'];
    if (sdp is! String) {
      _fail(JamRemoteException('ice').message);
      return;
    }
    await pc.setRemoteDescription(
      RTCSessionDescription(
        sdp,
        data['type'] is String ? data['type'] as String : 'offer',
      ),
    );
    _remoteCandidates.open();
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    send(
      JamSignal(
        type: 'answer',
        from: '',
        to: peerId,
        data: {'sdp': answer.sdp, 'type': answer.type ?? 'answer'},
      ),
    );
    _localCandidates?.open();
  }

  @override
  Future<void> handle(JamSignal signal) async {
    if (_closed) return;
    final pc = _pc;
    final data = signal.data is Map ? signal.data as Map : const {};
    switch (signal.type) {
      case 'answer':
        final sdp = data['sdp'];
        if (pc != null && sdp is String) {
          await pc.setRemoteDescription(
            RTCSessionDescription(
              sdp,
              data['type'] is String ? data['type'] as String : 'answer',
            ),
          );
          _remoteCandidates.open();
        }
      case 'ice':
        final candidate = data['candidate'];
        if (candidate is! String || candidate.isEmpty) return;
        final line = data['sdpMLineIndex'];
        _remoteCandidates.add(
          RTCIceCandidate(
            candidate,
            data['sdpMid'] is String ? data['sdpMid'] as String : null,
            line is num ? line.toInt() : null,
          ),
        );
      case 'kick':
        _fail('Te expulsaron de la Jam.');
    }
  }

  /// Keeps the channels opened by the host, so the guest can also send on them.
  void _adopt(RTCDataChannel channel) {
    switch (channel.label) {
      case _jamLabel:
        _jamChannel = channel;
      case _chatLabel:
        _chatChannel = channel;
      default:
        return;
    }
    _bind(channel);
  }

  void _bind(RTCDataChannel channel, {String? label}) {
    final name = label ?? channel.label ?? '';
    channel.onMessage = (message) {
      if (message.isBinary) return;
      final text = message.text;
      if (name == _chatLabel) {
        if (!_chat.isClosed) _chat.add(text);
      } else if (!_jam.isClosed) {
        _jam.add(text);
      }
    };
    void state(RTCDataChannelState value) {
      if (value == RTCDataChannelState.RTCDataChannelOpen &&
          name == _jamLabel) {
        _markConnected();
      }
    }

    channel.onDataChannelState = state;
    channel.stateChangeStream.listen(state);
  }

  void _markConnected() {
    if (_failed || _closed) return;
    if (!_connected.isCompleted) _connected.complete();
  }

  void _fail(String message) {
    if (_failed || _closed) return;
    _failed = true;
    if (!_errors.isClosed) _errors.add(message);
    if (!_connected.isCompleted) {
      _connected.completeError(JamRemoteException('ice', message));
    }
  }

  @override
  Future<void> sendJam(String text) async {
    await _sendOn(_jamChannel, text);
  }

  @override
  Future<void> sendChat(String text) async {
    await _sendOn(_chatChannel, text);
  }

  Future<void> _sendOn(RTCDataChannel? channel, String text) async {
    if (channel == null || _failed || _closed) {
      throw JamRemoteException('ice');
    }
    if (channel.state != RTCDataChannelState.RTCDataChannelOpen) {
      await connected.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw JamRemoteException('ice'),
      );
    }
    await channel.send(RTCDataChannelMessage(text));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final channel in [_jamChannel, _chatChannel]) {
      try {
        await channel?.close();
      } catch (_) {}
    }
    try {
      await _pc?.close();
      await _pc?.dispose();
    } catch (_) {}
    for (final controller in [_jam, _chat, _errors]) {
      if (!controller.isClosed) await controller.close();
    }
  }
}
