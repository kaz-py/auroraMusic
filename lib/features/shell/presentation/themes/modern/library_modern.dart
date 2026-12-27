import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/modern_library_page.dart';

/// Modern layout of the library page: playlist covers with the liked songs
/// card, and the playlist detail with its outlined track table.
class ModernLibraryTheme extends LibraryTheme {
  const ModernLibraryTheme();

  @override
  Widget buildPage(BuildContext context, LibraryPageData data) =>
      ModernLibraryPage(data: data);
}
