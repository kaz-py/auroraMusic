import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/themes/atelier/friends_atelier.dart';
import 'package:aurora_music/features/friends/presentation/themes/modern/friends_modern.dart';
import 'package:aurora_music/features/friends/presentation/themes/brasa/friends_brasa.dart';
import 'package:aurora_music/features/friends/presentation/themes/slush/friends_slush.dart';

/// A theme of the friends page; each lives in
/// `themes/<theme>/friends_<theme>.dart`.
abstract class FriendsTheme {
  const FriendsTheme();

  Widget buildPage(BuildContext context, FriendsPageData data);
}

const Map<AuroraThemeKind, FriendsTheme> friendsThemes = {
  AuroraThemeKind.atelier: AtelierFriendsTheme(),
  AuroraThemeKind.modern: ModernFriendsTheme(),
  AuroraThemeKind.brasa: BrasaFriendsTheme(),
  AuroraThemeKind.slush: SlushFriendsTheme(),
};
