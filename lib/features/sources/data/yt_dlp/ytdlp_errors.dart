import 'package:aurora_music/features/sources/domain/youtube_request_policy.dart';

/// Sanitizes raw yt-dlp diagnostics before they reach the user.
class YtDlpErrors {
  static String redact(String message) =>
      message.replaceAllMapped(RegExp(r'https?://[^\s<>"\x27]+'), (match) {
        final uri = Uri.tryParse(match.group(0)!);
        if (uri == null) return '[URL]';
        return uri.replace(userInfo: '', query: '', fragment: '').toString();
      });

  static String describe(String message) {
    final sanitized = redact(message);
    final normalized = sanitized.toLowerCase();
    final failure = YouTubeRequestPolicy.classify(message);
    if (failure == YouTubeFailure.blocked) {
      return 'YouTube limitó las solicitudes o pidió una verificación. Aurora pausa los reintentos durante 1 minuto; YouTube puede mantener la restricción más tiempo. Los archivos locales siguen disponibles.';
    }
    if (failure == YouTubeFailure.unavailable) {
      return 'Este contenido de YouTube no está disponible públicamente. Prueba otro enlace.';
    }
    if (failure == YouTubeFailure.accessDenied) {
      return 'YouTube rechazó el acceso (403). Esto no demuestra que el enlace haya vencido ni que toda la red esté bloqueada. Aurora pausa los reintentos durante 1 minuto.';
    }
    if (normalized.contains('cookie')) {
      return 'YouTube rechazó el archivo de sesión. Renueva tu sesión opcional en Ajustes.';
    }
    return sanitized.length > 2000
        ? '${sanitized.substring(0, 2000)}…'
        : sanitized;
  }
}
