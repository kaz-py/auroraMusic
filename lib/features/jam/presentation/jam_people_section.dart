import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_person_menu.dart';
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
                    ? JamPersonMenu(controller: c, person: p)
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
          if (menu) JamPersonMenu(controller: c, person: p),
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
}
