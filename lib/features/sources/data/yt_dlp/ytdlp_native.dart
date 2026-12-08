import 'package:flutter/services.dart';

import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cookie.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_errors.dart';

/// All method-channel calls to the Android native source.
class YtDlpNativeGateway {
  YtDlpNativeGateway({
    required YtDlpContext context,
    required MethodChannel channel,
    required YtDlpCookieStore cookies,
  }) : _context = context,
       _channel = channel,
       _cookies = cookies;

  final YtDlpContext _context;
  final MethodChannel _channel;
  final YtDlpCookieStore _cookies;

  static const _meteredMethods = {
    'search',
    'playlist',
    'resolve',
    'download',
    'downloadVideo',
    'cacheAudio',
    'progressiveInfo',
    'progressiveAudio',
  };

  /// Registers the native progress callback.
  void attachProgressHandler() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') {
        final args = call.arguments as Map;
        _context.progress[args['jobId']]?.call(
          (args['progress'] as num).toDouble(),
        );
      }
    });
  }

  void detachHandler() {
    _channel.setMethodCallHandler(null);
  }

  Future<void> cancelNative(String jobId) =>
      _channel.invokeMethod<void>('cancel', {'jobId': jobId});

  Future<String> native(String method, Map<String, Object?> arguments) async {
    if (_meteredMethods.contains(method)) {
      return _context.operation(
        () => _context.requests.run(
          () {
            final jobId = arguments['jobId'] as String?;
            if (jobId != null) _context.throwIfCancelled(jobId);
            return invoke(method, arguments);
          },
          retryTransient: const {
            'search',
            'playlist',
            'resolve',
          }.contains(method),
        ),
      );
    }
    return invoke(method, arguments);
  }

  Future<String> invoke(String method, Map<String, Object?> arguments) async {
    final cookie = _cookies.file;
    if (cookie != null && _meteredMethods.contains(method)) {
      arguments = {...arguments, 'cookieFile': await _cookies.validate(cookie)};
    }
    try {
      return (await _channel.invokeMethod<String>(method, arguments)) ?? '';
    } on PlatformException catch (error) {
      _context.requests.recordFailure(error.message ?? '');
      throw StateError(
        YtDlpErrors.describe(error.message ?? 'Error de la fuente.'),
      );
    }
  }
}
