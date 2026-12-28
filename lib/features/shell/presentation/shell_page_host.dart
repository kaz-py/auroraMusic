import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/library/application/follow_service.dart';
import 'package:aurora_music/features/dj/application/home_recommendations.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/library/presentation/artists_page.dart';
import 'package:aurora_music/features/dj/presentation/dj_discovery_page.dart';
import 'package:aurora_music/features/friends/presentation/friends_page.dart';
import 'package:aurora_music/features/home/presentation/home_music_page.dart';
import 'package:aurora_music/features/jam/presentation/jam_page.dart';
import 'package:aurora_music/features/queue/presentation/queue_panel.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';
import 'package:aurora_music/features/shell/presentation/shell_sections.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_panel.dart';
import 'package:aurora_music/features/jam/presentation/spotify_auto_add.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_studio_page.dart';
import 'package:aurora_music/features/studio/application/studio_factory.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/features/studio/presentation/studio_page.dart';
import 'package:aurora_music/features/downloads/presentation/video_downloads_page.dart';
import 'package:aurora_music/features/playback/presentation/vinyl_player.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/search/presentation/search_theme.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/shared/widgets/shell_callbacks.dart';

/// Shell callbacks used while composing the pages.
class ShellPageActions {
  const ShellPageActions({
    required this.navigate,
    required this.back,
    required this.submitSearch,
    required this.openEntry,
    required this.createPlaylist,
    required this.importPlaylist,
    required this.importSpotify,
    required this.matchSpotify,
    required this.askText,
    required this.confirm,
    required this.openLikes,
    required this.openPlaylist,
    required this.clearSelection,
    required this.selectLikes,
    required this.selectPlaylist,
    required this.setSpotifySearch,
    required this.searchChanged,
    required this.joinJam,
    required this.openProfile,
  });

  final ValueChanged<int> navigate;
  final VoidCallback back;
  final ValueChanged<String> submitSearch;
  final ValueChanged<SearchEntry> openEntry;
  final VoidCallback createPlaylist;
  final VoidCallback importPlaylist;
  final VoidCallback importSpotify;
  final ValueChanged<Track> matchSpotify;
  final ShellAskText askText;
  final ShellConfirm confirm;
  final VoidCallback openLikes;
  final ValueChanged<MusicPlaylist> openPlaylist;
  final VoidCallback clearSelection;
  final VoidCallback selectLikes;
  final ValueChanged<MusicPlaylist> selectPlaylist;
  final ValueChanged<bool> setSpotifySearch;
  final VoidCallback searchChanged;
  final Future<void> Function(String code) joinJam;

  /// Opens Settings on the profile section.
  final VoidCallback openProfile;
}

/// Builds the current section plus the persistent video and Jam pages. The
/// shell only decides navigation; every page gets its dependencies here.
class ShellPageHost extends StatelessWidget {
  const ShellPageHost({
    super.key,
    required this.controller,
    required this.chrome,
    required this.scope,
    required this.section,
    required this.jam,
    required this.jamVisited,
    required this.videosVisited,
    required this.ensureJam,
    required this.onJamCreated,
    required this.friendsChat,
    required this.follow,
    required this.suggestions,
    required this.search,
    required this.searchFocus,
    required this.spotifySearch,
    required this.adder,
    required this.playlist,
    required this.likesSelected,
    required this.settingsPage,
    required this.actions,
  });

  final AppController controller;
  final ShellChrome chrome;
  final ShellScope scope;
  final int section;
  final JamController? jam;
  final bool jamVisited;
  final bool videosVisited;
  final JamController Function() ensureJam;
  final ValueChanged<JamController> onJamCreated;
  final ValueNotifier<String?> friendsChat;
  final FollowService follow;
  final HomeRecommendations suggestions;
  final TextEditingController search;
  final FocusNode searchFocus;
  final bool spotifySearch;
  final SpotifyAutoAdder adder;
  final MusicPlaylist? playlist;
  final bool likesSelected;
  final Widget settingsPage;
  final ShellPageActions actions;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Offstage(
        offstage: [9, 11].contains(section),
        child: chrome.pageTransition(context, scope, _page(context)),
      ),
      if (videosVisited)
        Offstage(
          offstage: section != 11,
          child: _framed(
            context,
            VideoDownloadsPage(
              key: const ValueKey('video-downloads-page'),
              source: controller.source,
              supportDirectory: controller.supportDirectory,
              videos: controller.videoDownloads,
              app: controller,
              onSection: actions.navigate,
            ),
          ),
        ),
      if (jamVisited)
        Offstage(
          key: const ValueKey('jam-session'),
          offstage: section != 9,
          child: TickerMode(
            enabled: section == 9,
            child: JamPage(
              key: const ValueKey('persistent-jam-page'),
              controller: controller,
              jam: ensureJam(),
              onControllerReady: onJamCreated,
            ),
          ),
        ),
    ],
  );

  Widget _framed(BuildContext context, Widget child) =>
      chrome.framed(context, scope, child);

  Widget _page(BuildContext context) {
    final c = controller;
    switch (section) {
      case 1:
        return _framed(context, _searchPage(c));
      case 2:
        return _framed(context, _library(c));
      case 3:
        return _framed(
          context,
          DownloadsStudioPage(controller: c, onSection: actions.navigate),
        );
      case 4:
        return VinylPlayer(
          controller: c,
          follow: follow,
          onSection: actions.navigate,
          onBack: actions.back,
          jam: jam,
        );
      case 5:
        return chrome.sectionOverride(context, scope, 5) ??
            QueuePanel(controller: c);
      case 7:
        return _framed(context, settingsPage);
      case 8:
        return DjDiscoveryPage(
          controller: c,
          onSearch: () => actions.navigate(1),
          onOpenPlayer: () => actions.navigate(4),
        );
      case 13:
        return chrome.sectionOverride(context, scope, 13) ??
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: EqualizerPanel(
                controller: c,
                onClose: () => actions.navigate(0),
              ),
            );
      case 12:
        return _framed(
          context,
          ArtistsPage(
            controller: c,
            follow: follow,
            tracks: c.tracks,
            onPlay: c.playTrack,
            onSearch: (query) {
              search.text = query;
              actions.navigate(1);
              if (query.isNotEmpty) actions.submitSearch(query);
            },
          ),
        );
      case 14:
        return _framed(
          context,
          FriendsPage(
            controller: c,
            openChat: friendsChat,
            jam: jam,
            onSettings: () => actions.navigate(7),
            onJoinJam: actions.joinJam,
          ),
        );
      case studioSection:
        return StudioPage(
          key: const ValueKey('studio-page'),
          createController: () => createStudioController(c),
          library: () => c.tracks,
          playlists: () => c.playlists,
          search: (query) async {
            await c.search(query);
            return c.searchResults;
          },
          onClose: () => actions.navigate(0),
        );
      case spotifyImportSection:
        return _framed(
          context,
          SpotifyImportPanel(
            controller: c,
            onOpenLibrary: () => actions.navigate(2),
          ),
        );
      case 9:
      case 11:
        return const SizedBox.shrink();
      default:
        return _home(c);
    }
  }

  Widget _home(AppController c) => HomeMusicPage(
    follow: follow,
    suggestions: suggestions,
    onOpenEntry: actions.openEntry,
    onSearchQuery: (query) {
      search.text = query;
      actions.setSpotifySearch(false);
      actions.navigate(1);
      actions.submitSearch(query);
    },
    controller: c,
    onSearch: () => actions.navigate(1),
    onDownloads: () => actions.navigate(3),
    onVinyl: () => actions.navigate(4),
    onSettings: () => actions.navigate(7),
    onLibrary: () => actions.navigate(2),
    onDjPage: () => actions.navigate(8),
    onProfile: actions.openProfile,
    onLikes: actions.openLikes,
    onOpenPlaylist: actions.openPlaylist,
  );

  Widget _searchPage(AppController c) => ShellSearchPage(
    data: SearchPageData(
      controller: c,
      searchController: search,
      searchFocus: searchFocus,
      spotifySearch: spotifySearch,
      onSpotifySearchChanged: actions.setSpotifySearch,
      onSearchChanged: actions.searchChanged,
      onSubmit: actions.submitSearch,
      spotifyAdder: adder,
      onImportPlaylist: actions.importPlaylist,
      followService: follow,
      onSelectMatch: actions.matchSpotify,
    ),
  );

  Widget _library(AppController c) => ShellLibraryPage(
    data: LibraryPageData(
      controller: c,
      followService: follow,
      playlist: playlist,
      likesSelected: likesSelected,
      onClearSelection: actions.clearSelection,
      onSelectLikes: actions.selectLikes,
      onSelectPlaylist: actions.selectPlaylist,
      onImportSpotify: actions.importSpotify,
      onCreatePlaylist: actions.createPlaylist,
      onOpenEntry: actions.openEntry,
      askText: actions.askText,
      confirm: actions.confirm,
      onSelectMatch: actions.matchSpotify,
    ),
  );
}
