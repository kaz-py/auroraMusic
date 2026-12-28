import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';

/// State and callbacks the library page hands to the current theme.
class LibraryPageData {
  const LibraryPageData({
    required this.controller,
    required this.followService,
    required this.playlist,
    required this.likesSelected,
    required this.onClearSelection,
    required this.onSelectLikes,
    required this.onSelectPlaylist,
    required this.onImportSpotify,
    required this.onCreatePlaylist,
    required this.onOpenEntry,
    required this.askText,
    required this.confirm,
    required this.onSelectMatch,
  });

  final AppController controller;
  final FollowService followService;
  final MusicPlaylist? playlist;
  final bool likesSelected;
  final VoidCallback onClearSelection;
  final VoidCallback onSelectLikes;
  final ValueChanged<MusicPlaylist> onSelectPlaylist;
  final VoidCallback onImportSpotify;
  final VoidCallback onCreatePlaylist;
  final ValueChanged<SearchEntry> onOpenEntry;
  final ShellAskText askText;
  final ShellConfirm confirm;
  final ValueChanged<Track> onSelectMatch;
}
