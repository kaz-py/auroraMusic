import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

/// «Cola compartida»: the playing entry first, then the queue with votes.
/// Row actions open on long press, secondary click or the hover button.
class ModernJamQueue extends StatelessWidget {
  const ModernJamQueue({
    super.key,
    required this.jam,
    required this.touch,
    this.compact = false,
  });
  final JamController jam;

  /// Phone board sizes: 32 px covers, 46 px rows and touch-size vote buttons.
  final bool compact;

  /// Keeps the row menu visible where there is no hover.
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final playingId = s.playback?.entryId;
    final playing = s.queue.where((e) => e.id == playingId).firstOrNull;
    final shown = [
      for (final e in s.visibleQueue)
        if (e.id != playingId) e,
    ];
    Widget row(int i) => _QueueRow(
      key: ValueKey(shown[i].id),
      jam: jam,
      entry: shown[i],
      index: i,
      shown: shown,
      touch: touch,
      compact: compact,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModernJamHeading(
          'Cola compartida',
          note: s.rules.votes
              ? (compact ? 'Todos votan' : 'Todos votan · la más votada sube')
              : 'Los votos están apagados',
          size: compact ? 15 : 19,
          noteSize: compact ? 11 : 13,
        ),
        const SizedBox(height: 6),
        if (playing != null)
          _QueueRow(
            jam: jam,
            entry: playing,
            index: -1,
            shown: shown,
            touch: touch,
            compact: compact,
          ),
        if (playing == null && shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Text(
              s.rules.autoplay
                  ? 'La cola está vacía. Con el autoplay, Aurora añadirá '
                        'canciones que le gusten al grupo; también puedes '
                        'añadir las tuyas.'
                  : 'La Jam empieza en silencio. Pulsa «Añadir canción» para '
                        'buscar canciones o usar una playlist; solo suena lo '
                        'que añade la gente.',
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            ),
          ),
        if (jam.canReorder)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: shown.length,
            onReorder: (from, to) {
              if (to > from) to--;
              jam.reorder(shown[from], s.queue.indexOf(shown[to]));
            },
            itemBuilder: (context, i) => row(i),
          )
        else
          for (var i = 0; i < shown.length; i++) row(i),
        const SizedBox(height: 6),
        ModernOutlineButton(
          label: 'Añadir canción',
          icon: Icons.add,
          height: 38,
          onPressed: jam.canAdd ? () => showModernJamAdd(context, jam) : null,
        ),
      ],
    );
  }
}

class _QueueRow extends StatefulWidget {
  const _QueueRow({
    super.key,
    required this.jam,
    required this.entry,
    required this.index,
    required this.shown,
    required this.touch,
    required this.compact,
  });

  final JamController jam;
  final JamQueueEntry entry;

  /// Position in the upcoming list; -1 for the playing entry.
  final int index;
  final List<JamQueueEntry> shown;
  final bool touch, compact;

  @override
  State<_QueueRow> createState() => _QueueRowState();
}

class _QueueRowState extends State<_QueueRow> {
  bool _hover = false;
  final _menu = GlobalKey<PopupMenuButtonState<VoidCallback>>();

  JamController get jam => widget.jam;
  JamQueueEntry get e => widget.entry;
  bool get _playing => widget.index < 0;

  List<PopupMenuEntry<VoidCallback>> _actions() {
    final s = jam.service;
    final i = widget.index;
    final shown = widget.shown;
    PopupMenuItem<VoidCallback> item(String label, VoidCallback run) =>
        PopupMenuItem(value: run, child: Text(label));
    final pending = e.status == JamEntryStatus.pending;
    final isPlaying = s.playback?.isPlaying ?? false;
    final items = [
      if (_playing && jam.canPause)
        item(
          isPlaying ? 'Pausar la Jam' : 'Reanudar la Jam',
          () => jamGuard(context, () async {
            if (s.isHost) {
              await jam.togglePlayback();
            } else {
              s.requestPlayPause(!isPlaying);
            }
          }),
        ),
      if (_playing && (jam.canSkip || s.rules.votes))
        item(
          jam.canSkip ? 'Siguiente' : 'Votar para saltar',
          () => jamGuard(context, () async {
            if (jam.canSkip) {
              await jam.next();
            } else {
              s.voteSkip();
            }
          }),
        ),
      if (!_playing && s.isHost && !pending)
        item('Reproducir ahora', () => jam.play(e)),
      if (!_playing && jam.canReorder && i > 0)
        item('Subir', () => jam.reorder(e, s.queue.indexOf(shown[i - 1]))),
      if (!_playing && jam.canReorder && i + 1 < shown.length)
        item('Bajar', () => jam.reorder(e, s.queue.indexOf(shown[i + 1]))),
      if (!_playing && (jam.canRemove || e.addedBy == s.participantId))
        item('Quitar de la cola', () => jam.remove(e)),
    ];
    return items.isNotEmpty
        ? items
        : [
            PopupMenuItem(
              enabled: false,
              child: Text('Lo controla ${jam.hostName}'),
            ),
          ];
  }

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final pending = e.status == JamEntryStatus.pending;
    final menu = (widget.touch && !widget.compact) || _hover;
    Widget art = Artwork(
      track: jamTrackAsTrack(e.track),
      size: widget.compact ? 32 : 36,
      radius: 8,
    );
    if (!_playing && jam.canReorder) {
      art = ReorderableDragStartListener(index: widget.index, child: art);
    }
    final suggested = e.suggestedFor;
    final who = suggested != null
        ? 'Sugerida para ${s.participantName(suggested)}'
        : e.addedBy == s.participantId
        ? (widget.compact ? 'Vos' : 'la añadiste vos')
        : (widget.compact
              ? s.participantName(e.addedBy)
              : 'la añadió ${s.participantName(e.addedBy)}');
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTap: () => _menu.currentState?.showButtonMenu(),
        onLongPress: () => _menu.currentState?.showButtonMenu(),
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          constraints: BoxConstraints(minHeight: widget.compact ? 46 : 60),
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 4 : 6,
            vertical: widget.compact ? 4 : 5,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _playing
                  ? pal.accent
                  : _hover
                  ? pal.border
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              art,
              SizedBox(width: widget.compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(
                        widget.compact ? 12.5 : 14,
                        weight: 700,
                        color: pal.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        text: '${e.track.artist} · ',
                        children: [
                          TextSpan(
                            text: pending
                                ? 'Espera aprobación del host'
                                : _playing
                                ? 'suena ahora'
                                : who,
                            style: _playing
                                ? TextStyle(color: pal.accent)
                                : null,
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(
                        widget.compact ? 10.5 : 13,
                        weight: 500,
                        color: pal.text2,
                      ),
                    ),
                  ],
                ),
              ),
              // Kept in the tree so the row gestures can open it.
              SizedBox(
                width: menu ? 36 : 0,
                child: Offstage(
                  offstage: !menu,
                  child: PopupMenuButton<VoidCallback>(
                    key: _menu,
                    tooltip: 'Acciones de ${e.track.title}',
                    enabled: s.connected,
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert, size: 18, color: pal.text2),
                    onSelected: (run) => run(),
                    itemBuilder: (_) => _actions(),
                  ),
                ),
              ),
              if (pending && jam.isStaff) ...[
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
              ] else if (s.rules.votes && !pending)
                _votes(context, pal),
            ],
          ),
        ),
      ),
    );
  }

  Widget _votes(BuildContext context, Cristal pal) {
    final s = jam.service;
    final up = e.up.contains(s.participantId);
    final down = e.down.contains(s.participantId);
    final mine = up || down;
    Widget button(IconData icon, String tooltip, int value) => _VoteButton(
      tooltip: tooltip,
      icon: icon,
      dimension: widget.compact ? _touchVote : _deskVote,
      onPressed: s.connected
          ? () => jamGuard(context, () async => s.vote(e.id, value))
          : null,
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: mine ? pal.accent : pal.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            Icons.keyboard_arrow_up,
            up ? 'Quitar mi voto' : 'Votar por ${e.track.title}',
            up ? 0 : 1,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 20),
            child: Text(
              '${e.score}',
              textAlign: TextAlign.center,
              style: Cristal.mono(13, color: pal.text, tracking: 0),
            ),
          ),
          button(
            Icons.keyboard_arrow_down,
            down ? 'Quitar mi voto' : 'Votar en contra de ${e.track.title}',
            down ? 0 : -1,
          ),
        ],
      ),
    );
  }
}

/// Vote button sizes: desktop board and phone touch target.
const double _deskVote = 32, _touchVote = 40;

/// Round chevron button inside the vote pill.
class _VoteButton extends StatelessWidget {
  const _VoteButton({
    required this.tooltip,
    required this.icon,
    required this.dimension,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final double dimension;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      borderRadius: BorderRadius.circular(dimension / 2),
      onTap: onPressed,
      child: SizedBox.square(
        dimension: dimension,
        child: Icon(icon, size: 18, color: Cristal.of(context).text2),
      ),
    ),
  );
}
