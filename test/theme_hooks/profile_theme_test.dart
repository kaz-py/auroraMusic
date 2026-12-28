import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/account/presentation/profile_default_layout.dart';
import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/profile_theme.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_page.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements ProfilePageData {}

void main() {
  // Modern owns its account layout (themes/modern/profile_modern_page.dart);
  // the other themes keep the shared default layout.
  testWidgets('every profile theme renders its own layout', (tester) async {
    expectCoversAllThemes(profileThemes);
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => profileThemes[kind]!.buildPage(context, _Data()),
      );
      if (kind == AuroraThemeKind.modern) {
        expect(widget, isA<ModernProfilePage>(), reason: '$kind');
      } else {
        expect(widget, isA<ProfileDefaultLayout>(), reason: '$kind');
      }
    }
  });
}
