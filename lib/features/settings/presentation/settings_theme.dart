import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/themes/atelier/settings_atelier.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern.dart';
import 'package:aurora_music/features/settings/presentation/themes/brasa/settings_brasa.dart';
import 'package:aurora_music/features/settings/presentation/themes/slush/settings_slush.dart';

/// A theme of the settings page; each lives in
/// `themes/<theme>/settings_<theme>.dart`.
abstract class SettingsTheme {
  const SettingsTheme();

  Widget buildPage(BuildContext context, SettingsPageData data);
}

const Map<AuroraThemeKind, SettingsTheme> settingsThemes = {
  AuroraThemeKind.atelier: AtelierSettingsTheme(),
  AuroraThemeKind.modern: ModernSettingsTheme(),
  AuroraThemeKind.brasa: BrasaSettingsTheme(),
  AuroraThemeKind.slush: SlushSettingsTheme(),
};

/// Settings page entry point: lets the current theme lay out [data].
class ShellSettingsPage extends StatelessWidget {
  const ShellSettingsPage({super.key, required this.data});

  final SettingsPageData data;

  @override
  Widget build(BuildContext context) =>
      settingsThemes[themeKindOf(context)]!.buildPage(context, data);
}
