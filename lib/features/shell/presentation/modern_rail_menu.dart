/// Menu behind the Modern rail avatar: the views that have no rail item on the
/// boards, followed by the account menu. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/features/shell/presentation/shell_sections.dart';

/// Views without a rail item.
const _views = [4, 5, 6, studioSection, 11];

const _account = -1;

Future<void> showModernRailMenu(
  BuildContext anchor, {
  required ValueChanged<int> onNavigate,
  required VoidCallback onAccount,
}) async {
  final box = anchor.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(anchor).context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null || !box.attached) return;
  PopupMenuItem<int> item(int value, IconData icon, String label) =>
      PopupMenuItem<int>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Flexible(child: Text(label)),
          ],
        ),
      );
  final picked = await showMenu<int>(
    context: anchor,
    position: RelativeRect.fromRect(
      box.localToGlobal(box.size.topRight(Offset.zero), ancestor: overlay) &
          Size.zero,
      Offset.zero & overlay.size,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    items: [
      for (final id in _views)
        if (id != studioSection || studioAvailable)
          item(id, shellSectionIcons[id]!, shellSectionTitles[id]!),
      const PopupMenuDivider(),
      item(_account, Icons.person_outline_rounded, 'Perfil y cuenta'),
    ],
  );
  if (picked == null || !anchor.mounted) return;
  picked == _account ? onAccount() : onNavigate(picked);
}
