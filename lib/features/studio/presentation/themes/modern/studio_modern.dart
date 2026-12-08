import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';

import 'package:aurora_music/features/studio/presentation/studio_theme.dart';

/// Modern layout of the studio page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class ModernStudioTheme extends StudioTheme {
  const ModernStudioTheme();

  @override
  Widget buildPage(BuildContext context, StudioPageData data) =>
      data.buildDefault(context);
}
