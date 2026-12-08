import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';

/// "Now playing" card with play/pause, skip and the host seek slider.
class JamNowPlaying extends StatefulWidget {
  const JamNowPlaying({super.key, required this.controller});
  final JamController controller;
  @override
  State<JamNowPlaying> createState() => _JamNowPlayingState();
}

class _JamNowPlayingState extends State<JamNowPlaying> {
  double? _seekPreview;
  JamController get c => widget.controller;
  JamService get s => c.service;

  JamQueueEntry? get _playing =>
      s.queue.where((e) => e.id == s.playback?.entryId).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final entry = _playing;
    final audio = c.app.audio;
    final duration = audio.duration.inMilliseconds;
    final position = (_seekPreview ?? audio.position.inMilliseconds.toDouble())
        .clamp(0.0, duration > 0 ? duration.toDouble() : 1.0);
    final lock = 'Lo controla ${c.hostName}';
    final playing = s.playback?.isPlaying ?? audio.isPlaying;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        jamSectionTitle(context, 'Sonando ahora'),
        if (entry == null)
          jamNotice(
            context,
            s.isHost
                ? 'Nada suena todavía. Añade canciones y pulsa reproducir en una de la cola.'
                : 'Esperando a que ${c.hostName} ponga algo. Mientras, añade tus canciones.',
            Icons.graphic_eq,
          )
        else
          StudioPanel(
            recessed: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Artwork(
                      track: jamTrackAsTrack(entry.track),
                      artworkContext: ArtworkContext.thumbnailDetail,
                      radius: 6,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.track.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            entry.track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          JamAddedBy(controller: c, entry: entry),
                        ],
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      style: isSlush(context)
                          ? IconButton.styleFrom(
                              backgroundColor: Slush.mint,
                              foregroundColor: Slush.ink,
                              disabledBackgroundColor:
                                  context.slush.disabledFill,
                              disabledForegroundColor:
                                  context.slush.disabledText,
                            )
                          : isModern(context)
                          ? IconButton.styleFrom(
                              backgroundColor: Tracky.mint,
                              foregroundColor: Tracky.navy,
                              disabledBackgroundColor: Tracky.stone,
                            )
                          : null,
                      tooltip: c.canPause
                          ? (playing ? 'Pausar la Jam' : 'Reanudar la Jam')
                          : lock,
                      onPressed: c.busy || !c.canPause
                          ? null
                          : () => jamGuard(context, () async {
                              if (s.isHost) {
                                await c.togglePlayback();
                              } else {
                                s.requestPlayPause(!playing);
                              }
                            }),
                      icon: Icon(
                        playing ? Icons.pause_circle : Icons.play_circle,
                        size: 36,
                      ),
                    ),
                    IconButton(
                      tooltip: c.canSkip
                          ? 'Siguiente'
                          : s.rules.votes
                          ? 'Votar para saltar'
                          : lock,
                      onPressed: c.busy || (!c.canSkip && !s.rules.votes)
                          ? null
                          : () => jamGuard(context, () async {
                              if (c.canSkip) {
                                await c.next();
                              } else {
                                s.voteSkip();
                              }
                            }),
                      icon: Icon(
                        c.canSkip
                            ? Icons.skip_next
                            : Icons.how_to_vote_outlined,
                      ),
                    ),
                    const Spacer(),
                    if (duration > 0)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${_duration(position.toInt())} / ${_duration(duration)}',
                            style: isSlush(context)
                                ? jamCodeStyle(12, color: context.slush.ink2)
                                : TextStyle(
                                    fontFamily: isBrasa(context)
                                        ? null
                                        : 'monospace',
                                    fontSize: 11,
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (s.isHost && duration > 0)
                  Slider(
                    value: position,
                    max: duration.toDouble(),
                    onChanged: c.busy
                        ? null
                        : (v) => setState(() => _seekPreview = v),
                    onChangeEnd: (v) async {
                      await c.seek(Duration(milliseconds: v.toInt()));
                      if (mounted) setState(() => _seekPreview = null);
                    },
                  ),
                if (c.bridge.loading) const LinearProgressIndicator(),
              ],
            ),
          ),
      ],
    );
  }

  String _duration(int milliseconds) {
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
