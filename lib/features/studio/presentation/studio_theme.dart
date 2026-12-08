import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/atelier/studio_atelier.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/studio_modern.dart';
import 'package:aurora_music/features/studio/presentation/themes/brasa/studio_brasa.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/studio_slush.dart';

/// A theme of the studio page; each lives in
/// `themes/<theme>/studio_<theme>.dart`.
abstract class StudioTheme {
  const StudioTheme();

  Widget buildPage(BuildContext context, StudioPageData data);
}

const Map<AuroraThemeKind, StudioTheme> studioThemes = {
  AuroraThemeKind.atelier: AtelierStudioTheme(),
  AuroraThemeKind.modern: ModernStudioTheme(),
  AuroraThemeKind.brasa: BrasaStudioTheme(),
  AuroraThemeKind.slush: SlushStudioTheme(),
};
