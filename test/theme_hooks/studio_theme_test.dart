import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/studio_theme.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements StudioPageData {
  _Data(this.buildDefault);

  @override
  final WidgetBuilder buildDefault;
}

void main() {
  buildDefaultTest<StudioTheme>(
    'studio',
    studioThemes,
    (theme, context, buildDefault) =>
        theme.buildPage(context, _Data(buildDefault)),
    redesigned: {AuroraThemeKind.modern},
  );
}
