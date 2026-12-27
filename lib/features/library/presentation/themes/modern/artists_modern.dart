import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/library/presentation/artists_page_data.dart';
import 'package:aurora_music/features/library/presentation/artists_theme.dart';
import 'package:aurora_music/features/library/presentation/themes/modern/modern_artists_page.dart';

/// Modern layout of the artists page, after the `ModernArtistas` board.
class ModernArtistsTheme extends ArtistsTheme {
  const ModernArtistsTheme();

  @override
  Widget buildPage(BuildContext context, ArtistsPageData data) =>
      ModernArtistsPage(data: data);
}
