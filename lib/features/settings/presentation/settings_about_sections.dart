import 'package:aurora_music/features/settings/presentation/about_settings.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';

SettingsSection aboutSection(ShellSettingsContext _) => SettingsSection(
  title: 'Acerca de',
  subtitle: 'Versión y nota de uso',
  tab: 5,
  builder: () => [const AboutSettings()],
);
