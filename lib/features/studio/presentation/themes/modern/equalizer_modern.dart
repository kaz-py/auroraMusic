import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_theme.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_page.dart';

/// Modern layout of the equalizer: the board on the equalizer section, the
/// shared compact panel in sheets and side columns.
class ModernEqualizerTheme extends EqualizerTheme {
  const ModernEqualizerTheme();

  @override
  Widget buildPage(BuildContext context, EqualizerPageData data) =>
      data.fullPage ? ModernEqPage(data: data) : data.buildDefault(context);
}
