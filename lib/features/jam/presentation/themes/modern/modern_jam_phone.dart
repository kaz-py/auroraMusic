import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_compact.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_queue.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_settings.dart';
import 'package:aurora_music/shared/theme/modern_back_scope.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Gap between the sections of the phone board.
const _sectionGap = 12.0;

/// Phone layout of an active Jam (board «Modern móvil, Jam»): title row with
/// the role and the options menu, then access, people and queue. The session
/// panel reuses it inside its drawer or sheet ([scroll], [onBack], [bottom]).
class ModernJamPhone extends StatelessWidget {
  const ModernJamPhone({
    super.key,
    required this.jam,
    required this.onInvite,
    this.scroll,
    this.onBack,
    this.bottom = modernJamPhoneClearance,
  });
  final JamController jam;
  final ScrollController? scroll;

  /// Opens the invitation sheet.
  final JamInviteOpener onInvite;

  /// Back action; defaults to the one the shell offers, if any.
  final VoidCallback? onBack;

  /// Space below the queue.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final back = onBack ?? ModernBackScope.maybeOf(context);
    return ListView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom),
      children: [
        ModernJamPhoneHeader(jam: jam, onBack: back),
        const SizedBox(height: _sectionGap),
        ModernJamNotices(jam: jam),
        ModernJamCompactAccess(jam: jam, onInvite: onInvite),
        const SizedBox(height: _sectionGap),
        ModernJamPeopleStrip(jam: jam),
        const SizedBox(height: _sectionGap),
        ModernJamQueue(jam: jam, touch: true, compact: true),
      ],
    );
  }
}

/// Menu entries of the «⋯» button of the phone header.
enum _JamOption { settings, newCode, reconnect, leave }

/// «Jam» title, role badge, people count and the options menu.
class ModernJamPhoneHeader extends StatelessWidget {
  const ModernJamPhoneHeader({super.key, required this.jam, this.onBack});
  final JamController jam;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    return Row(
      children: [
        if (onBack != null)
          IconButton(
            tooltip: 'Volver',
            onPressed: onBack,
            icon: const Icon(Icons.chevron_left),
          ),
        Text(
          'Jam',
          style: Cristal.ui(28, weight: 800, color: pal.text, tracking: -.02),
        ),
        const SizedBox(width: 8),
        ModernPill(s.isHost ? 'Anfitrión' : 'Invitado', color: pal.signal),
        const Spacer(),
        Icon(Icons.circle, size: 7, color: s.connected ? pal.signal : pal.like),
        const SizedBox(width: 4),
        Text('${jam.peopleCount}', style: Cristal.ui(10.5, color: pal.text2)),
        PopupMenuButton<_JamOption>(
          tooltip: 'Opciones de la Jam',
          icon: Icon(Icons.more_horiz, color: pal.text2),
          onSelected: (option) => _run(context, option),
          itemBuilder: (_) => [
            if (s.isHost)
              const PopupMenuItem(
                value: _JamOption.settings,
                child: Text('Ajustes de la Jam'),
              ),
            if (s.isHost && s.isRemote)
              const PopupMenuItem(
                value: _JamOption.newCode,
                child: Text('Nuevo código'),
              ),
            if (!s.connected)
              const PopupMenuItem(
                value: _JamOption.reconnect,
                child: Text('Reconectar'),
              ),
            PopupMenuItem(
              value: _JamOption.leave,
              child: Text(s.isHost ? 'Terminar Jam' : 'Salir de la Jam'),
            ),
          ],
        ),
      ],
    );
  }

  void _run(BuildContext context, _JamOption option) {
    switch (option) {
      case _JamOption.settings:
        showModernJamSettings(context, jam);
      case _JamOption.newCode:
        jamGuard(context, jam.service.rotateCode);
      case _JamOption.reconnect:
        if (!jam.busy) jam.reconnect();
      case _JamOption.leave:
        if (!jam.busy) leaveModernJam(context, jam);
    }
  }
}
