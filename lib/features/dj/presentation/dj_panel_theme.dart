import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_data.dart';
import 'package:aurora_music/features/dj/presentation/themes/atelier/dj_panel_atelier.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/dj_panel_modern.dart';
import 'package:aurora_music/features/dj/presentation/themes/brasa/dj_panel_brasa.dart';
import 'package:aurora_music/features/dj/presentation/themes/slush/dj_panel_slush.dart';

/// A theme of the home DJ panel; each lives in
/// `themes/<theme>/dj_panel_<theme>.dart`.
abstract class DjPanelTheme {
  const DjPanelTheme();

  Widget buildPanel(BuildContext context, DjPanelData data);
}

const Map<AuroraThemeKind, DjPanelTheme> djPanelThemes = {
  AuroraThemeKind.atelier: AtelierDjPanelTheme(),
  AuroraThemeKind.modern: ModernDjPanelTheme(),
  AuroraThemeKind.brasa: BrasaDjPanelTheme(),
  AuroraThemeKind.slush: SlushDjPanelTheme(),
};
