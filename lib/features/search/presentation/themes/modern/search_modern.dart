import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/search/presentation/search_page.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/features/search/presentation/search_theme.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/modern_search_page.dart';

/// Modern layout of the search page: big field, kind chips and recents, then
/// the results as outlined rows and cards. The Spotify browser reuses the
/// shared layout.
class ModernSearchTheme extends SearchTheme {
  const ModernSearchTheme();

  @override
  Widget buildPage(BuildContext context, SearchPageData data) =>
      data.spotifySearch
      ? SearchDefaultLayout(data: data)
      : ModernSearchPage(data: data);
}
