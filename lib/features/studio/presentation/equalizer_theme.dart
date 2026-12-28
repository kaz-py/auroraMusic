import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/atelier/equalizer_atelier.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/equalizer_modern.dart';
import 'package:aurora_music/features/studio/presentation/themes/brasa/equalizer_brasa.dart';
import 'package:aurora_music/features/studio/presentation/themes/slush/equalizer_slush.dart';

/// A theme of the equalizer page; each lives in
/// `themes/<theme>/equalizer_<theme>.dart`.
abstract class EqualizerTheme {
  const EqualizerTheme();

  Widget buildPage(BuildContext context, EqualizerPageData data);
}

const Map<AuroraThemeKind, EqualizerTheme> equalizerThemes = {
  AuroraThemeKind.atelier: AtelierEqualizerTheme(),
  AuroraThemeKind.modern: ModernEqualizerTheme(),
  AuroraThemeKind.brasa: BrasaEqualizerTheme(),
  AuroraThemeKind.slush: SlushEqualizerTheme(),
};
