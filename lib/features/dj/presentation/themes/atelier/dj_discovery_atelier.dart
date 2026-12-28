import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/dj/presentation/dj_discovery_page_data.dart';

import 'package:aurora_music/features/dj/presentation/dj_discovery_theme.dart';

/// Atelier layout of the dj discovery page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierDjDiscoveryTheme extends DjDiscoveryTheme {
  const AtelierDjDiscoveryTheme();

  @override
  Widget buildPage(BuildContext context, DjDiscoveryPageData data) =>
      data.buildDefault(context);
}
