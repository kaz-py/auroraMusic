import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/library/presentation/artists_page_data.dart';
import 'package:aurora_music/features/library/presentation/themes/atelier/artists_atelier.dart';
import 'package:aurora_music/features/library/presentation/themes/modern/artists_modern.dart';
import 'package:aurora_music/features/library/presentation/themes/brasa/artists_brasa.dart';
import 'package:aurora_music/features/library/presentation/themes/slush/artists_slush.dart';

/// A theme of the artists page; each lives in
/// `themes/<theme>/artists_<theme>.dart`.
abstract class ArtistsTheme {
  const ArtistsTheme();

  Widget buildPage(BuildContext context, ArtistsPageData data);
}

const Map<AuroraThemeKind, ArtistsTheme> artistsThemes = {
  AuroraThemeKind.atelier: AtelierArtistsTheme(),
  AuroraThemeKind.modern: ModernArtistsTheme(),
  AuroraThemeKind.brasa: BrasaArtistsTheme(),
  AuroraThemeKind.slush: SlushArtistsTheme(),
};
