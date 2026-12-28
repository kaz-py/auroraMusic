import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// «En la Jam»: who is in and whether they are connected. Moderation lives in
/// the settings dialog.
class ModernJamPeople extends StatelessWidget {
  const ModernJamPeople({super.key, required this.jam});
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
    final count = jam.peopleCount;
    final listening = people.where((p) => p.connected && p.listening).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(
              'En la Jam',
              style: Cristal.ui(19, weight: 800, color: pal.text),
            ),
            Text(
              '${count == 1 ? '1 persona' : '$count personas'} · '
              '$listening escuchando',
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            ),
          ],
        ),
        const SizedBox(height: 7),
        for (final p in people)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: _row(pal, p),
          ),
      ],
    );
  }

  Widget _row(Cristal pal, JamParticipant p) {
    final me = p.id == jam.service.participantId;
    final s = jam.service;
    final invite = s.invite;
    final latency = s.roundTripMs;
    final detail = [
      if (me) ...[
        'Este equipo',
        if (invite != null && !invite.isRemote && s.isHost) invite.address,
        if (!s.isHost && latency != null) '$latency ms',
      ] else
        p.listening ? 'Escuchando' : 'Solo añade',
      if (p.muted) 'Silenciado',
    ].join(' · ');
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          children: [
            JamAvatar(name: p.name, size: 36, image: jam.avatarOf(p.id)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: me ? 'Vos' : p.name,
                      children: [
                        TextSpan(
                          text: switch (p.role) {
                            JamRole.host => ' · Anfitrión',
                            JamRole.coHost => ' · Co-anfitrión',
                            JamRole.guest => ' · Invitado',
                          },
                          style: Cristal.ui(13, weight: 500, color: pal.text2),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(14, weight: 700, color: pal.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(13, weight: 500, color: pal.text2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 0,
              child: ModernPill(
                p.connected ? 'Conectado' : 'Sin conexión',
                color: p.connected ? pal.signal : pal.like,
                dot: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
