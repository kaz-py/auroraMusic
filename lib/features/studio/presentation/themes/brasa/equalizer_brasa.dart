import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';

import 'package:aurora_music/features/studio/presentation/equalizer_theme.dart';

/// Brasa layout of the equalizer page. Edit this file to give the
/// theme its own design; it currently renders the shared default layout.
class BrasaEqualizerTheme extends EqualizerTheme {
  const BrasaEqualizerTheme();

  @override
  Widget buildPage(BuildContext context, EqualizerPageData data) =>
      data.buildDefault(context);
}
