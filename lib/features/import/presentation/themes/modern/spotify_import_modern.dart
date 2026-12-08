import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_theme.dart';

/// Modern layout of the spotify import page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class ModernSpotifyImportTheme extends SpotifyImportTheme {
  const ModernSpotifyImportTheme();

  @override
  Widget buildPage(BuildContext context, SpotifyImportPageData data) =>
      data.buildDefault(context);
}
