import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/library/presentation/artists_page_data.dart';

import 'package:aurora_music/features/library/presentation/artists_theme.dart';

/// Atelier layout of the artists page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierArtistsTheme extends ArtistsTheme {
  const AtelierArtistsTheme();

  @override
  Widget buildPage(BuildContext context, ArtistsPageData data) =>
      data.buildDefault(context);
}
