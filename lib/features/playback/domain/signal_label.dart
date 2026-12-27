import 'package:aurora_music/core/models.dart';

/// Codec name of an audio [mimeType] such as `audio/webm; codecs="opus"`;
/// `null` when it is not recognised.
String? codecLabel(String? mimeType) {
  if (mimeType == null) return null;
  final mime = mimeType.toLowerCase();
  if (mime.contains('opus')) return 'Opus';
  if (mime.contains('mp4a')) return 'AAC';
  if (mime.contains('vorbis')) return 'Vorbis';
  return null;
}

/// Where the audio of [track] comes from: `FLAC local` for a file, `Opus,
/// YouTube` for a resolved stream. `null` when nothing is known.
String? signalLabel(Track track, {String? streamMimeType}) {
  final path = track.localPath;
  if (path != null) {
    final dot = path.lastIndexOf('.');
    final ext = dot < 0 ? '' : path.substring(dot + 1).toUpperCase();
    return ext.isEmpty || ext.length > 5 ? 'Local' : '$ext local';
  }
  if (track.pageUrl == null) return null;
  final codec = codecLabel(streamMimeType);
  return codec == null ? 'YouTube' : '$codec, YouTube';
}
