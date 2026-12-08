import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';

/// Modern layout of the settings page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class ModernSettingsTheme extends SettingsTheme {
  const ModernSettingsTheme();

  @override
  Widget buildPage(BuildContext context, SettingsPageData data) =>
      SettingsDefaultLayout(data: data);
}
