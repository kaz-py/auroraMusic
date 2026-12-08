import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/account/presentation/profile_default_layout.dart';
import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/profile_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements ProfilePageData {}

void main() {
  defaultLayoutTest<ProfilePageData, ProfileDefaultLayout, ProfileTheme>(
    'profile',
    profileThemes,
    (theme, context) => theme.buildPage(context, _Data()),
  );
}
