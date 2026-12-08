import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';

import 'package:aurora_music/features/studio/presentation/studio_theme.dart';

/// Atelier layout of the studio page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class AtelierStudioTheme extends StudioTheme {
  const AtelierStudioTheme();

  @override
  Widget buildPage(BuildContext context, StudioPageData data) =>
      data.buildDefault(context);
}
