import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';

/// One row of the shared queue (vote, approve, reorder hints and actions).
class JamQueueTile extends StatelessWidget {
  const JamQueueTile({
    super.key,
    required this.controller,
    required this.entry,
    required this.index,
    required this.shown,
  });
  final JamController controller;
  final JamQueueEntry entry;
  final int index;
  final List<JamQueueEntry> shown;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.service;
    final me = s.participantId;
    final e = entry;
    final i = index;
    final pending = e.status == JamEntryStatus.pending;
    final mine = e.up.contains(me);
    return Padding(
      key: ValueKey(e.id),
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        shape: isSlush(context)
            ? RoundedRectangleBorder(
                side: context.slush.borderSoft,
                borderRadius: BorderRadius.circular(SlushRadius.r16),
              )
            : null,
        borderRadius: isSlush(context)
            ? null
            : isBrasa(context)
            ? BorderRadius.circular(6)
            : isModern(context)
            ? BorderRadius.circular(8)
            : null,
        clipBehavior: isModern(context) || isBrasa(context)
            ? Clip.antiAlias
            : Clip.none,
        child: Row(
          children: [
            if (c.canReorder)
              ReorderableDragStartListener(
                index: i,
                child: const Tooltip(
                  message: 'Arrastra para reordenar',
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.drag_indicator, size: 20),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Artwork(
                track: jamTrackAsTrack(e.track),
                artworkContext: ArtworkContext.thumbnail,
                radius: isSlush(context) ? SlushRadius.r8 : 4,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: isModern(context) || isBrasa(context)
                        ? const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          )
                        : const TextStyle(
                            fontFamily: 'Newsreader',
                            fontSize: 15,
                          ),
                  ),
                  Text(
                    e.track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: isSlush(context) ? 12 : 11),
                  ),
                  JamAddedBy(controller: c, entry: e),
                  if (pending) const StudioStamp('ESPERA APROBACIÓN DEL HOST'),
                ],
              ),
            ),
            if (pending && c.isStaff) ...[
              IconButton(
                tooltip: 'Aprobar',
                onPressed: () => s.approve(e.id, accept: true),
                icon: const Icon(Icons.check_circle_outline),
              ),
              IconButton(
                tooltip: 'Rechazar',
                onPressed: () => s.approve(e.id, accept: false),
                icon: const Icon(Icons.cancel_outlined),
              ),
            ] else ...[
              if (s.rules.votes && !pending)
                TextButton.icon(
                  onPressed: s.connected
                      ? () => jamGuard(
                          context,
                          () async => s.vote(e.id, mine ? 0 : 1),
                        )
                      : null,
                  icon: Icon(
                    mine ? Icons.thumb_up : Icons.thumb_up_outlined,
                    size: 16,
                  ),
                  label: Text('${e.up.length}'),
                ),
              PopupMenuButton<String>(
                tooltip: 'Acciones de ${e.track.title}',
                enabled: s.connected,
                onSelected: (action) {
                  switch (action) {
                    case 'play':
                      c.play(e);
                    case 'up':
                      c.reorder(e, s.queue.indexOf(shown[i - 1]));
                    case 'down':
                      c.reorder(e, s.queue.indexOf(shown[i + 1]));
                    case 'remove':
                      c.remove(e);
                  }
                },
                itemBuilder: (_) => [
                  if (s.isHost && !pending)
                    const PopupMenuItem(
                      value: 'play',
                      child: Text('Reproducir ahora'),
                    ),
                  if (c.canReorder && i > 0)
                    const PopupMenuItem(value: 'up', child: Text('Subir')),
                  if (c.canReorder && i + 1 < shown.length)
                    const PopupMenuItem(value: 'down', child: Text('Bajar')),
                  if (c.canRemove || e.addedBy == me)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Quitar de la cola'),
                    ),
                  if (!s.isHost && !c.canReorder && !c.canRemove)
                    PopupMenuItem(
                      enabled: false,
                      child: Text('Lo controla ${c.hostName}'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
