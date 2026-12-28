import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/application/artist_overview.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/features/library/presentation/artists_tiles.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

const _photo = 176.0;
const _photoCompact = 132.0;
const _stacked = 620.0;
const _buttonHeight = 48.0;

/// Photo, name and actions of the selected artist.
class ModernArtistHero extends StatelessWidget {
  const ModernArtistHero({
    super.key,
    required this.artist,
    required this.tracks,
    required this.controller,
    required this.follow,
    required this.onPlay,
  });

  final ArtistEntry artist;
  final List<Track> tracks;
  final AppController? controller;
  final FollowService? follow;
  final ValueChanged<Track> onPlay;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stacked = box.maxWidth < _stacked;
      final photo = _portrait(context, stacked ? _photoCompact : _photo);
      final text = _text(context, stacked);
      return stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [photo, const SizedBox(height: 18), text],
            )
          : Row(
              children: [
                photo,
                const SizedBox(width: 36),
                Expanded(child: text),
              ],
            );
    },
  );

  Widget _portrait(BuildContext context, double size) => Semantics(
    image: true,
    label: 'Foto de ${artist.name}',
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Cristal.of(context).accent.withValues(alpha: .18),
            blurRadius: 80,
            offset: const Offset(0, 30),
          ),
        ],
      ),
      child: Artwork(
        track: artist.cover,
        artworkContext: ArtworkContext.card,
        size: size,
        radius: size / 2,
      ),
    ),
  );

  String get _summary {
    final kind = follow == null ? 'Artista' : 'Artista que sigues';
    if (tracks.isEmpty) return '$kind, sin canciones en tu biblioteca';
    final n = tracks.length;
    return 'Artista, en tu biblioteca con $n ${n == 1 ? 'canción' : 'canciones'}';
  }

  Widget _text(BuildContext context, bool stacked) {
    final c = Cristal.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_summary, style: Cristal.ui(15, weight: 500, color: c.text2)),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            artist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(
              stacked ? 44 : 76,
              weight: 800,
              color: c.text,
              height: .95,
              tracking: -.045,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _radio(),
            if (follow != null) _followButton(context),
            if (controller != null) _more(context),
          ],
        ),
      ],
    );
  }

  /// Starts from the most listened song; the queue continues as its radio.
  Widget _radio() {
    final app = controller;
    return ModernOutlineButton(
      label: 'Radio del artista',
      icon: Icons.sensors_rounded,
      primary: true,
      height: _buttonHeight,
      radius: _buttonHeight / 2,
      onPressed: tracks.isEmpty
          ? null
          : () => onPlay(
              byListening(
                tracks,
                plays: completedPlays(app?.djEvents ?? const []),
                favoriteIds: app?.favoriteIds ?? const {},
                recent: app?.recentTracks ?? const [],
              ).first,
            ),
    );
  }

  Widget _followButton(BuildContext context) {
    final service = follow!;
    final following = followedArtist(service, artist.name) != null;
    return Semantics(
      toggled: following,
      child: ModernOutlineButton(
        label: following ? 'Siguiendo' : 'Seguir',
        icon: following ? Icons.check_rounded : Icons.person_add_alt_1_outlined,
        height: _buttonHeight,
        radius: _buttonHeight / 2,
        onPressed: service.isBusy(artist.name)
            ? null
            : () => toggleFollow(
                context,
                service,
                artist.name,
                imageUrl: artist.imageUrl,
              ),
      ),
    );
  }

  Widget _more(BuildContext context) {
    final app = controller!;
    return SizedBox.square(
      dimension: _buttonHeight,
      child: PopupMenuButton<VoidCallback>(
        tooltip: 'Más opciones del artista',
        icon: Icon(Icons.more_horiz, color: Cristal.of(context).text2),
        onSelected: (run) => run(),
        itemBuilder: (_) {
          final actions = TrackActions(context, app);
          final jam = actions.activeJam;
          final hasScope = TrackActionsScope.maybeOf(context) != null;
          final blocked = actions.jamBlockedReason;
          return [
            PopupMenuItem(
              value: () => app.openArtist(artist.name),
              child: const Text('Ver perfil del artista'),
            ),
            if (tracks.isNotEmpty) ...[
              PopupMenuItem(
                value: () => app.playTrack(tracks.first, context: tracks),
                child: const Text('Reproducir tus canciones'),
              ),
              PopupMenuItem(
                value: () => actions.addAllToQueue(tracks),
                child: const Text('Añadir todo a la cola'),
              ),
              if (jam != null || hasScope)
                PopupMenuItem(
                  enabled: blocked == null,
                  value: () => jam != null
                      ? actions.addToJam(tracks)
                      : actions.startJam(tracks),
                  child: Text(
                    blocked ??
                        (jam != null
                            ? 'Añadir todo a la Jam'
                            : 'Iniciar una Jam con esto'),
                  ),
                ),
            ],
          ];
        },
      ),
    );
  }
}
