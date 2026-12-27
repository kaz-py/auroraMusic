import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_person_menu.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_rules.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Widest settings dialog.
const _dialogWidth = 520.0;

/// Dialog with the listening mode, moderation and host rules.
Future<void> showModernJamSettings(
  BuildContext context,
  JamController jam,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _dialogWidth),
      child: AnimatedBuilder(
        animation: jam,
        builder: (context, _) {
          final pal = Cristal.of(context);
          final s = jam.service;
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              if (s.isHost) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (mode, label, icon) in const [
                      (
                        JamMode.synchronized,
                        'Escuchando',
                        Icons.headphones_outlined,
                      ),
                      (JamMode.queueOnly, 'Solo añadir', Icons.queue_music),
                    ])
                      ModernChip(
                        label: label,
                        icon: icon,
                        selected: s.mode == mode,
                        onTap: jam.busy ? null : () => jam.setMode(mode),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  jam.listeningTogether
                      ? 'Todos oyen lo mismo a la vez, cada uno con sus '
                            'fuentes.'
                      : 'Cada persona escucha lo suyo; la cola se comparte.',
                  style: Cristal.ui(12, weight: 500, color: pal.text2),
                ),
                const SizedBox(height: 16),
              ],
              ModernJamHeading('Participantes · ${jam.peopleCount}', size: 18),
              const SizedBox(height: 8),
              _People(jam: jam),
              if (s.isHost) ...[
                const SizedBox(height: 20),
                ModernJamRules(jam: jam),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: ModernOutlineButton(
                  label: 'Cerrar',
                  height: 40,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          );
        },
      ),
    ),
  ),
);

/// Participants with their role, state and (for the host) moderation menu.
class _People extends StatelessWidget {
  const _People({required this.jam});
  final JamController jam;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final people = [...s.participants]
      ..sort((a, b) {
        final byRole = a.role.index.compareTo(b.role.index);
        return byRole != 0 ? byRole : a.name.compareTo(b.name);
      });
    return ModernPanel(
      radius: 16,
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          for (final p in people)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  JamAvatar(name: p.name, size: 36, image: jam.avatarOf(p.id)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.id == s.participantId ? '${p.name} (tú)' : p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Cristal.ui(14, weight: 700, color: pal.text),
                        ),
                        Text(
                          [
                            jamRoleLabel(p.role),
                            if (!p.connected) 'Desconectado',
                            if (p.muted) 'Silenciado',
                          ].join(' · '),
                          style: Cristal.ui(13, weight: 500, color: pal.text2),
                        ),
                      ],
                    ),
                  ),
                  if (s.isHost && p.id != 'host' && p.id != s.participantId)
                    JamPersonMenu(controller: jam, person: p),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Leaves the Jam; the host confirms first.
Future<void> leaveModernJam(BuildContext context, JamController jam) async {
  if (jam.service.isHost) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar la Jam'),
        content: const Text(
          'Se cerrará para todos. Si prefieres que siga, otra persona '
          'recibirá el mando.',
        ),
        actions: [
          ModernOutlineButton(
            label: 'Cancelar',
            height: 40,
            onPressed: () => Navigator.pop(context, false),
          ),
          ModernOutlineButton(
            label: 'Terminar',
            height: 40,
            foreground: Cristal.of(context).like,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  await jam.leave();
}
