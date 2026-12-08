import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/features/search/presentation/themes/atelier/search_atelier.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/search_modern.dart';
import 'package:aurora_music/features/search/presentation/themes/brasa/search_brasa.dart';
import 'package:aurora_music/features/search/presentation/themes/slush/search_slush.dart';

/// A theme of the search section; each lives in `themes/<theme>/search_<theme>.dart`.
abstract class SearchTheme {
  const SearchTheme();

  Widget buildPage(BuildContext context, SearchPageData data);
}

const Map<AuroraThemeKind, SearchTheme> searchThemes = {
  AuroraThemeKind.atelier: AtelierSearchTheme(),
  AuroraThemeKind.modern: ModernSearchTheme(),
  AuroraThemeKind.brasa: BrasaSearchTheme(),
  AuroraThemeKind.slush: SlushSearchTheme(),
};

SearchTheme searchThemeOf(BuildContext context) =>
    searchThemes[themeKindOf(context)]!;

/// Search section entry point: lets the current theme lay out [data].
class ShellSearchPage extends StatelessWidget {
  const ShellSearchPage({super.key, required this.data});

  final SearchPageData data;

  @override
  Widget build(BuildContext context) =>
      searchThemeOf(context).buildPage(context, data);
}
