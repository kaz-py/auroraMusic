import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_qr_code.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:aurora_music/shared/theme/modern_switch.dart';

/// Board QR paper on dark; light mode keeps plain white.
const _qrPaperDark = Color(0xffe8ecf4);

/// Scroll end that clears the mini player and the bottom bar on the phone.
const double modernJamPhoneClearance = 168;

/// Corner radius of the sheets of the Jam section.
const _sheetRadius = 24.0;

/// Widest Jam sheet on desktop.
const double modernJamSheetWidth = 520;

/// Opens a Jam sheet with the Modern shape; [maxWidth] caps its width.
Future<void> showModernJamSheet(
  BuildContext context,
  WidgetBuilder builder, {
  double maxWidth = modernJamSheetWidth,
  bool tall = false,
}) {
  final height = MediaQuery.sizeOf(context).height;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: tall,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(_sheetRadius)),
    ),
    constraints: BoxConstraints(
      maxWidth: maxWidth,
      maxHeight: tall ? height * .9 : double.infinity,
    ),
    builder: builder,
  );
}

/// QR of an invitation on the board paper; black ink on white stays
/// scannable.
class ModernJamQr extends StatelessWidget {
  const ModernJamQr({super.key, required this.data, required this.size});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Cristal.of(context).dark;
    final qr = JamQrCode(data: data, size: size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 120 ? 16 : 12),
      child: dark
          ? ColorFiltered(
              colorFilter: const ColorFilter.mode(
                _qrPaperDark,
                BlendMode.modulate,
              ),
              child: qr,
            )
          : qr,
    );
  }
}

/// Outlined notice for messages and warnings of the Jam section.
class ModernJamNotice extends StatelessWidget {
  const ModernJamNotice(
    this.message, {
    super.key,
    this.icon = Icons.info_outline,
    this.action,
  });
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ModernPanel(
        radius: 12,
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(icon, size: 18, color: pal.accent),
            Text(message, style: Cristal.ui(13, color: pal.text)),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Heading of a section: bold title and a quieter note beside it.
class ModernJamHeading extends StatelessWidget {
  const ModernJamHeading(
    this.title, {
    super.key,
    this.note,
    this.size = 19,
    this.noteSize = 13,
  });
  final String title;
  final String? note;
  final double size, noteSize;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(title, style: Cristal.ui(size, weight: 800, color: pal.text)),
        if (note != null)
          Text(
            note!,
            style: Cristal.ui(noteSize, weight: 500, color: pal.text2),
          ),
      ],
    );
  }
}

/// Copies the invitation text and confirms it.
Future<void> copyModernJamInvite(BuildContext context, JamInvite invite) async {
  await Clipboard.setData(
    ClipboardData(
      text: invite.isRemote
          ? 'Únete a mi Jam en Aurora: ${invite.encode()} '
                '(código ${invite.code})'
          : invite.encode(),
    ),
  );
  if (context.mounted) {
    jamSay(context, 'Invitación copiada. Compártela solo con quien quieras.');
  }
}

/// Label of the connection badge of the access card.
String modernJamLinkLabel({required bool connected, required bool remote}) =>
    !connected
    ? 'Sin conexión'
    : remote
    ? 'Internet · P2P'
    : 'Red local';

/// Busy bar, errors and the audio warning of the Jam, above the lists.
class ModernJamNotices extends StatelessWidget {
  const ModernJamNotices({super.key, required this.jam});
  final JamController jam;

  @override
  Widget build(BuildContext context) {
    final s = jam.service;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (jam.busy) const LinearProgressIndicator(minHeight: 2),
        for (final message in [jam.error, if (!s.connected) s.error])
          if (message != null) ModernJamNotice(message),
        if (jam.bridge.warning != null)
          ModernJamNotice(
            jam.bridge.warning!,
            action: ModernOutlineButton(
              label: 'Reintentar audio',
              height: 34,
              fontSize: 13,
              onPressed: jam.busy ? null : jam.bridge.retry,
            ),
          ),
      ],
    );
  }
}

/// Guest switch to hear the Jam on this device.
class ModernJamListenSwitch extends StatelessWidget {
  const ModernJamListenSwitch({super.key, required this.jam});
  final JamController jam;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final off = jam.busy || !jam.service.connected;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Escuchar en este dispositivo',
                  style: Cristal.ui(14, weight: 700, color: pal.text),
                ),
                const SizedBox(height: 2),
                Text(
                  'Aurora resolverá cada canción con tus propias fuentes de '
                  'audio.',
                  style: Cristal.ui(12, weight: 500, color: pal.text2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ModernSwitch(
            label: 'Escuchar en este dispositivo',
            value: jam.bridge.enabled,
            onChanged: off ? (_) {} : jam.setListening,
          ),
        ],
      ),
    );
  }
}
