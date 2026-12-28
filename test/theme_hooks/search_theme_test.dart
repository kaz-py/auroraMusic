import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/search/presentation/search_page.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/features/search/presentation/search_theme.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/modern_search_page.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements SearchPageData {
  @override
  bool get spotifySearch => false;
}

void main() {
  testWidgets('every search theme renders its layout', (tester) async {
    expectCoversAllThemes(searchThemes);
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => searchThemes[kind]!.buildPage(context, _Data()),
      );
      expect(
        widget,
        kind == AuroraThemeKind.modern
            ? isA<ModernSearchPage>()
            : isA<SearchDefaultLayout>(),
        reason: '$kind',
      );
    }
  });
}
