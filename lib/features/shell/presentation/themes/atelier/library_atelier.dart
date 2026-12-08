import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/library_page.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';

/// Atelier layout of the library page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierLibraryTheme extends LibraryTheme {
  const AtelierLibraryTheme();

  @override
  Widget buildPage(BuildContext context, LibraryPageData data) =>
      LibraryDefaultLayout(data: data);
}
