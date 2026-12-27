import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_theme.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements SpotifyImportPageData {
  _Data(this.buildDefault);

  @override
  final WidgetBuilder buildDefault;
}

void main() {
  buildDefaultTest<SpotifyImportTheme>(
    'spotify import',
    spotifyImportThemes,
    (theme, context, buildDefault) =>
        theme.buildPage(context, _Data(buildDefault)),
    redesigned: {AuroraThemeKind.modern},
  );
}
