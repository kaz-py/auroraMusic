import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/features/jam/presentation/jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/jam_flows.dart';
import 'package:aurora_music/features/jam/presentation/jam_host_settings.dart';
import 'package:aurora_music/features/jam/presentation/jam_now_playing.dart';
import 'package:aurora_music/features/jam/presentation/jam_people_section.dart';
import 'package:aurora_music/features/jam/presentation/jam_queue_tile.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';

export 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';

/// Jam panel. It is embedded in the page, the mobile sheet and the desktop
/// side panel.
class JamSessionPanel extends StatefulWidget {
  const JamSessionPanel({super.key, required this.controller, this.scroll});
  final JamController controller;
  final ScrollController? scroll;
  @override
  State<JamSessionPanel> createState() => _JamSessionPanelState();
}

class _JamSessionPanelState extends State<JamSessionPanel> {
  JamController get c => widget.controller;
  JamService get s => c.service;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final shown = _shownQueue();
      // The queue is a sliver: only visible rows are built and, while
      // reordering, the drag scrolls with the whole sheet.
      return CustomScrollView(
        controller: widget.scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _header(context),
                const SizedBox(height: 16),
                JamNowPlaying(controller: c),
                const SizedBox(height: 20),
                _queueHead(context, shown),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: c.canReorder
                ? SliverReorderableList(
                    itemCount: shown.length,
                    onReorder: (from, to) {
                      if (to > from) to--;
                      c.reorder(shown[from], s.queue.indexOf(shown[to]));
                    },
                    itemBuilder: (context, i) => JamQueueTile(
                      key: ValueKey(shown[i].id),
                      controller: c,
                      entry: shown[i],
                      index: i,
                      shown: shown,
                    ),
                  )
                : SliverList.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, i) => JamQueueTile(
                      key: ValueKey(shown[i].id),
                      controller: c,
                      entry: shown[i],
                      index: i,
                      shown: shown,
                    ),
                  ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                JamPeopleSection(controller: c),
                if (s.isHost) ...[
                  const SizedBox(height: 20),
                  JamHostSettings(controller: c),
                ],
                const SizedBox(height: 20),
                _leave(context),
              ]),
            ),
          ),
        ],
      );
    },
  );

  Widget _header(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final invite = s.invite;
    return StudioPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: isBrasa(context)
                    ? Text(
                        s.connected ? 'Jam activa' : 'Sin conexión con la Jam',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : isModern(context)
                    ? ModernHeadline(
                        before: s.connected
                            ? 'Jam '
                            : 'Sin conexión con la Jam',
                        emphasis: s.connected ? 'activa' : '',
                        size: 24,
                      )
                    : Text(
                        s.connected ? 'Jam activa' : 'Sin conexión con la Jam',
                        style: const TextStyle(
                          fontFamily: 'Newsreader',
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StudioStamp('${c.peopleCount} EN LA JAM', filled: true),
              if (isModern(context)) ...[
                ModernBadge(c.roleLabel),
                ModernBadge(
                  c.modeLabel,
                  tone: c.listeningTogether
                      ? ModernTone.mint
                      : ModernTone.neutral,
                ),
                if (invite != null && invite.isRemote)
                  isSlush(context)
                      ? JamCodeBadge(invite.code)
                      : ModernBadge(invite.code),
              ] else ...[
                Chip(
                  avatar: const Icon(Icons.badge_outlined, size: 16),
                  label: Text(c.roleLabel),
                  visualDensity: VisualDensity.compact,
                ),
                Chip(
                  avatar: Icon(
                    c.listeningTogether
                        ? Icons.headphones_outlined
                        : Icons.queue_music,
                    size: 16,
                  ),
                  label: Text(c.modeLabel),
                  visualDensity: VisualDensity.compact,
                ),
                if (invite != null && invite.isRemote)
                  Chip(
                    label: Text(
                      invite.code,
                      style: isBrasa(context)
                          ? const TextStyle(letterSpacing: 1)
                          : const TextStyle(
                              fontFamily: 'monospace',
                              letterSpacing: 2,
                            ),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: s.connected
                    ? () => showJamInviteSheet(context, c)
                    : null,
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Invitar'),
              ),
              JamInviteFriendButton(jam: c),
              OutlinedButton.icon(
                onPressed: c.canAdd ? () => showJamAddSheet(context, c) : null,
                icon: const Icon(Icons.add),
                label: const Text('Añadir música'),
              ),
              if (!s.connected)
                OutlinedButton.icon(
                  onPressed: c.busy ? null : c.reconnect,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reconectar'),
                ),
            ],
          ),
          if (s.isHost) ...[
            const SizedBox(height: 12),
            SegmentedButton<JamMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: JamMode.synchronized,
                  icon: Icon(Icons.headphones_outlined),
                  label: Text('Escuchando'),
                ),
                ButtonSegment(
                  value: JamMode.queueOnly,
                  icon: Icon(Icons.queue_music),
                  label: Text('Solo añadir'),
                ),
              ],
              selected: {s.mode},
              onSelectionChanged: c.busy
                  ? null
                  : (value) => c.setMode(value.first),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                c.listeningTogether
                    ? 'Todos oyen lo mismo a la vez, cada uno con sus fuentes.'
                    : 'Cada persona escucha lo suyo; la cola se comparte.',
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          ],
          if (!s.isHost && c.listeningTogether)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Escuchar en este dispositivo'),
              subtitle: const Text(
                'Aurora resolverá cada canción con tus propias fuentes de audio.',
              ),
              value: c.bridge.enabled,
              onChanged: c.busy || !s.connected ? null : c.setListening,
            ),
          if (c.bridge.warning != null) ...[
            const SizedBox(height: 8),
            jamNotice(
              context,
              c.bridge.warning!,
              Icons.headphones_outlined,
              action: TextButton(
                onPressed: c.busy ? null : c.bridge.retry,
                child: const Text('Reintentar audio'),
              ),
            ),
          ],
          if (c.error != null) ...[
            const SizedBox(height: 8),
            jamNotice(context, c.error!, Icons.info_outline),
          ],
        ],
      ),
    );
  }

  List<JamQueueEntry> _shownQueue() {
    final playingId = s.playback?.entryId;
    return [
      for (final e in s.visibleQueue)
        if (e.id != playingId) e,
    ];
  }

  Widget _queueHead(BuildContext context, List<JamQueueEntry> shown) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        jamSectionTitle(
          context,
          'Cola · ${shown.length}',
          trailing: TextButton.icon(
            onPressed: c.canAdd ? () => showJamAddSheet(context, c) : null,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Añadir'),
          ),
        ),
        if (shown.isEmpty)
          jamNotice(
            context,
            s.rules.autoplay
                ? 'La cola está vacía. Con el autoplay, Aurora añadirá canciones que le gusten al grupo; también puedes añadir las tuyas.'
                : 'La Jam empieza en silencio. Pulsa «Añadir» para buscar canciones o usar una playlist; solo suena lo que añade la gente.',
            Icons.queue_music,
          ),
      ],
    );
  }

  Widget _leave(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.error,
      ),
      onPressed: c.busy
          ? null
          : () async {
              final host = s.isHost;
              if (!host ||
                  await _confirm(
                    context,
                    'Terminar la Jam',
                    'Se cerrará para todos. Si prefieres que siga, otra persona recibirá el mando.',
                    'Terminar',
                  )) {
                await c.leave();
                if (context.mounted) Navigator.maybeOf(context)?.maybePop();
              }
            },
      icon: const Icon(Icons.logout),
      label: Text(s.isHost ? 'Terminar la Jam' : 'Salir de la Jam'),
    ),
  );

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}
