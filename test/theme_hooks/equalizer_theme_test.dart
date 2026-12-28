import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements EqualizerPageData {
  _Data(this.buildDefault);

  @override
  final WidgetBuilder buildDefault;

  /// Sheets and side columns: every theme keeps the compact panel there.
  @override
  bool get fullPage => false;
}

void main() {
  buildDefaultTest<EqualizerTheme>(
    'equalizer',
    equalizerThemes,
    (theme, context, buildDefault) =>
        theme.buildPage(context, _Data(buildDefault)),
  );
}
