import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/dj/presentation/dj_discovery_page_data.dart';
import 'package:aurora_music/features/dj/presentation/dj_discovery_theme.dart';
import 'package:aurora_music/features/dj/presentation/themes/modern/modern_dj_page.dart';

/// Modern layout of the dj discovery page («Tu DJ» board).
class ModernDjDiscoveryTheme extends DjDiscoveryTheme {
  const ModernDjDiscoveryTheme();

  @override
  Widget buildPage(BuildContext context, DjDiscoveryPageData data) =>
      ModernDjPage(data: data);
}
