import '../../about_settings.dart';
import '../../settings_layout.dart';
import 'settings_context.dart';

SettingsSection aboutSection(ShellSettingsContext _) => SettingsSection(
  title: 'Acerca de',
  subtitle: 'Versión y nota de uso',
  tab: 5,
  builder: () => [const AboutSettings()],
);
