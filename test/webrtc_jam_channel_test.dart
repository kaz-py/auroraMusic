import 'dart:async';

import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_jam_channel.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_peer.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSignaling implements JamSignaling {
  final _messages = StreamController<JamSignal>.broadcast();
  final sent = <JamSignal>[];
  bool connected = false;
  bool closed = false;

  @override
  Stream<JamSignal> get messages => _messages.stream;

  @override
  Future<void> connect() async => connected = true;

  @override
  Future<void> send(JamSignal signal) async {
    if (closed) throw JamRemoteException('network');
    sent.add(signal);
  }

  @override
  Future<void> close() async => closed = true;

  void emit(JamSignal signal) => _messages.add(signal);
}

class _FakePeer implements WebRtcPeer {
  _FakePeer(this.peerId);

  final String peerId;
  final _jam = StreamController<String>.broadcast();
  final _chat = StreamController<String>.broadcast();
  final _errors = StreamController<String>.broadcast();
  final _connected = Completer<void>();
  final jamSent = <String>[];
  final chatSent = <String>[];
  final offers = <JamSignal>[];
  final answers = <JamSignal>[];

  void open() {
    if (!_connected.isCompleted) _connected.complete();
  }

  void fail(String message) {
    if (!_connected.isCompleted) {
      _connected.completeError(JamRemoteException('ice', message));
    }
    _errors.add(message);
  }

  @override
  Stream<String> get jam => _jam.stream;
  @override
  Stream<String> get chat => _chat.stream;
  @override
  Stream<String> get errors => _errors.stream;
  @override
  Future<void> get connected => _connected.future;
  @override
  bool get isConnected => _connected.isCompleted;

  @override
  Future<void> startAsHost({required void Function(JamSignal) send}) async {
    send(JamSignal(type: 'offer', from: '', to: peerId, data: {'sdp': 'x'}));
  }

  @override
  Future<void> startAsGuest({
    required JamSignal offer,
    required void Function(JamSignal) send,
  }) async {
    answers.add(offer);
    send(JamSignal(type: 'answer', from: '', to: peerId, data: {'sdp': 'y'}));
  }

  @override
  Future<void> handle(JamSignal signal) async {}

  @override
  Future<void> sendJam(String text) async => jamSent.add(text);
  @override
  Future<void> sendChat(String text) async => chatSent.add(text);

  @override
  Future<void> close() async {}
}

class _FakeFactory implements WebRtcPeerFactory {
  final created = <String, _FakePeer>{};
  @override
  WebRtcPeer create(String peerId) {
    final peer = _FakePeer(peerId);
    created[peerId] = peer;
    return peer;
  }
}

JamSignal _join(String uid) =>
    JamSignal(type: 'join', from: uid, data: {'name': 'Invitada'});

JamSignal _offer(String uid) =>
    JamSignal(type: 'offer', from: uid, data: {'sdp': 'sdp', 'type': 'offer'});

void main() {
  test('host routes guest frames on the jam channel', () async {
    final signaling = _FakeSignaling();
    final factory = _FakeFactory();
    final channel = WebRtcJamChannel(
      signaling: signaling,
      selfId: 'host',
      asHost: true,
      factory: factory,
    );
    addTearDown(channel.close);
    final incoming = <JamEnvelope>[];
    final presence = <JamPresenceEvent>[];
    final chats = <String>[];
    channel.incoming.listen(incoming.add);
    channel.presence.listen(presence.add);
    channel.chat.listen(chats.add);

    await channel.track();
    expect(channel.isOnline, isTrue);
    signaling.emit(_join('guest-1'));
    await pumpEventQueue();

    final peer = factory.created['guest-1']!;
    peer.open();
    await pumpEventQueue();
    expect(presence.single.uid, 'guest-1');
    expect(presence.single.joined, isTrue);

    peer._jam.add('{"kind":"hello","name":"Invitada"}');
    await pumpEventQueue();
    expect(incoming.single.from, 'guest-1');
    expect(incoming.single.text, contains('hello'));

    await channel.send(
      const JamEnvelope(from: 'host', to: '*', text: '{"kind":"state"}'),
    );
    await channel.sendChat('hola');
    expect(peer.jamSent, ['{"kind":"state"}']);
    expect(peer.chatSent, ['hola']);
    expect(signaling.closed, isFalse, reason: 'host keeps signaling open');

    peer._chat.add('chat de la invitada');
    await pumpEventQueue();
    expect(chats.single, 'chat de la invitada');
  });

  test('the host tells the server when it blocks or expels a guest', () async {
    final signaling = _FakeSignaling();
    final channel = WebRtcJamChannel(
      signaling: signaling,
      selfId: 'host',
      asHost: true,
      factory: _FakeFactory(),
    );
    addTearDown(channel.close);
    await channel.track();

    await channel.closePeer('guest-1', ban: true);
    await channel.closePeer('guest-2');

    final kicks = signaling.sent.where((signal) => signal.type == 'kick');
    expect(kicks.map((signal) => signal.to), ['guest-1', 'guest-2']);
    expect(kicks.first.data, {'ban': true});
    expect(kicks.last.data, isNull);
  });

  test(
    'server revisions and matching acknowledgements govern moderation',
    () async {
      final signaling = _FakeSignaling();
      final channel = WebRtcJamChannel(
        signaling: signaling,
        selfId: 'h',
        asHost: true,
        factory: _FakeFactory(),
      );
      addTearDown(channel.close);
      await channel.track();
      final pending = channel.request(
        'moderate',
        to: 'g',
        fields: {'muted': true},
      );
      final request = signaling.sent.single.data as Map;
      for (final rev in [2, 1]) {
        signaling.emit(
          JamSignal(
            type: 'roomState',
            from: 'server',
            data: {
              'revision': rev,
              'hostId': 'h',
              'open': true,
              'maxGuests': 14,
              'members': [
                {'uid': 'h', 'muted': false, 'coHost': false},
                {'uid': 'g', 'muted': rev == 2, 'coHost': false},
              ],
            },
          ),
        );
      }
      signaling.emit(
        JamSignal(
          type: 'ack',
          from: 'server',
          data: {'requestId': request['requestId'], 'ok': true},
        ),
      );
      await pending;
      expect(channel.members.last.muted, isTrue);
      final error = expectLater(
        channel.request('claim'),
        throwsA(isA<JamRemoteException>()),
      );
      await pumpEventQueue();
      await channel.close();
      await error;
    },
  );

  test(
    'a returning guest replaces stale ICE without losing the new peer',
    () async {
      final signaling = _FakeSignaling();
      final factory = _FakeFactory();
      final channel = WebRtcJamChannel(
        signaling: signaling,
        selfId: 'host',
        asHost: true,
        factory: factory,
      );
      addTearDown(channel.close);
      await channel.track();
      signaling.emit(_join('guest'));
      await pumpEventQueue();
      final stale = factory.created['guest']!..open();
      await pumpEventQueue();
      signaling.emit(_join('guest'));
      await pumpEventQueue();
      final current = factory.created['guest']!;
      expect(current, isNot(same(stale)));
      current.open();
      stale.fail('late ICE failure');
      await pumpEventQueue();
      await channel.send(
        const JamEnvelope(from: 'host', to: 'guest', text: '{"kind":"state"}'),
      );
      expect(current.jamSent, ['{"kind":"state"}']);
      expect(stale.jamSent, isEmpty);
    },
  );

  test('guest keeps signaling after connecting', () async {
    final signaling = _FakeSignaling();
    final factory = _FakeFactory();
    final channel = WebRtcJamChannel(
      signaling: signaling,
      selfId: 'guest',
      asHost: false,
      factory: factory,
    );
    addTearDown(channel.close);

    final track = channel.track();
    signaling.emit(_offer('host'));
    await pumpEventQueue();
    final peer = factory.created['host']!;
    peer.open();
    await track;
    await pumpEventQueue();

    expect(channel.isOnline, isTrue);
    expect(factory.created, hasLength(1));
    expect(signaling.sent.any((signal) => signal.type == 'connected'), isTrue);
    expect(signaling.closed, isFalse);
  });

  test('guest receives host frames and chats only from the host', () async {
    final signaling = _FakeSignaling();
    final factory = _FakeFactory();
    final channel = WebRtcJamChannel(
      signaling: signaling,
      selfId: 'guest',
      asHost: false,
      factory: factory,
    );
    addTearDown(channel.close);
    final track = channel.track();
    signaling.emit(_offer('host'));
    await pumpEventQueue();
    final peer = factory.created['host']!;
    peer.open();
    await track;

    final incoming = <JamEnvelope>[];
    final chats = <String>[];
    channel.incoming.listen(incoming.add);
    channel.chat.listen(chats.add);
    peer._jam.add('{"kind":"state"}');
    peer._chat.add('mensaje');
    await pumpEventQueue();
    expect(incoming.single.from, 'host');
    expect(chats.single, 'mensaje');

    await channel.send(
      const JamEnvelope(from: 'guest', to: '*', text: '{"kind":"add"}'),
    );
    await channel.sendChat('respuesta');
    expect(peer.jamSent, ['{"kind":"add"}']);
    expect(peer.chatSent, ['respuesta']);
  });

  test('ICE failure surfaces the real error and drops the guest', () async {
    final signaling = _FakeSignaling();
    final factory = _FakeFactory();
    final channel = WebRtcJamChannel(
      signaling: signaling,
      selfId: 'guest',
      asHost: false,
      factory: factory,
    );
    addTearDown(channel.close);
    final track = channel.track();
    final expectation = expectLater(
      track,
      throwsA(
        isA<JamRemoteException>()
            .having((e) => e.code, 'code', 'ice')
            .having((e) => e.message, 'message', contains('ICE')),
      ),
    );
    signaling.emit(_offer('host'));
    await pumpEventQueue();
    final peer = factory.created['host']!;
    const message =
        'Sin conexión directa (ICE): no se pudo establecer el canal.';
    peer.fail(message);
    await expectation;
    expect(channel.isOnline, isFalse);
    expect(channel.failure, message);
    expect(signaling.closed, isFalse);
  });
}
