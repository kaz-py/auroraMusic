import 'package:flutter_riverpod/legacy.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:aurora_music/features/sources/data/innertube_source.dart';

/// Home recommendations, cached for the whole session.
final homeRecommendationsProvider = ChangeNotifierProvider<HomeRecommendations>(
  (ref) {
    final app = ref.read(controllerProvider);
    final source = app.source;
    return HomeRecommendations(
      app,
      related: source is InnerTubeSource ? source.related : null,
    );
  },
);
