import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Board QR size and padding on the phone.
const _compactQr = 96.0;

/// Width of one person on the phone strip.
const _personWidth = 78.0;

/// «Para entrar» of the phone board: small QR and code beside the actions.
/// Guests get the host and the code instead of the QR.
class ModernJamCompactAccess extends StatelessWidget {
  const ModernJamCompactAccess({
    super.key,
    required this.jam,
    required this.onInvite,
  });
  final JamController jam;

  /// Opens the invitation sheet.
  final JamInviteOpener onInvite;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final invite = s.invite;
    return ModernPanel(
      radius: 18,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Para entrar',
                  style: Cristal.ui(15, weight: 800, color: pal.text),
                ),
              ),
              ModernPill(
                modernJamLinkLabel(connected: s.connected, remote: s.isRemote),
                color: s.connected ? pal.signal : pal.like,
                dot: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (invite != null)
            s.isHost
                ? _host(context, pal, invite)
                : _guest(context, pal, invite),
        ],
      ),
    );
  }

  Widget _host(BuildContext context, Cristal pal, JamInvite invite) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          ModernJamQr(data: invite.encode(), size: _compactQr),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invite.isRemote ? 'CÓDIGO' : 'RED LOCAL',
                  style: Cristal.mono(10.5, color: pal.text2, tracking: 0),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    invite.isRemote ? invite.code : invite.endpoint,
                    maxLines: 1,
                    style: Cristal.mono(
                      invite.isRemote ? 24 : 16,
                      color: pal.text,
                      tracking: invite.isRemote ? .12 : 0,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: ModernOutlineButton(
                        label: 'Invitar',
                        icon: Icons.group_outlined,
                        primary: true,
                        height: 40,
                        fontSize: 13,
                        padding: 12,
                        onPressed: jam.service.connected
                            ? () => onInvite(context, jam)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    ModernOutlineButton(
                      label: 'Copiar enlace de la Jam',
                      icon: Icons.link,
                      iconOnly: true,
                      height: 40,
                      radius: 11,
                      onPressed: () => copyModernJamInvite(context, invite),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Escaneá el QR o compartí el código.',
        style: Cristal.ui(11, weight: 500, color: pal.text2),
      ),
    ],
  );

  Widget _guest(BuildContext context, Cristal pal, JamInvite invite) {
    final host = jam.hostName;
    final hostId = jam.service.participants
        .where((p) => p.role == JamRole.host)
        .firstOrNull
        ?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            JamAvatar(
              name: host,
              size: 56,
              image: hostId == null ? null : jam.avatarOf(hostId),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$host te invitó',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cristal.ui(15, weight: 800, color: pal.text),
                  ),
                  if (invite.isRemote)
                    Text(
                      invite.code,
                      style: Cristal.mono(20, color: pal.text, tracking: .12),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ModernOutlineButton(
          label: 'Añadir canción',
          icon: Icons.add,
          primary: true,
          height: 40,
          fontSize: 13,
          onPressed: jam.canAdd ? () => showModernJamAdd(context, jam) : null,
        ),
        if (jam.listeningTogether) ModernJamListenSwitch(jam: jam),
      ],
    );
  }
}

/// «En la Jam» of the phone board: a strip of avatars with their state.
class ModernJamPeopleStrip extends StatelessWidget {
  const ModernJamPeopleStrip({super.key, required this.jam});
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
    final listening = people.where((p) => p.connected && p.listening).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModernJamHeading(
          'En la Jam',
          note: '$listening escuchando',
          size: 15,
          noteSize: 11.5,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 7,
          runSpacing: 8,
          children: [
            for (final p in people)
              SizedBox(
                width: _personWidth,
                child: Column(
                  children: [
                    JamAvatar(
                      name: p.name,
                      size: 38,
                      image: jam.avatarOf(p.id),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      p.id == s.participantId ? 'Vos' : p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cristal.ui(11, weight: 700, color: pal.text),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 7,
                          color: p.connected ? pal.signal : pal.like,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            p.connected ? 'Conectado' : 'Sin conexión',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Cristal.ui(
                              9.5,
                              weight: 500,
                              color: pal.text2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
