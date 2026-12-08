import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';

import 'package:aurora_music/features/studio/presentation/studio_theme.dart';

/// Brasa layout of the studio page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class BrasaStudioTheme extends StudioTheme {
  const BrasaStudioTheme();

  @override
  Widget buildPage(BuildContext context, StudioPageData data) =>
      data.buildDefault(context);
}
