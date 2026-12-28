/// Result column of the Modern import board. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import_history.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// Pending songs listed with their own button.
const _previewRows = 2;

class ModernSpotifyResult extends StatelessWidget {
  const ModernSpotifyResult({
    super.key,
    required this.data,
    required this.fill,
    required this.onHide,
    required this.onViewImported,
  });

  final SpotifyImportPageData data;

  /// Pins the footer to the bottom of a column of fixed height.
  final bool fill;
  final VoidCallback onHide, onViewImported;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final app = data.controller;
    final running = app.spotifyMatching;
    final total = app.spotifyMatchTotal;
    final last = data.flow.lastImport;
    final pending = data.flow.pending;
    final empty = last == null && total == 0 && pending.isEmpty;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          _title(context, c, running, total),
          const SizedBox(height: 9),
          if (empty)
            Text(
              'Todavía no importaste nada. El resultado aparece acá.',
              style: Cristal.ui(13, weight: 500, color: c.text2),
            )
          else
            _count(c, last, total),
          if (total > 0) ..._breakdown(c, total),
          // An unfinished pass says how far it got.
          if (running || app.spotifyMatchDone < total) ...[
            const SizedBox(height: 4),
            Text(
              running
                  ? 'Emparejando ${app.spotifyMatchDone} de $total canciones…'
                  : 'Último emparejamiento: ${app.spotifyMatchDone} de $total.',
              style: Cristal.ui(12, weight: 500, color: c.text2),
            ),
          ],
          if (running) ...[
            const SizedBox(height: 9),
            ModernOutlineButton(
              label: 'Cancelar',
              icon: Icons.stop_circle_outlined,
              height: 40,
              onPressed: app.cancelSpotifyMatch,
            ),
          ] else if (pending.isNotEmpty) ...[
            const SizedBox(height: 9),
            ModernOutlineButton(
              label: pending.length == data.controller.spotifyImportDoubtful
                  ? 'Revisar dudosas (${pending.length})'
                  : 'Revisar pendientes (${pending.length})',
              icon: Icons.zoom_in_rounded,
              primary: true,
              foreground: c.accentStrong,
              height: 40,
              onPressed: () => data.flow.reviewDoubtful(context),
            ),
            const SizedBox(height: 9),
            _rule(c),
            const SizedBox(height: 8),
            for (final track in pending.take(_previewRows))
              _row(context, c, track),
          ],
          if (fill) const Spacer() else const SizedBox(height: 9),
          if (!empty) ...[
            const SizedBox(height: 9),
            _rule(c),
            const SizedBox(height: 8),
            _footer(context, c, running ? 0 : pending.length),
          ],
        ],
      ),
    );
  }

  static Widget _rule(Cristal c) =>
      SizedBox(height: 1, child: ColoredBox(color: c.border));

  Widget _title(BuildContext context, Cristal c, bool running, int total) {
    final (label, color) = running
        ? ('Emparejando', c.accent)
        : total > 0 && data.controller.spotifyMatchDone < total
        ? ('Detenido', c.text2)
        : total > 0
        ? ('Completado', c.signal)
        : (null, c.text2);
    final side = modernSpotifyControlHeight(context, 34);
    return Row(
      children: [
        // The badge drops below the title when large text needs the room.
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Resultado',
                style: Cristal.ui(17, weight: 800, color: c.text, height: 1.2),
              ),
              if (label != null) ModernSpotifyBadge(label: label, color: color),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Ocultar panel',
          onPressed: onHide,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: side, height: side),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(Icons.view_sidebar_outlined, size: 19, color: c.text2),
        ),
      ],
    );
  }

  Widget _count(Cristal c, SpotifyImportRecord? last, int total) {
    final caption = last == null
        ? 'canciones en el último emparejamiento'
        : 'canciones leídas de\n${last.source} · ${_when(last.at)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '${last?.count ?? total}',
          style: Cristal.ui(
            30,
            weight: 800,
            color: c.text,
            height: 1,
            tracking: -.03,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            caption,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(12.5, weight: 500, color: c.text2, height: 1.35),
          ),
        ),
      ],
    );
  }

  static String _when(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final day = today ? 'hoy' : '${two(at.day)}/${two(at.month)}';
    return '$day ${two(at.hour)}:${two(at.minute)}';
  }

  List<Widget> _breakdown(Cristal c, int total) {
    final app = data.controller;
    final rows = [
      ('Encontradas en YouTube', app.spotifyImportFound, c.signal),
      ('Dudosas, para revisar', app.spotifyImportDoubtful, c.accent),
      ('No encontradas', app.spotifyImportMissing, c.like),
    ];
    return [
      const SizedBox(height: 9),
      Semantics(
        label:
            '${rows[0].$2} encontradas, ${rows[1].$2} dudosas y '
            '${rows[2].$2} no encontradas',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Container(
            height: 9,
            color: c.glassHover,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (_, value, color) in rows)
                  if (value > 0)
                    Expanded(
                      flex: value,
                      child: ColoredBox(color: color),
                    ),
                // The songs not matched yet leave the track empty.
                if (total > rows.fold(0, (sum, row) => sum + row.$2))
                  Spacer(
                    flex: total - rows.fold(0, (sum, row) => sum + row.$2),
                  ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 9),
      for (final (label, value, color) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          child: Row(
            children: [
              Icon(Icons.circle, size: 8, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: Cristal.ui(13, color: c.text, height: 1.2),
                ),
              ),
              Text(
                '$value',
                style: Cristal.mono(
                  13,
                  weight: 600,
                  color: c.text,
                  tracking: 0,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _row(BuildContext context, Cristal c, Track track) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
    child: Row(
      children: [
        // A tight box: the cover cannot answer intrinsic size queries.
        SizedBox.square(
          dimension: 34,
          child: Artwork(
            track: track,
            size: 34,
            radius: 8,
            artworkContext: ArtworkContext.thumbnailCompact,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(
                  12.5,
                  weight: 700,
                  color: c.text,
                  height: 1.2,
                ),
              ),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(
                  11,
                  weight: 500,
                  color: c.text2,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        ModernSpotifyChip(
          label: 'Elegir',
          height: 28,
          fontSize: 11.5,
          padding: 9,
          onPressed: () => data.flow.choose(context, track),
        ),
      ],
    ),
  );

  Widget _footer(BuildContext context, Cristal c, int retry) {
    TextButton link(String label, TextStyle style, VoidCallback onPressed) =>
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size(40, modernSpotifyControlHeight(context, 30)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(label, style: style),
        );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (retry > 0)
          link(
            'Reintentar las $retry',
            Cristal.ui(14, color: c.text2),
            data.controller.autoMatchSpotify,
          )
        else
          const SizedBox.shrink(),
        link(
          'Ver importadas',
          Cristal.ui(12.5, weight: 700, color: c.accentStrong),
          onViewImported,
        ),
      ],
    );
  }
}
