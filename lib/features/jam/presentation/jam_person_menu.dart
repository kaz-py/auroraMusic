import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';

/// Moderation menu of one participant (mute, co-host, permissions, kick,
/// ban); shown to the host only.
class JamPersonMenu extends StatelessWidget {
  const JamPersonMenu({
    super.key,
    required this.controller,
    required this.person,
  });
  final JamController controller;
  final JamParticipant person;

  JamController get c => controller;
  JamService get s => c.service;
  JamParticipant get p => person;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Acciones para ${p.name}',
    onSelected: (action) => jamGuard(context, () async {
      switch (action) {
        case 'mute':
          await s.setMuted(p.id, !p.muted);
        case 'cohost':
          await s.setCoHost(p.id, p.role != JamRole.coHost);
        case 'perms':
          await _permissions(context, p);
        case 'kick':
          await s.kick(p.id);
        case 'ban':
          if (await jamConfirm(
            context,
            'Bloquear a ${p.name}',
            'No podrá volver a entrar a esta Jam.',
            'Bloquear',
          )) {
            await s.kick(p.id, ban: true);
          }
      }
    }),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'mute',
        child: Text(p.muted ? 'Quitar silencio' : 'Silenciar'),
      ),
      PopupMenuItem(
        value: 'cohost',
        child: Text(
          p.role == JamRole.coHost ? 'Quitar co-host' : 'Hacer co-host',
        ),
      ),
      if (p.role == JamRole.guest)
        const PopupMenuItem(value: 'perms', child: Text('Permisos…')),
      const PopupMenuItem(value: 'kick', child: Text('Quitar de la Jam')),
      const PopupMenuItem(value: 'ban', child: Text('Bloquear')),
    ],
  );

  Future<void> _permissions(BuildContext context, JamParticipant person) async {
    var permissions = person.permissions;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          Widget tile(
            String label,
            bool value,
            JamPermissions Function(bool) change,
          ) => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            value: value,
            onChanged: (v) => setDialogState(() => permissions = change(v!)),
          );
          return AlertDialog(
            title: Text('Permisos de ${person.name}'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  tile(
                    'Añadir canciones',
                    permissions.add,
                    (v) => permissions.copyWith(add: v),
                  ),
                  tile(
                    'Pausar y reanudar',
                    permissions.pause,
                    (v) => permissions.copyWith(pause: v),
                  ),
                  tile(
                    'Saltar canciones',
                    permissions.skip,
                    (v) => permissions.copyWith(skip: v),
                  ),
                  tile(
                    'Reordenar la cola',
                    permissions.reorder,
                    (v) => permissions.copyWith(reorder: v),
                  ),
                  tile(
                    'Quitar canciones',
                    permissions.remove,
                    (v) => permissions.copyWith(remove: v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  c.setPermissions(person.id, permissions);
                  Navigator.pop(context);
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }
}
