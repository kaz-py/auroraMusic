import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/shell/presentation/library_page.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_page.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements LibraryPageData {}

void main() {
  testWidgets('every library theme renders its layout', (tester) async {
    expectCoversAllThemes(libraryThemes);
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => libraryThemes[kind]!.buildPage(context, _Data()),
      );
      expect(
        widget,
        kind == AuroraThemeKind.modern
            ? isA<ModernLibraryPage>()
            : isA<LibraryDefaultLayout>(),
        reason: '$kind',
      );
    }
  });
}
