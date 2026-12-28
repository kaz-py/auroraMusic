import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/themes/atelier/jam_atelier.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/jam_modern.dart';
import 'package:aurora_music/features/jam/presentation/themes/brasa/jam_brasa.dart';
import 'package:aurora_music/features/jam/presentation/themes/slush/jam_slush.dart';

/// A theme of the jam page; each lives in
/// `themes/<theme>/jam_<theme>.dart`.
abstract class JamTheme {
  const JamTheme();

  Widget buildPage(BuildContext context, JamPageData data);

  /// Content of the «Invitar» sheet; null keeps the shared sheet.
  /// [friendButton] builds the «Invitar a un amigo» button (empty when it does
  /// not apply) with the given style.
  Widget? buildInviteSheet(
    BuildContext context,
    JamController jam, {
    required Widget Function(ButtonStyle? style) friendButton,
  }) => null;

  /// Content of the «Añadir a la Jam» sheet; null keeps the shared sheet.
  Widget? buildAddSheet(BuildContext context, JamController jam) => null;

  /// Content of the session panel (drawer on desktop, sheet on phones); null
  /// keeps the shared panel. [scroll] is set when the panel sits in a
  /// draggable sheet; [openInvite] opens the invitation sheet.
  Widget? buildSessionPanel(
    BuildContext context,
    JamController jam, {
    ScrollController? scroll,
    required JamInviteOpener openInvite,
  }) => null;
}

const Map<AuroraThemeKind, JamTheme> jamThemes = {
  AuroraThemeKind.atelier: AtelierJamTheme(),
  AuroraThemeKind.modern: ModernJamTheme(),
  AuroraThemeKind.brasa: BrasaJamTheme(),
  AuroraThemeKind.slush: SlushJamTheme(),
};
