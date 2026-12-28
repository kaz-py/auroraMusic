import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_page.dart';

/// Modern layout of the settings page: a grouped side navigation and one
/// group at a time, as on the approved canvas board.
class ModernSettingsTheme extends SettingsTheme {
  const ModernSettingsTheme();

  @override
  Widget buildPage(BuildContext context, SettingsPageData data) =>
      ModernSettingsPage(data: data);
}
