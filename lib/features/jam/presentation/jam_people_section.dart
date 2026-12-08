import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';

/// Participants list with host moderation (mute, co-host, permissions, kick).
class JamPeopleSection extends StatelessWidget {
  const JamPeopleSection({super.key, required this.controller});
  final JamController controller;

  JamController get c => controller;
  JamService get s => c.service;

  @override
  Widget build(BuildContext context) {
    final people = [...s.participants]
      ..sort((a, b) {
        final byRole = a.role.index.compareTo(b.role.index);
        return byRole != 0 ? byRole : a.name.compareTo(b.name);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        jamSectionTitle(context, 'Participantes · ${c.peopleCount}'),
        _peopleCard(context, [
          for (final p in people)
            if (isSlush(context))
              _slushPerson(context, p)
            else
              ListTile(
                contentPadding: isModern(context)
                    ? const EdgeInsets.symmetric(horizontal: 8)
                    : EdgeInsets.zero,
                minVerticalPadding: 4,
                leading: JamAvatar(
                  name: p.name,
                  size: 36,
                  image: c.avatarOf(p.id),
                ),
                title: Text(
                  p.id == s.participantId ? '${p.name} (tú)' : p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    jamRoleLabel(p.role),
                    if (!p.connected) 'Desconectado',
                    if (p.muted) 'Silenciado',
                  ].join(' · '),
                ),
                trailing: s.isHost && p.id != 'host' && p.id != s.participantId
                    ? _personMenu(context, p)
                    : null,
              ),
        ]),
      ],
    );
  }

  /// Slush: 44 px avatar, one-line name and state pills.
  Widget _slushPerson(BuildContext context, JamParticipant p) {
    final pal = context.slush;
    final name = p.id == s.participantId ? '${p.name} (tú)' : p.name;
    final menu = s.isHost && p.id != 'host' && p.id != s.participantId;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          JamAvatar(name: p.name, size: 44, image: c.avatarOf(p.id)),
          const SizedBox(width: SlushSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: name,
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: SlushSpacing.s4),
                Wrap(
                  spacing: SlushSpacing.s8,
                  runSpacing: SlushSpacing.s4,
                  children: [
                    SlushPill(
                      jamRoleLabel(p.role),
                      color: switch (p.role) {
                        JamRole.host => Slush.yellow,
                        JamRole.coHost => Slush.lilac,
                        JamRole.guest => Slush.mint,
                      },
                    ),
                    if (!p.connected)
                      SlushPill('Desconectado', color: pal.raised),
                    if (p.muted)
                      const SlushPill('Silenciado', color: Slush.orange),
                  ],
                ),
              ],
            ),
          ),
          if (menu) _personMenu(context, p),
        ],
      ),
    );
  }

  /// Modern: participants in a radio-8 card; Atelier and Slush keep a flat list.
  Widget _peopleCard(BuildContext context, List<Widget> rows) {
    if (!isModern(context)) return Column(children: rows);
    return ModernCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: row,
            ),
        ],
      ),
    );
  }

  Widget _personMenu(BuildContext context, JamParticipant p) =>
      PopupMenuButton<String>(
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
              if (await _confirm(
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
