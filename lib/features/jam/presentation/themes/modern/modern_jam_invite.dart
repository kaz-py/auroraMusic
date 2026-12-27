import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';

const _qrSize = 192.0;

/// «Invitar a la Jam»: QR, code and the share actions on thin outlines, with
/// the wording and sizes of the «Para entrar» card of the board.
class ModernJamInviteSheet extends StatelessWidget {
  const ModernJamInviteSheet({
    super.key,
    required this.jam,
    required this.friendButton,
  });
  final JamController jam;

  /// Builds the «Invitar a un amigo» button with the given style.
  final Widget Function(ButtonStyle? style) friendButton;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final invite = jam.service.invite;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Invitar a la Jam',
              style: Cristal.ui(22, weight: 800, color: pal.text),
            ),
            const SizedBox(height: 6),
            Text(
              'Escanea el código QR o comparte el código. Todos pueden '
              'añadir canciones.',
              textAlign: TextAlign.center,
              style: Cristal.ui(13, weight: 500, color: pal.text2),
            ),
            const SizedBox(height: 16),
            if (invite == null)
              Text(
                'Aún no hay una Jam activa.',
                style: Cristal.ui(14, weight: 500, color: pal.text2),
              )
            else ...[
              ModernJamQr(data: invite.encode(), size: _qrSize),
              const SizedBox(height: 14),
              if (invite.isRemote) ...[
                Text(
                  'CÓDIGO',
                  style: Cristal.mono(10.5, color: pal.text2, tracking: 0),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  invite.code,
                  style: Cristal.mono(34, color: pal.text, tracking: .14),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  invite.encode(),
                  style: Cristal.mono(11, color: pal.text3, tracking: 0),
                ),
              ] else
                SelectableText(
                  'Red local · ${invite.endpoint}',
                  style: Cristal.mono(14, color: pal.text, tracking: 0),
                ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (invite.isRemote)
                    ModernOutlineButton(
                      label: 'Copiar código',
                      icon: Icons.tag,
                      height: 40,
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: invite.code),
                        );
                        if (context.mounted) {
                          jamSay(context, 'Código copiado.');
                        }
                      },
                    ),
                  friendButton(_friendStyle(pal)),
                  ModernOutlineButton(
                    label: invite.isRemote
                        ? 'Compartir enlace'
                        : 'Copiar invitación',
                    icon: Icons.ios_share,
                    primary: true,
                    height: 40,
                    onPressed: () => copyModernJamInvite(context, invite),
                  ),
                ],
              ),
              if (!invite.isRemote) ...[
                const SizedBox(height: 12),
                Text(
                  'Red local: los dispositivos deben estar en el mismo Wi-Fi.',
                  textAlign: TextAlign.center,
                  style: Cristal.ui(12, weight: 500, color: pal.text2),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// Outlined style of the friend invitation, matching the other buttons.
  ButtonStyle _friendStyle(Cristal pal) => OutlinedButton.styleFrom(
    foregroundColor: pal.text,
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 18),
    side: BorderSide(color: pal.border),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: Cristal.ui(15, weight: 700),
  );
}
