import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/themes/atelier/profile_atelier.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern.dart';
import 'package:aurora_music/features/account/presentation/themes/brasa/profile_brasa.dart';
import 'package:aurora_music/features/account/presentation/themes/slush/profile_slush.dart';

/// A theme of the profile page; each lives in
/// `themes/<theme>/profile_<theme>.dart`.
abstract class ProfileTheme {
  const ProfileTheme();

  Widget buildPage(BuildContext context, ProfilePageData data);
}

const Map<AuroraThemeKind, ProfileTheme> profileThemes = {
  AuroraThemeKind.atelier: AtelierProfileTheme(),
  AuroraThemeKind.modern: ModernProfileTheme(),
  AuroraThemeKind.brasa: BrasaProfileTheme(),
  AuroraThemeKind.slush: SlushProfileTheme(),
};
