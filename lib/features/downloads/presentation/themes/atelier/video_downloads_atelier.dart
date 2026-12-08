import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/downloads/presentation/video_downloads_default_layout.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_theme.dart';

/// Atelier layout of the video downloads page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierVideoDownloadsTheme extends VideoDownloadsTheme {
  const AtelierVideoDownloadsTheme();

  @override
  Widget buildPage(BuildContext context, VideoDownloadsPageData data) =>
      VideoDownloadsDefaultLayout(data: data);
}
