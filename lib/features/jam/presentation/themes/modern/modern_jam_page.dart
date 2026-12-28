import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_access.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_phone.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_people.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_queue.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_settings.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Width under which the phone board layout is used.
const _phoneWidth = 700.0;

/// Horizontal padding of the desktop page (both sides).
const _wideSides = 96.0;

/// Content width from which the access card sits beside the lists.
const _twoColumns = 760.0;

/// Board height of the access card, and the page height taken by the padding
/// and the heading above it.
const _accessHeight = 620.0;
const _headingHeight = 119.0;

class ModernJamPage extends StatelessWidget {
  const ModernJamPage({super.key, required this.data});
  final JamPageData data;

  @override
  Widget build(BuildContext context) {
    final jam = data.jam;
    if (jam == null) return data.buildDefault(context);
    return AnimatedBuilder(
      animation: jam,
      builder: (context, _) {
        final s = jam.service;
        final active =
            s.connected ||
            s.connection == JamConnection.disconnected && s.invite != null;
        return active
            ? _Session(jam: jam, data: data)
            : data.buildDefault(context);
      },
    );
  }
}

class _Session extends StatelessWidget {
  const _Session({required this.jam, required this.data});
  final JamController jam;
  final JamPageData data;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, box) {
        final s = jam.service;
        if (box.maxWidth < _phoneWidth) {
          return ModernJamPhone(jam: jam, onInvite: data.openInvite);
        }
        final columns = box.maxWidth - _wideSides >= _twoColumns;
        final height = columns
            ? (box.maxHeight - _headingHeight).clamp(0.0, _accessHeight)
            : 0.0;
        final access = ModernJamAccess(jam: jam, minHeight: height);
        final lists = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModernJamPeople(jam: jam),
            const SizedBox(height: 14),
            ModernJamQueue(jam: jam, touch: false),
          ],
        );
        return ListView(
          padding: modernPagePadding(box.maxWidth),
          children: [
            ModernPageTitle(
              title: 'Jam',
              subtitle: s.isHost
                  ? 'Por internet (P2P) o en tu red local. La cola es de todos.'
                  : 'Te uniste a la Jam de ${jam.hostName}. La cola es de '
                        'todos.',
              actions: _actions(context),
            ),
            const SizedBox(height: 16),
            ModernJamNotices(jam: jam),
            if (columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 360, child: access),
                  const SizedBox(width: 24),
                  Expanded(child: lists),
                ],
              )
            else ...[
              access,
              const SizedBox(height: 24),
              lists,
            ],
          ],
        );
      },
    ),
  );

  List<Widget> _actions(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    return [
      ModernSegmented(
        labels: const ['Anfitrión', 'Invitado'],
        selected: s.isHost ? 0 : 1,
        onSelect: null,
      ),
      if (!s.connected)
        ModernOutlineButton(
          label: 'Reconectar',
          icon: Icons.refresh,
          onPressed: jam.busy ? null : jam.reconnect,
        ),
      if (s.isHost)
        ModernOutlineButton(
          label: 'Ajustes de la Jam',
          icon: Icons.tune,
          iconOnly: true,
          onPressed: () => showModernJamSettings(context, jam),
        ),
      ModernOutlineButton(
        label: s.isHost ? 'Terminar Jam' : 'Salir de la Jam',
        icon: s.isHost ? Icons.close : Icons.chevron_left,
        foreground: pal.like,
        onPressed: jam.busy ? null : () => leaveModernJam(context, jam),
      ),
      ModernOutlineButton(
        label: 'Invitar amigos',
        icon: Icons.group_outlined,
        primary: true,
        onPressed: s.connected ? () => data.openInvite(context, jam) : null,
      ),
    ];
  }
}
