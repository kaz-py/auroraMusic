import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/application/artist_overview.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';

/// Songs shown before «Ver todas».
const _topCount = 4;

/// Row width from which the album column fits.
const _albumColumn = 480.0;

/// Left column: the artist's songs by listening (or those of the open album);
/// right column: the albums of the library.
class ModernArtistDiscography extends StatefulWidget {
  const ModernArtistDiscography({
    super.key,
    required this.artist,
    required this.tracks,
    required this.controller,
    required this.onPlay,
    required this.wide,
  });

  final String artist;
  final List<Track> tracks;
  final AppController? controller;
  final ValueChanged<Track> onPlay;
  final bool wide;

  @override
  State<ModernArtistDiscography> createState() =>
      _ModernArtistDiscographyState();
}

class _ModernArtistDiscographyState extends State<ModernArtistDiscography> {
  String? _album;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final albums = artistAlbums(widget.tracks);
    final open = albums.where((a) => a.title == _album).firstOrNull;
    final songs = _songs(context, open);
    if (albums.isEmpty) return songs;
    final records = _albums(context, albums);
    if (!widget.wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [songs, const SizedBox(height: 26), records],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 14, child: songs),
        const SizedBox(width: 40),
        Expanded(flex: 10, child: records),
      ],
    );
  }

  Widget _heading(BuildContext context, String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: Cristal.ui(
        22,
        weight: 800,
        color: Cristal.of(context).text,
        tracking: -.01,
      ),
    ),
  );

  Widget _songs(
    BuildContext context,
    ({String title, List<Track> tracks})? album,
  ) {
    final app = widget.controller;
    final plays = completedPlays(app?.djEvents ?? const []);
    final ranked =
        album?.tracks ??
        byListening(
          widget.tracks,
          plays: plays,
          favoriteIds: app?.favoriteIds ?? const {},
          recent: app?.recentTracks ?? const [],
        );
    final all = _all || album != null;
    final shown = all ? ranked : ranked.take(_topCount).toList();
    final c = Cristal.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, album?.title ?? 'Populares en tu escucha'),
        const SizedBox(height: 10),
        if (ranked.isEmpty)
          Text(
            'Todavía no tienes canciones de ${widget.artist} en tu biblioteca.',
            style: Cristal.ui(13, weight: 500, color: c.text2),
          ),
        for (final (i, track) in shown.indexed)
          _ArtistSongRow(
            index: i + 1,
            track: track,
            note: _note(track, plays[track.id] ?? 0),
            controller: app,
            onPlay: () => widget.onPlay(track),
          ),
        if (album != null || ranked.length > _topCount) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ModernOutlineButton(
              label: album != null
                  ? 'Volver a populares'
                  : _all
                  ? 'Ver menos'
                  : 'Ver las ${ranked.length} canciones',
              height: 40,
              fontSize: 13,
              onPressed: () => setState(() {
                if (album != null) {
                  _album = null;
                } else {
                  _all = !_all;
                }
              }),
            ),
          ),
        ],
      ],
    );
  }

  /// The one fact about the song worth showing under its title.
  String _note(Track track, int plays) {
    final app = widget.controller;
    if (app?.nowTrack?.id == track.id) return 'Sonando';
    final others = collaborators(widget.artist, track);
    if (others != null) return 'Con $others';
    if (app?.favoriteIds.contains(track.id) ?? false) return 'En Me gusta';
    if (track.isLocal) return 'Descargada';
    return plays > 0 ? '$plays ${plays == 1 ? 'escucha' : 'escuchas'}' : '';
  }

  Widget _albums(
    BuildContext context,
    List<({String title, List<Track> tracks})> albums,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(context, 'Álbumes'),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 360 ? 2 : 1;
          final width = (box.maxWidth - 16 * (columns - 1)) / columns;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final album in albums)
                SizedBox(width: width, child: _albumTile(context, album)),
            ],
          );
        },
      ),
    ],
  );

  Widget _albumTile(
    BuildContext context,
    ({String title, List<Track> tracks}) album,
  ) {
    final c = Cristal.of(context);
    final n = album.tracks.length;
    final on = album.title == _album;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _album = on ? null : album.title),
        child: Row(
          children: [
            Artwork(
              track:
                  album.tracks.where((t) => t.artworkUrl != null).firstOrNull ??
                  album.tracks.first,
              artworkContext: ArtworkContext.thumbnailDetail,
              size: 72,
              radius: 14,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(
                      15,
                      weight: 700,
                      color: on ? c.accentStrong : c.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Álbum, $n ${n == 1 ? 'canción' : 'canciones'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(13, weight: 500, color: c.text2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistSongRow extends StatefulWidget {
  const _ArtistSongRow({
    required this.index,
    required this.track,
    required this.note,
    required this.controller,
    required this.onPlay,
  });

  final int index;
  final Track track;
  final String note;
  final AppController? controller;
  final VoidCallback onPlay;

  @override
  State<_ArtistSongRow> createState() => _ArtistSongRowState();
}

class _ArtistSongRowState extends State<_ArtistSongRow> {
  /// The outline follows the pointer only; touch screens always report the
  /// row as active so that its menu stays reachable.
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.controller;
    if (app == null) return _row(context, false);
    return TrackActionsRegion(
      controller: app,
      track: widget.track,
      builder: _row,
    );
  }

  Widget _row(BuildContext context, bool hot) {
    final controller = widget.controller;
    final track = widget.track;
    final index = widget.index;
    final note = widget.note;
    final c = Cristal.of(context);
    final current = controller?.nowTrack?.id == track.id;
    final d = track.duration;
    final time =
        '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _albumColumn;
        return Tooltip(
          message: 'Reproducir ${track.title}',
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: widget.onPlay,
            onHover: (value) => setState(() => _hover = value),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 12 : 4,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _hover ? c.border : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$index',
                      style: Cristal.mono(
                        13,
                        color: current ? c.accent : c.text3,
                        tracking: 0,
                      ),
                    ),
                  ),
                  SizedBox(width: wide ? 16 : 8),
                  Artwork(track: track, size: 44, radius: 8),
                  SizedBox(width: wide ? 16 : 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Cristal.ui(
                            15,
                            weight: 700,
                            color: current ? c.accentStrong : c.text,
                          ),
                        ),
                        if (note.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Cristal.ui(13, weight: 500, color: c.text2),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 120,
                      child: Text(
                        track.album ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(13, weight: 500, color: c.text2),
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 52,
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: controller != null && (hot || !wide)
                          ? TrackMenuButton(
                              controller: controller,
                              track: track,
                            )
                          : Text(
                              time,
                              style: Cristal.mono(
                                13,
                                color: c.text2,
                                tracking: 0,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
