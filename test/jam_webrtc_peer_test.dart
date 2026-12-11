import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_peer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class _Channel implements RTCDataChannel {
  _Channel(this.label);

  @override
  final String label;
  final sent = <String>[];

  @override
  RTCDataChannelState get state => RTCDataChannelState.RTCDataChannelOpen;

  @override
  Function(RTCDataChannelState state)? onDataChannelState;

  @override
  Function(RTCDataChannelMessage data)? onMessage;

  @override
  Stream<RTCDataChannelState> stateChangeStream = const Stream.empty();

  @override
  Future<void> send(RTCDataChannelMessage message) async =>
      sent.add(message.text);

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Connection implements RTCPeerConnection {
  @override
  Function(RTCDataChannel channel)? onDataChannel;

  @override
  Function(RTCIceCandidate candidate)? onIceCandidate;

  @override
  Function(RTCPeerConnectionState state)? onConnectionState;

  @override
  Function(RTCIceConnectionState state)? onIceConnectionState;

  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {}

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {}

  @override
  Future<RTCSessionDescription> createAnswer([
    Map<String, dynamic> constraints = const {},
  ]) async => RTCSessionDescription('answer-sdp', 'answer');

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a guest sends on the channels opened by the host', () async {
    final connection = _Connection();
    final peer = FlutterWebRtcPeer(
      peerId: 'discord:1',
      connect: (_) async => connection,
    );
    await peer.startAsGuest(
      offer: JamSignal(
        type: 'offer',
        from: 'discord:1',
        data: {'sdp': 'offer-sdp', 'type': 'offer'},
      ),
      send: (_) {},
    );
    final jam = _Channel('jam');
    final chat = _Channel('chat');
    connection.onDataChannel!(jam);
    connection.onDataChannel!(chat);

    await peer.sendJam('hello');
    await peer.sendChat('hi');

    expect(jam.sent, ['hello']);
    expect(chat.sent, ['hi']);
    await peer.close();
  });
}
