import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';

import 'package:aurora_music/features/jam/presentation/jam_theme.dart';

/// Atelier layout of the jam page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierJamTheme extends JamTheme {
  const AtelierJamTheme();

  @override
  Widget buildPage(BuildContext context, JamPageData data) =>
      data.buildDefault(context);
}
