import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';

/// Slush layout of the settings page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class SlushSettingsTheme extends SettingsTheme {
  const SlushSettingsTheme();

  @override
  Widget buildPage(BuildContext context, SettingsPageData data) =>
      SettingsDefaultLayout(data: data);
}
