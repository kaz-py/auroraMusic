import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/features/search/presentation/search_page.dart';
import 'package:aurora_music/features/search/presentation/search_theme.dart';

/// Slush layout of the search page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class SlushSearchTheme extends SearchTheme {
  const SlushSearchTheme();

  @override
  Widget buildPage(BuildContext context, SearchPageData data) =>
      SearchDefaultLayout(data: data);
}
