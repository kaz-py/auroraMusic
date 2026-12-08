import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/downloads/presentation/downloads_page_data.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_default_layout.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_theme.dart';

/// Atelier layout of the downloads page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierDownloadsTheme extends DownloadsTheme {
  const AtelierDownloadsTheme();

  @override
  Widget buildPage(BuildContext context, DownloadsPageData data) =>
      DownloadsDefaultLayout(data: data);
}
