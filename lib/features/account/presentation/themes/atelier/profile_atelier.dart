import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/profile_default_layout.dart';
import 'package:aurora_music/features/account/presentation/profile_theme.dart';

/// Atelier layout of the profile page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierProfileTheme extends ProfileTheme {
  const AtelierProfileTheme();

  @override
  Widget buildPage(BuildContext context, ProfilePageData data) =>
      ProfileDefaultLayout(data: data);
}
