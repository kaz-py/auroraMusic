import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/themes/atelier/video_downloads_atelier.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/video_downloads_modern.dart';
import 'package:aurora_music/features/downloads/presentation/themes/brasa/video_downloads_brasa.dart';
import 'package:aurora_music/features/downloads/presentation/themes/slush/video_downloads_slush.dart';

/// A theme of the video downloads page; each lives in
/// `themes/<theme>/video_downloads_<theme>.dart`.
abstract class VideoDownloadsTheme {
  const VideoDownloadsTheme();

  Widget buildPage(BuildContext context, VideoDownloadsPageData data);
}

const Map<AuroraThemeKind, VideoDownloadsTheme> videoDownloadsThemes = {
  AuroraThemeKind.atelier: AtelierVideoDownloadsTheme(),
  AuroraThemeKind.modern: ModernVideoDownloadsTheme(),
  AuroraThemeKind.brasa: BrasaVideoDownloadsTheme(),
  AuroraThemeKind.slush: SlushVideoDownloadsTheme(),
};
