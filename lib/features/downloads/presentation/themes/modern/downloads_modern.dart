import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_theme.dart';
import 'package:aurora_music/features/downloads/presentation/themes/modern/modern_local_downloads.dart';

/// Modern layout of the downloads page.
class ModernDownloadsTheme extends DownloadsTheme {
  const ModernDownloadsTheme();

  @override
  Widget buildPage(BuildContext context, DownloadsPageData data) =>
      ModernLocalDownloads(data: data);
}
