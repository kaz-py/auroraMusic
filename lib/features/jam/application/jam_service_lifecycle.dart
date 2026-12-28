import 'dart:async';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/data/transport/jam_hub.dart';

/// App lifecycle: background does not close the Jam.
///
/// Android freezes the network and timers of an app without audio; when it
/// returns, silence clocks expire even though nobody left. They are paused
/// here and resynchronised (heartbeat, hello, immediate reconnection) on
/// resume.
extension JamServiceLifecycle on JamService {
  void appBackgrounded() {
    if (background || disposed) return;
    background = true;
    if (isRemote) logState('background');
    hub?.pause();
    final client = this.client;
    if (client is JamGuestPeer) client.pause();
    announceBackground(true);
  }

  void appResumed() {
    if (!background) return;
    background = false;
    if (isRemote) logState('resumed');
    if (disposed ||
        connection == JamConnection.closed ||
        connection == JamConnection.idle) {
      return;
    }
    announceBackground(false);
    hub?.resume();
    heartbeatNow();
    if (isHost) {
      if (isRemote) {
        broadcast(); // fresh state for whoever lost messages
        watchHub();
      }
      return;
    }
    final client = this.client;
    if (client is JamGuestPeer) client.resume();
    if (connection == JamConnection.disconnected) {
      if (stopRetry || terminalError || invite == null) return;
      retryTimer?.cancel();
      retryAttempt = 0;
      reconnect().catchError((Object _) {});
    } else {
      _probe();
    }
  }

  /// Checks that the link is still alive (a socket may be left half-open after
  /// the background): without a pong in 6 s it reconnects with the resume
  /// token.
  void _probe() {
    ping();
    final sent = pings.keys.firstOrNull;
    final generation = this.generation;
    probeTimer?.cancel();
    if (sent == null) return;
    probeTimer = Timer(const Duration(seconds: 6), () {
      if (disposed ||
          generation != this.generation ||
          connection != JamConnection.connected ||
          !pings.containsKey(sent)) {
        return;
      }
      unawaited(disconnect());
    });
  }

  /// Testable transport interruption; reconnection retains ephemeral
  /// participant credentials.
  Future<void> disconnect() async {
    pingTimer?.cancel();
    await client?.close();
    client = null;
    clientDisconnected();
  }
}
