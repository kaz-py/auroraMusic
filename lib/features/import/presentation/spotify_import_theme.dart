import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/themes/atelier/spotify_import_atelier.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/spotify_import_modern.dart';
import 'package:aurora_music/features/import/presentation/themes/brasa/spotify_import_brasa.dart';
import 'package:aurora_music/features/import/presentation/themes/slush/spotify_import_slush.dart';

/// A theme of the spotify import page; each lives in
/// `themes/<theme>/spotify_import_<theme>.dart`.
abstract class SpotifyImportTheme {
  const SpotifyImportTheme();

  Widget buildPage(BuildContext context, SpotifyImportPageData data);
}

const Map<AuroraThemeKind, SpotifyImportTheme> spotifyImportThemes = {
  AuroraThemeKind.atelier: AtelierSpotifyImportTheme(),
  AuroraThemeKind.modern: ModernSpotifyImportTheme(),
  AuroraThemeKind.brasa: BrasaSpotifyImportTheme(),
  AuroraThemeKind.slush: SlushSpotifyImportTheme(),
};
