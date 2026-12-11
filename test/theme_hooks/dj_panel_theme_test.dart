import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/dj/presentation/dj_panel_data.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_default_layout.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements DjPanelData {}

void main() {
  defaultLayoutTest<DjPanelData, DjPanelDefaultLayout, DjPanelTheme>(
    'DJ panel',
    djPanelThemes,
    (theme, context) => theme.buildPanel(context, _Data()),
  );
}
