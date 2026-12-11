import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/data/transport/ice_candidate_gate.dart';
import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:flutter_test/flutter_test.dart';

const _cloudId = 'discord:100000000000000001';

/// Loopback stand-in for the signaling room.
class _Room {
  _Room(this._server) {
    _server.listen((request) async {
      authorization.add(request.headers.value('authorization'));
      sockets.add(await WebSocketTransformer.upgrade(request));
    });
  }

  static Future<_Room> start() async =>
      _Room(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final sockets = <WebSocket>[];
  final authorization = <String?>[];

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/ws');

  void say(WebSocket socket) =>
      socket.add(jsonEncode({'type': 'join', 'from': _cloudId}));

  Future<void> close() => _server.close(force: true);
}

IoJamSignaling _signaling(_Room room, {required bool reconnect}) =>
    IoJamSignaling(
      uri: room.uri,
      token: () async => 'access',
      reconnect: reconnect,
      retryDelay: const Duration(milliseconds: 10),
    );

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}

void main() {
  test('cloud user ids are valid Jam identifiers', () {
    expect(jamIdentifier(_cloudId), _cloudId);
    final envelope = JamEnvelope.tryParse({'f': _cloudId, 't': '*', 'm': '{}'});
    expect(envelope?.from, _cloudId);
    expect(() => jamIdentifier('discord:1 2'), throwsA(isA<JamException>()));
  });

  test('https API URLs become wss', () {
    expect(
      jamWebSocketUri(Uri.parse('https://example.test/jam')).toString(),
      'wss://example.test/jam',
    );
  });

  test('connects to an http(s) URL with the session token', () async {
    final room = await _Room.start();
    addTearDown(room.close);
    final signaling = _signaling(room, reconnect: false);
    addTearDown(signaling.close);
    final received = signaling.messages.first;
    await signaling.connect();
    await _until(() => room.sockets.length == 1);
    room.say(room.sockets.single);
    expect((await received).from, _cloudId);
    expect(room.authorization.single, 'Bearer access');
  });

  test('the host reopens a lost socket and keeps listening', () async {
    final room = await _Room.start();
    addTearDown(room.close);
    final signaling = _signaling(room, reconnect: true);
    addTearDown(signaling.close);
    final received = <JamSignal>[];
    signaling.messages.listen(received.add);
    await signaling.connect();
    await _until(() => room.sockets.length == 1);
    await room.sockets.single.close(4001, 'idle');
    await _until(() => room.sockets.length == 2);
    room.say(room.sockets.last);
    await _until(() => received.length == 1);
  });

  for (final (name, reconnect, code, reason) in [
    ('a guest', false, 1000, 'idle'),
    ('an expired room', true, 1000, 'expired'),
    ('a kicked participant', true, 4003, 'kicked'),
  ]) {
    test('$name is not reconnected', () async {
      final room = await _Room.start();
      addTearDown(room.close);
      final signaling = _signaling(room, reconnect: reconnect);
      addTearDown(signaling.close);
      final done = Completer<void>();
      signaling.messages.listen((_) {}, onDone: done.complete);
      await signaling.connect();
      await _until(() => room.sockets.length == 1);
      await room.sockets.single.close(code, reason);
      await done.future.timeout(const Duration(seconds: 2));
      expect(room.sockets, hasLength(1));
    });
  }

  test('ICE candidates wait for the gate and keep their order', () {
    final delivered = <int>[];
    final gate = IceCandidateGate<int>(delivered.add)
      ..add(1)
      ..add(2);
    expect(delivered, isEmpty);
    gate
      ..open()
      ..add(3)
      ..open();
    expect(delivered, [1, 2, 3]);
  });
}
