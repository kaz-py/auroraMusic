import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/jam/presentation/jam_page_data.dart';
import 'package:aurora_music/features/jam/presentation/jam_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements JamPageData {
  _Data(this.buildDefault);

  @override
  final WidgetBuilder buildDefault;
}

void main() {
  buildDefaultTest<JamTheme>(
    'jam',
    jamThemes,
    (theme, context, buildDefault) =>
        theme.buildPage(context, _Data(buildDefault)),
    redesigned: {AuroraThemeKind.modern},
  );
}
