import 'dart:async';
import 'dart:convert';

import 'package:aurora_music/core/cloud_config.dart';
import 'package:aurora_music/features/account/data/cloud_api.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/data/transport/jam_signaling.dart';
import 'package:aurora_music/features/jam/data/transport/jam_transport.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_jam_channel.dart';
import 'package:aurora_music/features/jam/data/transport/webrtc_peer.dart';

typedef JamSignalingFactory =
    JamSignaling Function(
      Uri uri,
      Future<String?> Function() token, {
      required bool reconnect,
    });

/// [JamTransport] for the cloud: the Worker creates the room, the Durable
/// Object relays WebRTC signaling and the media/data path is peer-to-peer.
///
/// Member moderation lives on the host as in LAN Jam. The room code and the
/// WebRTC path never expose audio or playback state to the server.
class CloudJamTransport implements JamTransport {
  CloudJamTransport({
    required this.api,
    WebRtcPeerFactory? peerFactory,
    JamSignalingFactory? signalingFactory,
    DateTime Function()? clock,
  }) : peerFactory = peerFactory ?? const FlutterWebRtcPeerFactory(),
       _signalingFactory =
           signalingFactory ??
           ((uri, token, {required reconnect}) =>
               IoJamSignaling(uri: uri, token: token, reconnect: reconnect)),
       _clock = clock ?? DateTime.now;

  final CloudApi? api;
  final WebRtcPeerFactory peerFactory;
  final JamSignalingFactory _signalingFactory;
  final DateTime Function() _clock;

  WebRtcJamChannel? _channel;
  String _uid = '';
  String _name = 'Invitado';
  bool _asHost = false;

  @override
  bool get available => api != null;

  @override
  String? get unavailableReason =>
      api == null ? CloudConfig.environmentProblem : null;

  @override
  Future<String> signIn() async {
    final id = api?.auth.identity?.id;
    if (id == null || id.isEmpty) {
      throw JamRemoteException(
        'network',
        'Inicia sesión para usar la Jam por internet.',
      );
    }
    _uid = id;
    return id;
  }

  @override
  Future<JamRoomInfo> createRoom({
    required String name,
    required String device,
  }) async {
    _name = jamCleanName(name);
    try {
      final json = await api!.postJson('/jam/rooms');
      final code = jamNormalizeCode('${json['code'] ?? ''}');
      if (code == null) throw JamRemoteException('unknown');
      _asHost = true;
      final expires = json['expires_at'];
      return JamRoomInfo(
        code: code,
        hostUid: _uid,
        expiresAt: expires is num
            ? DateTime.fromMillisecondsSinceEpoch(
                expires.toInt(),
                isUtc: true,
              ).toLocal()
            : _clock().add(const Duration(hours: 2)),
        role: JamRole.host,
      );
    } on CloudApiException catch (failure) {
      throw JamRemoteException(_codeFromApi(failure));
    }
  }

  @override
  Future<JamRoomInfo> joinRoom({
    required String code,
    required String name,
    required String device,
  }) async {
    final clean = jamNormalizeCode(code);
    if (clean == null) throw JamRemoteException('invalid');
    _name = jamCleanName(name);
    _asHost = false;
    return JamRoomInfo(
      code: clean,
      // Learned from the first signaling answer; the DO authenticates `from`.
      hostUid: 'unknown',
      expiresAt: _clock().add(const Duration(hours: 2)),
    );
  }

  @override
  Future<List<JamMemberRow>> members(String code) async =>
      _channel?.members ?? const [];

  @override
  Future<void> heartbeat(String code, {bool activity = false}) async {}

  @override
  Future<void> command(
    String code,
    String kind,
    Map<String, Object?> payload,
  ) async {
    final channel = _channel;
    if (channel == null || _asHost) return;
    await channel.send(
      JamEnvelope(
        from: _uid,
        to: '*',
        text: jsonEncode({'kind': kind, ...payload}),
      ),
    );
  }

  @override
  Future<void> leave(String code) => _closeChannel();

  @override
  Future<void> closeRoom(String code) => _closeChannel();

  @override
  Future<void> kick(String code, String uid, {bool ban = false}) async {
    await _channel?.closePeer(uid, ban: ban);
  }

  @override
  Future<void> setMuted(String code, String uid, bool muted) =>
      _active.request('moderate', to: uid, fields: {'muted': muted});

  @override
  Future<void> setCoHost(String code, String uid, bool coHost) =>
      _active.request('moderate', to: uid, fields: {'coHost': coHost});

  @override
  Future<void> setAccess(
    String code, {
    required bool open,
    required int maxGuests,
  }) =>
      _active.request('access', fields: {'open': open, 'maxGuests': maxGuests});

  WebRtcJamChannel get _active =>
      _channel ?? (throw JamRemoteException('network'));

  /// The Worker's room code is immutable; returning it keeps the interface.
  @override
  Future<String> rotateCode(String code) async => code;

  /// Handoff is client-driven: the service sends `handoff` over the channel and
  /// the new host claims the same room.
  @override
  Future<void> transferHost(String code, String uid) =>
      _active.request('transfer', to: uid);

  @override
  Future<JamRoomInfo> claimHost(String code) async {
    final channel = _active;
    await channel.request('claim');
    if (channel.authority != _uid || channel != _channel) {
      throw JamRemoteException('forbidden');
    }
    _asHost = true;
    return JamRoomInfo(
      code: code,
      hostUid: _uid,
      expiresAt: _clock().add(const Duration(hours: 2)),
      role: JamRole.host,
    );
  }

  @override
  JamChannel openChannel(String code, {required bool asHost}) {
    final client = api;
    if (client == null) {
      throw JamRemoteException(
        'network',
        CloudConfig.environmentProblem ??
            'La Jam por internet no está configurada.',
      );
    }
    _asHost = asHost;
    final channel = WebRtcJamChannel(
      signaling: _signalingFactory(
        client.uri('/jam/rooms/$code/ws'),
        () => client.auth.accessToken(),
        reconnect: asHost,
      ),
      selfId: _uid,
      asHost: asHost,
      factory: peerFactory,
      guestName: _name,
    );
    _channel = channel;
    return channel;
  }

  Future<void> _closeChannel() async {
    final channel = _channel;
    _channel = null;
    await channel?.close();
  }

  static String _codeFromApi(CloudApiException failure) =>
      switch (failure.code) {
        'invalid_code' => 'invalid',
        'limit' => 'limit',
        'unauthorized' => 'network',
        _ => 'network',
      };
}
