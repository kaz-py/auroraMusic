import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/themes/atelier/downloads_atelier.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/downloads_modern.dart';
import 'package:aurora_music/features/downloads/presentation/themes/brasa/downloads_brasa.dart';
import 'package:aurora_music/features/downloads/presentation/themes/slush/downloads_slush.dart';

/// A theme of the downloads page; each lives in
/// `themes/<theme>/downloads_<theme>.dart`.
abstract class DownloadsTheme {
  const DownloadsTheme();

  Widget buildPage(BuildContext context, DownloadsPageData data);
}

const Map<AuroraThemeKind, DownloadsTheme> downloadsThemes = {
  AuroraThemeKind.atelier: AtelierDownloadsTheme(),
  AuroraThemeKind.modern: ModernDownloadsTheme(),
  AuroraThemeKind.brasa: BrasaDownloadsTheme(),
  AuroraThemeKind.slush: SlushDownloadsTheme(),
};
