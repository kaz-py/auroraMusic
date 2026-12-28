import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/presentation/spotify_match_dialog.dart';

/// Lists the imported songs that still have no confident YouTube match and
/// opens the existing manual match dialog for each one.
class SpotifyDoubtfulDialog extends StatefulWidget {
  const SpotifyDoubtfulDialog({
    super.key,
    required this.tracks,
    required this.onSearch,
    required this.onSave,
  });

  final List<Track> tracks;
  final Future<List<Track>> Function(Track) onSearch;
  final Future<bool> Function(Track track, Track match, {required bool play})
  onSave;

  static Future<void> show(
    BuildContext context, {
    required List<Track> tracks,
    required Future<List<Track>> Function(Track) onSearch,
    required Future<bool> Function(
      Track track,
      Track match, {
      required bool play,
    })
    onSave,
  }) => showDialog<void>(
    context: context,
    builder: (_) => SpotifyDoubtfulDialog(
      tracks: tracks,
      onSearch: onSearch,
      onSave: onSave,
    ),
  );

  @override
  State<SpotifyDoubtfulDialog> createState() => _SpotifyDoubtfulDialogState();
}

class _SpotifyDoubtfulDialogState extends State<SpotifyDoubtfulDialog> {
  late final List<Track> _tracks = [...widget.tracks];

  Future<void> _review(Track track) async {
    await SpotifyMatchDialog.show(
      context,
      track: track,
      onSearch: () => widget.onSearch(track),
      onSave: (match, {required play}) async {
        final saved = await widget.onSave(track, match, play: play);
        if (saved && mounted) {
          setState(() => _tracks.removeWhere((item) => item.id == track.id));
        }
        return saved;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: const Text('Coincidencias dudosas'),
      scrollable: true,
      content: SizedBox(
        width: math.min(size.width * .82, 520),
        height: math.min(size.height * .5, 380),
        child: _tracks.isEmpty
            ? const Center(child: Text('No quedan canciones por revisar.'))
            : ListView.builder(
                itemCount: _tracks.length,
                itemBuilder: (context, index) {
                  final track = _tracks[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.search),
                    onTap: () => _review(track),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
