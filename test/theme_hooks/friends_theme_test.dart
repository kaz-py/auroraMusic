import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/friends/presentation/friends_default_layout.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/friends_theme.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'theme_hooks_helpers.dart';

class _Data extends Fake implements FriendsPageData {}

void main() {
  defaultLayoutTest<FriendsPageData, FriendsDefaultLayout, FriendsTheme>(
    'friends',
    friendsThemes,
    (theme, context) => theme.buildPage(context, _Data()),
    redesigned:const {AuroraThemeKind.modern},
  );
}
