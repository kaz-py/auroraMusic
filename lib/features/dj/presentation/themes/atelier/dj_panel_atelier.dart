import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/dj/presentation/dj_panel_data.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_default_layout.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_theme.dart';

/// Atelier layout of the home DJ panel. Edit this file to give the theme its
/// own design; it currently renders the shared default layout.
class AtelierDjPanelTheme extends DjPanelTheme {
  const AtelierDjPanelTheme();

  @override
  Widget buildPanel(BuildContext context, DjPanelData data) =>
      DjPanelDefaultLayout(data: data);
}
