import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/settings/presentation/settings_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_page.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements SettingsPageData {}

void main() {
  // Modern owns its settings layout (grouped navigation, see
  // themes/modern/settings_modern_page.dart); the other themes keep the
  // shared default layout.
  testWidgets('every settings theme renders its own layout', (tester) async {
    expectCoversAllThemes(settingsThemes);
    for (final kind in AuroraThemeKind.values) {
      final widget = await buildWithContext<Widget>(
        tester,
        (context) => settingsThemes[kind]!.buildPage(context, _Data()),
      );
      if (kind == AuroraThemeKind.modern) {
        expect(widget, isA<ModernSettingsPage>(), reason: '$kind');
      } else {
        expect(widget, isA<SettingsDefaultLayout>(), reason: '$kind');
      }
    }
  });
}
