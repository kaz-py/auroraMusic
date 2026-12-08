import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/settings/presentation/settings_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements SettingsPageData {}

void main() {
  defaultLayoutTest<SettingsPageData, SettingsDefaultLayout, SettingsTheme>(
    'settings',
    settingsThemes,
    (theme, context) => theme.buildPage(context, _Data()),
  );
}
