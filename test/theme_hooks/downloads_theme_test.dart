import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_default_layout.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements DownloadsPageData {}

void main() {
  defaultLayoutTest<DownloadsPageData, DownloadsDefaultLayout, DownloadsTheme>(
    'downloads',
    downloadsThemes,
    (theme, context) => theme.buildPage(context, _Data()),
    redesigned: {AuroraThemeKind.modern},
  );
}
