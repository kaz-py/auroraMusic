import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_default_layout.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements VideoDownloadsPageData {}

void main() {
  defaultLayoutTest<
    VideoDownloadsPageData,
    VideoDownloadsDefaultLayout,
    VideoDownloadsTheme
  >(
    'video downloads',
    videoDownloadsThemes,
    (theme, context) => theme.buildPage(context, _Data()),
    redesigned: {AuroraThemeKind.modern},
  );
}
