import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';

import 'package:aurora_music/features/jam/presentation/jam_theme.dart';

/// Modern layout of the jam page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class ModernJamTheme extends JamTheme {
  const ModernJamTheme();

  @override
  Widget buildPage(BuildContext context, JamPageData data) =>
      data.buildDefault(context);
}
