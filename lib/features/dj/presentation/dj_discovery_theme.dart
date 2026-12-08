import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/dj/presentation/dj_discovery_page_data.dart';
import 'package:aurora_music/features/dj/presentation/themes/atelier/dj_discovery_atelier.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/dj_discovery_modern.dart';
import 'package:aurora_music/features/dj/presentation/themes/brasa/dj_discovery_brasa.dart';
import 'package:aurora_music/features/dj/presentation/themes/slush/dj_discovery_slush.dart';

/// A theme of the dj discovery page; each lives in
/// `themes/<theme>/dj_discovery_<theme>.dart`.
abstract class DjDiscoveryTheme {
  const DjDiscoveryTheme();

  Widget buildPage(BuildContext context, DjDiscoveryPageData data);
}

const Map<AuroraThemeKind, DjDiscoveryTheme> djDiscoveryThemes = {
  AuroraThemeKind.atelier: AtelierDjDiscoveryTheme(),
  AuroraThemeKind.modern: ModernDjDiscoveryTheme(),
  AuroraThemeKind.brasa: BrasaDjDiscoveryTheme(),
  AuroraThemeKind.slush: SlushDjDiscoveryTheme(),
};
