import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_data.dart';
import 'package:aurora_music/features/dj/presentation/dj_panel_theme.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

export 'package:aurora_music/features/dj/presentation/dj_session_card.dart';

/// DJ panel of the home page; the layout comes from the current theme.
class DjPanel extends StatelessWidget {
  const DjPanel({
    super.key,
    required this.controller,
    this.showRecommendations = true,
  });
  final bool showRecommendations;
  final AppController controller;

  @override
  Widget build(BuildContext context) =>
      djPanelThemes[themeKindOf(context)]!.buildPanel(
        context,
        DjPanelData(
          controller: controller,
          showRecommendations: showRecommendations,
        ),
      );
}
