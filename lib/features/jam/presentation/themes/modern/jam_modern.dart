import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/jam_theme.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_invite.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_page.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_phone.dart';

/// Modern layout of the jam page («Jam» boards) and of the sheets and panel
/// of the Jam section.
class ModernJamTheme extends JamTheme {
  const ModernJamTheme();

  @override
  Widget buildPage(BuildContext context, JamPageData data) =>
      ModernJamPage(data: data);

  @override
  Widget? buildInviteSheet(
    BuildContext context,
    JamController jam, {
    required Widget Function(ButtonStyle? style) friendButton,
  }) => ModernJamInviteSheet(jam: jam, friendButton: friendButton);

  @override
  Widget? buildAddSheet(BuildContext context, JamController jam) =>
      ModernJamAddSheet(jam: jam);

  @override
  Widget? buildSessionPanel(
    BuildContext context,
    JamController jam, {
    ScrollController? scroll,
    required JamInviteOpener openInvite,
  }) => ModernJamPhone(
    jam: jam,
    onInvite: openInvite,
    scroll: scroll,
    bottom: _panelBottom,
    onBack: () => Navigator.maybeOf(context)?.maybePop(),
  );
}

/// Space below the queue inside the session panel.
const _panelBottom = 24.0;
