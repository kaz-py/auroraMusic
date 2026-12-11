import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/friends/presentation/friends_default_layout.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/friends_theme.dart';

/// Brasa layout of the friends page. Edit this file to give the theme its
/// own design; it currently renders the shared default layout.
class BrasaFriendsTheme extends FriendsTheme {
  const BrasaFriendsTheme();

  @override
  Widget buildPage(BuildContext context, FriendsPageData data) =>
      FriendsDefaultLayout(data: data);
}
