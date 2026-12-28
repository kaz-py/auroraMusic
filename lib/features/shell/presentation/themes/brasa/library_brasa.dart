import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/library_page.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';

/// Brasa layout of the library page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class BrasaLibraryTheme extends LibraryTheme {
  const BrasaLibraryTheme();

  @override
  Widget buildPage(BuildContext context, LibraryPageData data) =>
      LibraryDefaultLayout(data: data);
}
