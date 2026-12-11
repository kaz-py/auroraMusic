import 'package:aurora_music/app/app_controller.dart';

/// State the home DJ panel hands to the current theme.
class DjPanelData {
  const DjPanelData({
    required this.controller,
    this.showRecommendations = true,
  });
  final AppController controller;

  /// Whether the recommendation lists are shown (false when the host draws
  /// its own list).
  final bool showRecommendations;
}
