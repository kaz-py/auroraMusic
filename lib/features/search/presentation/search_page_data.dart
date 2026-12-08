import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/presentation/spotify_auto_add.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';

/// State and callbacks the search section hands to the current theme.
class SearchPageData {
  const SearchPageData({
    required this.controller,
    required this.searchController,
    required this.searchFocus,
    required this.spotifySearch,
    required this.onSpotifySearchChanged,
    required this.onSearchChanged,
    required this.onSubmit,
    required this.spotifyAdder,
    required this.onImportPlaylist,
    required this.followService,
    required this.onSelectMatch,
  });

  final AppController controller;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final bool spotifySearch;
  final ValueChanged<bool> onSpotifySearchChanged;
  final VoidCallback onSearchChanged;
  final ValueChanged<String> onSubmit;
  final SpotifyAutoAdder spotifyAdder;
  final VoidCallback onImportPlaylist;
  final FollowService followService;
  final ValueChanged<Track> onSelectMatch;
}
