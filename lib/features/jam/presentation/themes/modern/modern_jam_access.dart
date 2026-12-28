import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_settings.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// «Para entrar»: QR and code for the host, invitation summary for guests.
class ModernJamAccess extends StatelessWidget {
  const ModernJamAccess({super.key, required this.jam, this.minHeight = 0});
  final JamController jam;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final invite = s.invite;
    return ModernPanel(
      radius: 26,
      padding: const EdgeInsets.all(22),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (minHeight - 46).clamp(0.0, double.infinity),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Para entrar',
                        style: Cristal.ui(18, weight: 800, color: pal.text),
                      ),
                    ),
                    ModernPill(
                      modernJamLinkLabel(
                        connected: s.connected,
                        remote: s.isRemote,
                      ),
                      color: s.connected ? pal.signal : pal.like,
                      dot: true,
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                if (invite != null)
                  ...s.isHost
                      ? _host(context, pal, invite)
                      : _guest(context, pal, invite),
              ],
            ),
            _footer(context, pal, invite),
          ],
        ),
      ),
    );
  }

  List<Widget> _host(BuildContext context, Cristal pal, JamInvite invite) {
    final remote = invite.isRemote;
    return [
      ModernJamQr(data: invite.encode(), size: 168),
      const SizedBox(height: 11),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: SelectableText(
          remote ? invite.code : invite.endpoint,
          maxLines: 1,
          style: Cristal.mono(
            remote ? 34 : 20,
            color: pal.text,
            tracking: remote ? .14 : 0,
            height: 1.1,
          ),
        ),
      ),
      const SizedBox(height: 5),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Text(
          'Escaneá el QR o pasá el código. Cualquiera con el enlace entra y '
          'puede votar.',
          textAlign: TextAlign.center,
          style: Cristal.ui(12.5, weight: 500, color: pal.text2),
        ),
      ),
      const SizedBox(height: 11),
      Row(
        children: [
          Expanded(
            child: ModernOutlineButton(
              label: 'Copiar enlace',
              icon: Icons.link,
              primary: true,
              height: 40,
              padding: 8,
              onPressed: () => copyModernJamInvite(context, invite),
            ),
          ),
          if (remote) ...[
            const SizedBox(width: 8),
            Expanded(
              child: ModernOutlineButton(
                label: 'Nuevo código',
                icon: Icons.refresh,
                height: 40,
                padding: 8,
                onPressed: () => jamGuard(context, jam.service.rotateCode),
              ),
            ),
          ],
        ],
      ),
    ];
  }

  List<Widget> _guest(BuildContext context, Cristal pal, JamInvite invite) {
    final s = jam.service;
    final host = jam.hostName;
    final hostId = s.participants
        .where((p) => p.role == JamRole.host)
        .firstOrNull
        ?.id;
    return [
      const SizedBox(height: 18),
      JamAvatar(
        name: host,
        size: 88,
        image: hostId == null ? null : jam.avatarOf(hostId),
      ),
      const SizedBox(height: 10),
      Text(
        '$host te invitó',
        textAlign: TextAlign.center,
        style: Cristal.ui(18, weight: 800, color: pal.text),
      ),
      const SizedBox(height: 10),
      Text(
        'Sos invitado en esta Jam. La anfitriona decide si los invitados '
        'pueden añadir canciones.',
        textAlign: TextAlign.center,
        style: Cristal.ui(13, weight: 500, color: pal.text2),
      ),
      if (invite.isRemote) ...[
        const SizedBox(height: 14),
        Text(
          invite.code,
          style: Cristal.mono(30, color: pal.text, tracking: .14),
        ),
      ],
      const SizedBox(height: 14),
      ModernOutlineButton(
        label: 'Añadir canción',
        icon: Icons.add,
        primary: true,
        height: 40,
        onPressed: jam.canAdd ? () => showModernJamAdd(context, jam) : null,
      ),
      if (jam.listeningTogether) ModernJamListenSwitch(jam: jam),
    ];
  }

  Widget _footer(BuildContext context, Cristal pal, JamInvite? invite) {
    final s = jam.service;
    final hours = invite?.expiresAt.difference(DateTime.now()).inHours ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Divider(height: 1, color: pal.border),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                s.isHost ? Icons.schedule : Icons.circle,
                size: s.isHost ? 16 : 8,
                color: s.isHost ? pal.text2 : pal.signal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      !s.isHost
                          ? (!s.connected
                                ? 'Reconectando'
                                : s.roundTripMs == null
                                ? 'Conectado'
                                : 'Conectado · ${s.roundTripMs} ms')
                          : hours < 1
                          ? 'El código vence en menos de 1 h'
                          : 'El código vence en $hours h',
                      style: Cristal.ui(12.5, weight: 500, color: pal.text2),
                    ),
                    if (s.isHost && invite != null && !invite.isRemote)
                      Text(
                        'LAN: ${invite.endpoint}',
                        style: Cristal.mono(
                          10.5,
                          color: pal.text3,
                          tracking: 0,
                        ),
                      ),
                  ],
                ),
              ),
              if (!s.isHost)
                ModernChip(
                  label: 'Salir',
                  onTap: jam.busy ? null : () => leaveModernJam(context, jam),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
