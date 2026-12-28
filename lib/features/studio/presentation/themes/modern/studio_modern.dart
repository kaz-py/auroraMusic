import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/studio_theme.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_page.dart';

/// Modern layout of the studio page.
class ModernStudioTheme extends StudioTheme {
  const ModernStudioTheme();

  @override
  Widget buildPage(BuildContext context, StudioPageData data) =>
      ModernStudioPage(data: data);
}
