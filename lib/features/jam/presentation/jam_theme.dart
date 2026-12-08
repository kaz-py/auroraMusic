import 'package:flutter/material.dart';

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
}

const Map<AuroraThemeKind, JamTheme> jamThemes = {
  AuroraThemeKind.atelier: AtelierJamTheme(),
  AuroraThemeKind.modern: ModernJamTheme(),
  AuroraThemeKind.brasa: BrasaJamTheme(),
  AuroraThemeKind.slush: SlushJamTheme(),
};
