import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_theme.dart';
import 'package:aurora_music/features/import/presentation/themes/modern/modern_spotify_page.dart';

/// Modern layout of the spotify import page.
class ModernSpotifyImportTheme extends SpotifyImportTheme {
  const ModernSpotifyImportTheme();

  @override
  Widget buildPage(BuildContext context, SpotifyImportPageData data) =>
      ModernSpotifyPage(data: data);
}
