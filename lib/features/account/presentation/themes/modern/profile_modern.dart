import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/profile_theme.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_page.dart';

/// Modern layout of the profile page: the account header, sign-in or
/// sync status, and the FMTracker stats below.
class ModernProfileTheme extends ProfileTheme {
  const ModernProfileTheme();

  @override
  Widget buildPage(BuildContext context, ProfilePageData data) =>
      ModernProfilePage(data: data);
}
