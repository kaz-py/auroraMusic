import 'dart:async';

/// Forwards the Android `aurora://auth-callback` result to the auth service.
///
/// The shell already receives every `aurora://` intent; this tiny core sink
/// keeps auth out of the shell while sharing the same deep link.
abstract final class CloudAuthLinks {
  static final _controller = StreamController<Uri>.broadcast();

  static Stream<Uri> get stream => _controller.stream;

  /// Called for links that are not Jam invitations.
  static void handle(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'aurora' && uri.host == 'auth-callback') {
      _controller.add(uri);
    }
  }
}
