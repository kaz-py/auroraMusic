import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/audio_backend.dart';
import 'package:aurora_music/core/cloud_auth_links.dart';
import 'package:aurora_music/core/desktop_shell.dart';
import 'package:aurora_music/features/discord/application/duvet_presence.dart';
import 'package:aurora_music/core/linux_memory.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/library/application/follow_providers.dart';
import 'package:aurora_music/features/dj/application/home_recommendations_provider.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_save.dart';
import 'package:aurora_music/features/friends/application/friends_providers.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_protocol.dart';
import 'package:aurora_music/features/lyrics/application/lyrics_auto_sync.dart';
import 'package:aurora_music/features/lyrics/application/lyrics_service.dart';
import 'package:aurora_music/features/remote/application/aurora_remote_actions.dart';
import 'package:aurora_music/features/remote/application/remote_control_service.dart';
import 'package:aurora_music/features/shortcuts/presentation/shortcut_host.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/features/updater/application/update_controller.dart';
import 'package:aurora_music/features/voice/application/voice_command_service.dart';
import 'package:aurora_music/features/library/presentation/artist_mode.dart';
import 'package:aurora_music/features/jam/presentation/jam_flows.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/features/playback/presentation/mini_window.dart';
import 'package:aurora_music/features/account/presentation/profile_menu.dart';
import 'package:aurora_music/features/account/presentation/listen_claim.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/shell/presentation/panel_visibility.dart';
import 'package:aurora_music/features/shell/presentation/shell_chrome.dart';
import 'package:aurora_music/features/shell/presentation/shell_nav.dart';
import 'package:aurora_music/features/jam/presentation/jam_spotify_helpers.dart';
import 'package:aurora_music/features/shell/presentation/shell_frame.dart';
import 'package:aurora_music/features/shell/presentation/shell_mini_player.dart';
import 'package:aurora_music/features/shell/presentation/shell_page_host.dart';
import 'package:aurora_music/features/shell/presentation/shell_shortcuts.dart';
import 'package:aurora_music/features/settings/presentation/settings_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/settings_theme.dart';
import 'package:aurora_music/shared/widgets/shell_sheets.dart';
import 'package:aurora_music/features/jam/presentation/spotify_auto_add.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/shared/widgets/track_actions.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';
import 'package:aurora_music/features/shell/presentation/shell_history.dart';
export 'package:aurora_music/shared/widgets/artwork.dart';
export 'package:aurora_music/features/shell/presentation/spectrum_view.dart';

class AuroraShell extends ConsumerStatefulWidget {
  const AuroraShell({super.key});
  @override
  ConsumerState<AuroraShell> createState() => _AuroraShellState();
}

class _AuroraShellState extends ConsumerState<AuroraShell>
    with WidgetsBindingObserver {
  int _section = 0;

  /// Side panels collapsed or hidden by the user (remembered).
  late final ShellPanels _panels;
  void _panelsChanged() {
    if (mounted) setState(() {});
  }

  /// Chrome and scope of the last layout: the `LayoutBuilder` in `build` sets
  /// them and `_content`/`_page` read them within that same build.
  late ShellChrome _chrome;
  late ShellScope _scope;
  bool _jamVisited = false;
  bool _videosVisited = false;
  bool _navigationPending = false;
  JamController? _jam;

  /// Friend whose chat is open in Friends (`null`: the list). Shared by the
  /// notices and «back».
  final _friendsChat = ValueNotifier<String?>(null);

  /// Mini mode (compact window, Windows only): `MiniWindowView` replaces the
  /// shell while it is active.
  bool _miniWindow = false;

  Future<void> _setMiniWindow(bool on) async {
    if (_miniWindow == on) return;
    final done = await WindowControls.setMiniWindow(on);
    // Leaving always returns even if the native window fails: it must not trap
    // the user.
    if (!mounted || (on && !done)) return;
    setState(() => _miniWindow = on);
  }

  /// A single Jam controller for chip, bottom bar, panel and page.
  JamController _ensureJam() {
    _jam ??= JamController(app: ref.read(controllerProvider))
      ..addListener(_jamChanged);
    return _jam!;
  }

  void _openJamPanel() => showJamPanel(context, _ensureJam());
  Future<void> _startJam({List<Track> seed = const []}) =>
      startJamFlow(context, _ensureJam(), seed: seed);
  bool _spotifySearch = false;
  SpotifyAutoAdder? _spotifyAdderCache;

  /// Spotify → YouTube automatic matcher; without InnerTube it falls back to
  /// the manual dialog.
  SpotifyAutoAdder get _spotifyAdder =>
      _spotifyAdderCache ??= buildSpotifyAutoAdder(
        app: () => ref.read(controllerProvider),
        messenger: () => mounted ? ScaffoldMessenger.maybeOf(context) : null,
        jam: () => _jam,
        showManual: (track, replacing) => showSpotifyManualMatch(
          context,
          ref.read(controllerProvider),
          _spotifyAdderCache!,
          track,
          replacing,
        ),
      );

  MusicPlaylist? _playlist;
  bool _likesSelected = false;
  final _history = ShellNavigationHistory();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  late final AudioBackend _audio;
  late final DesktopShell _desktop;
  late final DuvetPresence _duvet;
  final _memory = LinuxMemoryTuning();
  late final RemoteControlService _remote;
  late final VoiceCommandService _voice;
  late final LyricsService _lyricsSyncService;
  late final AppController _syncOwner;
  // There is a visible consumer of the spectrum: Vinyl, EQ or the EQ sheet.
  bool get _playerOpen =>
      _section == 4 || _section == 13 || equalizerSheetsOpen.value > 0;
  bool _foreground = true;
  bool _analysisEnabled = false;
  late final UpdateController _updates;
  late final ListenClaim _listenClaim;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
    _panels = ShellPanels(ref.read(controllerProvider).preferences)
      ..addListener(_panelsChanged);
    _audio = ref.read(controllerProvider).audio;
    _listenClaim = ListenClaim(context, ref.read(controllerProvider));
    _updates = UpdateController(ref.read(controllerProvider).preferences)
      ..start();
    WindowControls.install();
    _desktop = DesktopShell(ref.read(controllerProvider))..start();
    _duvet = DuvetPresence(ref.read(controllerProvider))..start();
    _memory.start();
    final app = ref.read(controllerProvider);
    final remoteActions = AuroraRemoteActions(
      app,
      currentJam: () => _jam,
      ensureJam: () => mounted ? _ensureJam() : null,
    );
    _voice = VoiceCommandService(
      app.preferences,
      remoteActions,
      supportDirectory: app.supportDirectory,
    )..start();
    _syncOwner = app;
    app.onTrackSaved = (track, playlist) {
      if (app.fmtracker case final fm? when mounted) {
        if (playlist == null && !track.isLocal) {
          syncFmTrackerLike(context, fm, track, 'Añadida a favoritos');
        } else {
          offerFmTrackerSave(
            context,
            fm,
            track,
            playlist == null ? 'Añadida a favoritos' : 'Añadida a «$playlist»',
          );
        }
      }
    };
    _lyricsSyncService = LyricsService();
    app.lyricsAutoSync = LyricsAutoSync(
      _lyricsSyncService,
      available: () => _voice.lyricsSyncEnabled && _voice.analysisReady,
      modelPath: () => _voice.modelPath,
    );
    _remote = RemoteControlService(
      app.preferences,
      remoteActions,
      discoveryFile: File(
        p.join(app.supportDirectory.path, 'remote_control.json'),
      ),
    )..start();
    _audio.setVisualizationEnabled(false);
    equalizerSheetsOpen.addListener(_eqSheetChanged);
    _listenForJamLinks();
    _startFollow();
    _startSpotifyMatching();
  }

  /// Requests + unheard songs, for the «Friends» badge.
  int get _friendsBadge {
    final f = ref.watch(friendsServiceProvider);
    return f.unseenCount + f.incoming.length;
  }

  /// Matches pending Spotify songs with YouTube.
  AppController? _spotifyMatchController;

  void _startSpotifyMatching() {
    final c = ref.read(controllerProvider);
    _spotifyMatchController = c;
    c.onSpotifyMatchFinished = (matched, total) {
      if (!mounted) return;
      showUndoSnackBar(
        ScaffoldMessenger.maybeOf(context),
        Text(
          matched == total
              ? 'Spotify: $matched canciones emparejadas con YouTube'
              : 'Spotify: $matched de $total canciones emparejadas con '
                    'YouTube; elige a mano las demás',
        ),
      );
    };
    unawaited(c.autoMatchSpotify());
  }

  /// Loads followed artists and looks for news (at most every ~12 h).
  void _startFollow() {
    final follow = ref.read(followServiceProvider);
    // DJ hook: a soft boost towards tracks by followed artists.
    final controller = ref.read(controllerProvider);
    controller.followedArtistKeys = () => follow.followedArtistKeys;
    controller.artistNavigator = (name) async {
      if (_miniWindow) await _setMiniWindow(false);
      if (!mounted) return;
      await _navigate(1);
      if (mounted) await controller.openArtistProfile(name);
    };
    unawaited(
      follow
          .load()
          .then((_) => follow.refreshIfDue())
          .catchError((Object _) {}),
    );
  }

  Future<void> _openEntry(SearchEntry entry) async {
    await _navigate(1);
    if (mounted) ref.read(controllerProvider).openSearchEntry(entry);
  }

  // aurora://jam/CODE: Windows arguments (launch or second instance) or
  // Android intent (aurora/link channel).
  void _listenForJamLinks() {
    void open(String raw) {
      final link = RegExp(r'aurora://[^\s"]+').firstMatch(raw)?.group(0);
      if (link == null) return;
      if (jamCodeFromLaunchArgument(link) != null) {
        unawaited(_joinJamLink(link));
      } else {
        // `aurora://auth-callback?...` for the Discord OAuth flow.
        CloudAuthLinks.handle(link);
      }
    }

    if (WindowControls.traySupported) {
      WindowControls.onArguments = open;
      WindowControls.launchArguments.forEach(open);
    } else if (Platform.isAndroid) {
      const channel = MethodChannel('aurora/link');
      channel.setMethodCallHandler((call) async {
        if (call.method == 'link') open(call.arguments as String);
      });
      channel.invokeMethod<String>('initial').then((v) {
        if (v != null) open(v);
      }, onError: (_) {});
    }
  }

  Future<void> _joinJamLink(String link) async {
    await _navigate(9);
    await _ensureJam().joinFromLink(link, 'Invitado');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisualization();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncVisualization();
    _memory.didChangeAppLifecycleState(state);
  }

  void _eqSheetChanged() {
    if (mounted) _syncVisualization();
  }

  void _syncVisualization() {
    final c = ref.read(controllerProvider);
    final enabled =
        c.audio.supportsVisualization &&
        _playerOpen &&
        _foreground &&
        c.audio.isPlaying &&
        !c.reducedMotion &&
        !MediaQuery.disableAnimationsOf(context);
    if (enabled != _analysisEnabled) {
      _analysisEnabled = enabled;
      _audio.setVisualizationEnabled(enabled);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listenClaim.dispose();
    _panels
      ..removeListener(_panelsChanged)
      ..dispose();
    _spotifyMatchController?.onSpotifyMatchFinished = null;
    _desktop.dispose();
    _duvet.dispose();
    _memory.dispose();
    _remote.dispose();
    _voice.dispose();
    _syncOwner.lyricsAutoSync = null;
    _syncOwner.onTrackSaved = null;
    _lyricsSyncService.dispose();
    WindowControls.onArguments = null;
    _jam?.removeListener(_jamChanged);
    _jam?.dispose();
    _friendsChat.dispose();
    _spotifyAdderCache?.dispose();
    equalizerSheetsOpen.removeListener(_eqSheetChanged);
    if (_analysisEnabled) _audio.setVisualizationEnabled(false);
    _updates.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _jamChanged() {
    if (mounted) setState(() {});
  }

  void _jamCreated(JamController controller) {
    if (identical(_jam, controller)) return;
    _jam?.removeListener(_jamChanged);
    _jam = controller;
    _jam?.addListener(_jamChanged);
    _jamChanged();
  }

  Future<void> _navigate(int value, {bool recordBack = true}) async {
    if (_navigationPending) return;
    _navigationPending = true;
    try {
      if (!mounted) return;
      if (value != 0 && value != 8) {
        ref.read(controllerProvider).cancelRecommendationDiscovery();
      }
      setState(() {
        if (value == 0 && recordBack) {
          _history.clear();
        } else if (value != _section && recordBack) {
          _history.record(_section);
        }
        _section = value;
        if (value == 9) _jamVisited = true;
        if (value == 11) _videosVisited = true;
        _playlist = null;
        _likesSelected = false;
      });
      _syncVisualization();
    } finally {
      _navigationPending = false;
    }
  }

  bool _handleBack(AppController c) {
    // «Back» in an open chat returns to the list without leaving Friends.
    if (_section == 14 && _friendsChat.value != null) {
      _friendsChat.value = null;
      return true;
    }
    if (_section == 1 && c.searchDetail != null) {
      c.openSearchEntry(null);
      return true;
    }
    if (_playlist != null || _likesSelected) {
      setState(() {
        _playlist = null;
        _likesSelected = false;
      });
      return true;
    }
    final previous = _history.goBack(_section);
    if (previous != null) {
      _navigate(previous, recordBack: false);
      return true;
    }
    if (_section != 0) {
      _navigate(0);
      return true;
    }
    return false;
  }

  final _mute = MuteMemory();

  // With Jam active the controller decides (host alternates, guest with
  // permission routes to the host); without permission it shows its message
  // instead of silence.
  Future<void> _togglePlay(AppController c) async {
    final jam = _jam;
    if (!c.jamPlaybackActive || jam == null) {
      c.togglePlayback();
      return;
    }
    await jam.togglePlayback();
    final message = jam.error;
    if (message != null && mounted) {
      showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(message));
    }
  }

  void _runShortcut(AppController c, ShortcutId id) => runShellShortcut(
    context,
    c,
    id,
    togglePlay: () => _togglePlay(c),
    navigate: _navigate,
    searchFocus: _searchFocus,
    mute: _mute,
    toggleSidebar: () => _panels.toggle(PanelSide.left),
    toggleAside: () => _panels.toggle(PanelSide.right),
  );

  Future<void> _openLibrary({
    MusicPlaylist? playlist,
    bool likes = false,
  }) async {
    await _navigate(2);
    if (!mounted || _section != 2) return;
    setState(() {
      _playlist = playlist;
      _likesSelected = likes;
    });
  }

  void _submitSearch(AppController c, String query) {
    final value = query.trim();
    if (value.isEmpty) return;
    c.search(value);
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(controllerProvider);
    ref.listen(
      controllerProvider.select((c) => (c.reducedMotion, c.audio.isPlaying)),
      (_, _) => _syncVisualization(),
    );
    final shell = TrackActionsScope(
      jam: _jam,
      ensureJam: _ensureJam,
      addToPlaylist: (track) => _addToPlaylist(c, track),
      child: ShortcutHost(
        service: ref.watch(shortcutServiceProvider),
        onAction: (id) => _runShortcut(c, id),
        extraBindings: {
          const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
              _togglePlay(c),
          const SingleActivator(LogicalKeyboardKey.mediaTrackNext): c.next,
          const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious):
              c.previous,
        },
        child: Focus(
          autofocus: true,
          child: ShellFrame(
            controller: c,
            panels: _panels,
            updates: _updates,
            scopeBuilder:
                (chrome, {required rail, required wide, required desktop}) =>
                    ShellScope(
                      controller: c,
                      section: _section,
                      rail: rail,
                      wide: wide,
                      desktop: desktop,
                      jam: _jam,
                      jamOn:
                          _jam?.service.connected == true ||
                          _jam?.service.reconnecting == true,
                      friendsBadge: _friendsBadge,
                      playlist: _playlist,
                      likesSelected: _likesSelected,
                      spotifySearch: _spotifySearch,
                      settingsTabLabel: shellSettingsTabs[_settingsTab],
                      shortcuts: ref.watch(shortcutServiceProvider),
                      searchController: _search,
                      searchFocus: _searchFocus,
                      onNavigate: _navigate,
                      onBack: () => _handleBack(c),
                      onForward: () {
                        final next = _history.goForward(_section);
                        if (next != null) _navigate(next, recordBack: false);
                      },
                      canGoBack: _history.canGoBack || _section != 0,
                      canGoForward: _history.canGoForward,
                      onProfile: (ctx) => _showProfileMenu(ctx, c),
                      onSearch: (q) {
                        _spotifySearch = false;
                        _navigate(1);
                        _submitSearch(c, q);
                      },
                      onSearchChanged: (_) => setState(() {}),
                      onStartJam: _startJam,
                      onOpenJamPanel: _openJamPanel,
                      onCreatePlaylist: () => _createPlaylist(c),
                      onOpenLibrary: (playlist) =>
                          _openLibrary(playlist: playlist),
                      miniPlayer: (placement) =>
                          _miniPlayer(c, rail, placement),
                      sidebarCollapsed: _panels.sidebarCollapsed,
                      onToggleAside: () => _panels.toggle(PanelSide.right),
                    ),
            contentBuilder: (context, chrome, scope) {
              _chrome = chrome;
              _scope = scope;
              return _content(c);
            },
            miniPlayerBuilder: (rail, placement) =>
                _miniPlayer(c, rail, placement),
          ),
        ),
      ),
    );
    final guarded = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!_handleBack(c)) SystemNavigator.pop();
      },
      child: shell,
    );
    // Mini mode and Artist mode replace the whole shell (which keeps its
    // state, including the section) while active. Section 6 (lyrics mode) must
    // stay OUTSIDE any theme chrome: do not move this hook inside `ShellChrome`
    // or its pieces.
    return ShellNav(
      section: _section,
      navigate: _navigate,
      child: _miniWindow
          ? MiniWindowView(
              controller: c,
              jam: _jam,
              onTogglePlay: () => _togglePlay(c),
              onExit: () => unawaited(_setMiniWindow(false)),
            )
          : _section == 6
          ? Scaffold(
              body: ArtistModePage(
                controller: c,
                jam: _jam,
                onTogglePlay: () => _togglePlay(c),
                onClose: () {
                  if (!_handleBack(c)) _navigate(0);
                },
              ),
            )
          : guarded,
    );
  }

  Widget _content(AppController c) => ShellPageHost(
    controller: c,
    chrome: _chrome,
    scope: _scope,
    section: _section,
    jam: _jam,
    jamVisited: _jamVisited,
    videosVisited: _videosVisited,
    ensureJam: _ensureJam,
    onJamCreated: _jamCreated,
    friendsChat: _friendsChat,
    follow: ref.read(followServiceProvider),
    suggestions: ref.read(homeRecommendationsProvider),
    search: _search,
    searchFocus: _searchFocus,
    spotifySearch: _spotifySearch,
    adder: _spotifyAdder,
    playlist: _playlist,
    likesSelected: _likesSelected,
    settingsPage: _settings(c),
    actions: ShellPageActions(
      navigate: _navigate,
      back: () => _handleBack(c),
      openProfile: () => _openSettings(3, 'Perfil'),
      submitSearch: (query) => _submitSearch(c, query),
      openEntry: _openEntry,
      createPlaylist: () => _createPlaylist(c),
      importPlaylist: () => _importPlaylist(c),
      importSpotify: () => _importSpotify(c),
      matchSpotify: (track) => _matchSpotify(c, track),
      askText: _askText,
      confirm: _confirm,
      openLikes: () => setState(() {
        _section = 2;
        _likesSelected = true;
        _playlist = null;
      }),
      openPlaylist: (playlist) => setState(() {
        _section = 2;
        _playlist = playlist;
        _likesSelected = false;
      }),
      clearSelection: () => setState(() {
        _playlist = null;
        _likesSelected = false;
      }),
      selectLikes: () => setState(() {
        _likesSelected = true;
        _playlist = null;
      }),
      selectPlaylist: (playlist) => setState(() {
        _likesSelected = false;
        _playlist = playlist;
      }),
      setSpotifySearch: (value) => setState(() => _spotifySearch = value),
      searchChanged: () => setState(() {}),
      joinJam: (code) => _joinJamLink('aurora://jam/$code'),
    ),
  );

  int _settingsTab = 0;

  /// Collapsed/expanded state of each Settings section by title; kept here so
  /// it is remembered after leaving and returning to Settings.
  final _settingsExpanded = <String, bool>{};
  int _settingsOpenSerial = 0;

  /// Opens Settings. [tab] null keeps the category it was on; with [section]
  /// that section arrives expanded.
  void _openSettings(int? tab, [String? section]) {
    if (tab != null) {
      setState(() {
        _settingsTab = tab;
        if (section != null) _settingsExpanded[section] = true;
        _settingsOpenSerial++;
      });
    }
    _navigate(7);
  }

  void _showProfileMenu(BuildContext anchor, AppController c) {
    final account = c.accounts?.profile;
    showProfileMenu(
      anchor,
      name:
          account?.username ??
          (c.profileName.isEmpty ? 'Invitado' : c.profileName),
      status: account != null ? 'Sesión iniciada' : 'Sin sesión',
      avatar: c.profileAvatar,
      onSelected: (e) => _openSettings(e.tab, e.section),
    );
  }

  Widget _settings(AppController c) => ShellSettingsPage(
    data: SettingsPageData(
      controller: c,
      updates: _updates,
      voice: _voice,
      remote: _remote,
      desktop: _desktop,
      duvet: _duvet,
      shortcuts: ref.read(shortcutServiceProvider),
      miniWindow: _miniWindow,
      onSetMiniWindow: (on) => unawaited(_setMiniWindow(on)),
      onManageDownloads: () => _navigate(3),
      onSearch: () => _navigate(1),
      selectedTab: _settingsTab,
      onSelectTab: (i) => setState(() => _settingsTab = i),
      expanded: _settingsExpanded,
      openSerial: _settingsOpenSerial,
      confirm: _confirm,
    ),
  );

  /// Mini player / transport bar (see `mini_player_host.dart`).
  Widget _miniPlayer(
    AppController c,
    bool rail,
    MiniPlayerPlacement placement,
  ) => buildShellMiniPlayer(
    controller: c,
    section: _section,
    rail: rail,
    placement: placement,
    jam: _jam,
    mute: _mute,
    onOpenPlayer: () => _navigate(4),
    onTogglePlay: () => _togglePlay(c),
    onOpenQueue: () => _navigate(5),
    onOpenLyrics: () => _navigate(6),
    onOpenJam: () => _navigate(9),
    onOpenMini: WindowControls.supported
        ? () => unawaited(_setMiniWindow(true))
        : null,
    suppressFor: shellChromeFor(themeKindOf(context)).miniPlayerSuppressor,
  );

  Future<void> _createPlaylist(AppController c) =>
      createPlaylistFlow(context, c);

  Future<void> _addToPlaylist(AppController c, Track t) =>
      addToPlaylistFlow(context, c, t);

  Future<void> _importPlaylist(AppController c) =>
      importPlaylistFlow(context, c);

  Future<void> _importSpotify(AppController c) => importSpotifyFlow(context, c);

  Future<void> _matchSpotify(AppController c, Track track) =>
      matchSpotifyFlow(context, c, track);

  Future<String?> _askText(String title, String label, {String initial = ''}) =>
      askText(context, title, label, initial: initial);

  Future<bool> _confirm(
    String title,
    String message, {
    String confirmLabel = 'Confirmar',
  }) => confirmDialog(context, title, message, confirmLabel: confirmLabel);
}
