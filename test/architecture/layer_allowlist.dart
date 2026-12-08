/// Real cross-feature presentation dependencies that already exist.
///
/// Each entry must keep pointing at a real violation: the architecture test
/// fails when an entry becomes stale, so this list can only shrink. Add new
/// entries only with a concrete reason.
typedef LayerAllowlistEntry = ({String source, String target, String reason});

const layerAllowlist = <LayerAllowlistEntry>[
  (
    source: 'lib/features/account/presentation/lan_sync_panel.dart',
    target: 'lib/features/jam/presentation/jam_qr_code.dart',
    reason: 'LAN sync panel reuses the Jam QR and scanner widgets',
  ),
  (
    source: 'lib/features/account/presentation/lan_sync_panel.dart',
    target: 'lib/features/jam/presentation/jam_scanner_dialog.dart',
    reason: 'LAN sync panel reuses the Jam QR and scanner widgets',
  ),
  (
    source: 'lib/features/downloads/presentation/downloads_studio_page.dart',
    target: 'lib/features/library/data/local_file_metadata.dart',
    reason: 'downloads page reads local file metadata',
  ),
  (
    source: 'lib/features/downloads/presentation/video_downloads_page.dart',
    target: 'lib/features/sources/data/yt_dlp_source.dart',
    reason: 'downloads page uses the yt-dlp source backend',
  ),
  (
    source: 'lib/features/home/presentation/home_theme.dart',
    target: 'lib/features/import/presentation/spotify_match_dialog.dart',
    reason: 'home page composes the Spotify import dialog',
  ),
  (
    source: 'lib/features/home/presentation/themes/brasa/brasa_home_dj.dart',
    target: 'lib/features/dj/presentation/dj_filters_panel.dart',
    reason: 'home page composes the DJ panels',
  ),
  (
    source: 'lib/features/home/presentation/themes/brasa/brasa_home_page.dart',
    target: 'lib/features/library/presentation/playlist_shelf.dart',
    reason: 'home page composes the playlist shelf',
  ),
  (
    source:
        'lib/features/home/presentation/themes/modern/modern_home_cards.dart',
    target: 'lib/features/dj/presentation/dj_filters_panel.dart',
    reason: 'home page composes the DJ panels',
  ),
  (
    source:
        'lib/features/home/presentation/themes/modern/modern_home_page.dart',
    target: 'lib/features/library/presentation/playlist_shelf.dart',
    reason: 'home page composes the playlist shelf',
  ),
  (
    source: 'lib/features/home/presentation/themes/slush/home_slush.dart',
    target: 'lib/features/dj/presentation/dj_panel.dart',
    reason: 'home page composes the DJ panels',
  ),
  (
    source: 'lib/features/home/presentation/themes/slush/home_slush.dart',
    target: 'lib/features/library/presentation/playlist_shelf.dart',
    reason: 'home page composes the playlist shelf',
  ),
  (
    source: 'lib/features/home/presentation/themes/slush/home_slush.dart',
    target: 'lib/features/shell/presentation/themes/slush/slush_mobile.dart',
    reason: 'home page reuses the shell theme chrome',
  ),
  (
    source: 'lib/features/import/presentation/spotify_browser_panel.dart',
    target: 'lib/features/jam/presentation/jam_widgets.dart',
    reason: 'Spotify browser reuses Jam widgets',
  ),
  (
    source: 'lib/features/import/presentation/spotify_browser_panel.dart',
    target: 'lib/features/jam/presentation/spotify_auto_add.dart',
    reason: 'Spotify browser reuses Jam widgets',
  ),
  (
    source: 'lib/features/jam/presentation/jam_flows.dart',
    target: 'lib/features/friends/presentation/friends_page.dart',
    reason: 'Jam flows open the friends page',
  ),
  (
    source: 'lib/features/jam/presentation/jam_spotify_helpers.dart',
    target: 'lib/features/import/presentation/spotify_match_dialog.dart',
    reason: 'Jam Spotify helper opens the Spotify match dialog',
  ),
  (
    source: 'lib/features/jam/presentation/jam_spotify_helpers.dart',
    target: 'lib/features/sources/data/innertube_source.dart',
    reason: 'Jam Spotify helper resolves streams through the source backend',
  ),
  (
    source: 'lib/features/library/presentation/artist_mode.dart',
    target: 'lib/features/lyrics/presentation/lyrics_skin.dart',
    reason: 'artist mode embeds the lyrics skins',
  ),
  (
    source: 'lib/features/library/presentation/artist_mode_chrome.dart',
    target: 'lib/features/lyrics/presentation/lyrics_skin.dart',
    reason: 'artist mode embeds the lyrics skins',
  ),
  (
    source:
        'lib/features/library/presentation/playlist_views/playlist_photo_menu.dart',
    target: 'lib/features/friends/presentation/friends_page.dart',
    reason: 'playlist menu opens the friends page',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/brasa/player_brasa_mobile.dart',
    target: 'lib/features/shell/presentation/right_panel/brasa_aside.dart',
    reason: 'player reuses shell chrome widgets',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/modern/modern_player_mobile.dart',
    target: 'lib/features/studio/presentation/equalizer_panel.dart',
    reason: 'player embeds the studio equalizer and transport panels',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/modern/modern_player_mobile.dart',
    target: 'lib/features/studio/presentation/studio_transport.dart',
    reason: 'player embeds the studio equalizer and transport panels',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/modern/player_modern.dart',
    target: 'lib/features/studio/presentation/equalizer_panel.dart',
    reason: 'player embeds the studio equalizer and transport panels',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/modern/player_modern.dart',
    target: 'lib/features/studio/presentation/studio_transport.dart',
    reason: 'player embeds the studio equalizer and transport panels',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/slush/slush_player_controls.dart',
    target: 'lib/features/friends/presentation/friends_page.dart',
    reason: 'player exposes friends actions',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/slush/slush_player_controls.dart',
    target: 'lib/features/studio/presentation/studio_transport.dart',
    reason: 'player embeds the studio equalizer and transport panels',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/slush/slush_player_screen.dart',
    target:
        'lib/features/home/presentation/themes/slush/slush_home_widgets.dart',
    reason: 'Slush player reuses the home cover widget',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/slush/slush_player_screen.dart',
    target: 'lib/features/jam/presentation/jam_widgets.dart',
    reason: 'player exposes Jam widgets',
  ),
  (
    source:
        'lib/features/playback/presentation/themes/slush/slush_player_screen.dart',
    target: 'lib/features/shell/presentation/themes/slush/slush_bars.dart',
    reason: 'player reuses shell chrome widgets',
  ),
  (
    source:
        'lib/features/queue/presentation/themes/slush/slush_queue_card.dart',
    target:
        'lib/features/studio/presentation/themes/slush/slush_eq_queue_style.dart',
    reason: 'queue card reuses the Slush equalizer style',
  ),
  (
    source: 'lib/features/search/presentation/search_page.dart',
    target: 'lib/features/import/presentation/spotify_browser_panel.dart',
    reason: 'search page opens the Spotify browser panel',
  ),
  (
    source: 'lib/features/search/presentation/search_page_data.dart',
    target: 'lib/features/jam/presentation/spotify_auto_add.dart',
    reason: 'search page reuses the Jam Spotify auto-add action',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/account/presentation/account_settings.dart',
    reason: 'settings page embeds account panels',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/account/presentation/lan_sync_panel.dart',
    reason: 'settings page embeds account panels',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/account/presentation/profile_page.dart',
    reason: 'settings page embeds account panels',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/account/presentation/profile_settings.dart',
    reason: 'settings page embeds account panels',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/lastfm/presentation/lastfm_settings_panel.dart',
    reason: 'settings page composes the Last.fm settings',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/online/presentation/online_settings.dart',
    reason: 'settings page composes the online settings panel',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/remote/presentation/remote_control_settings.dart',
    reason: 'settings page composes the remote control settings',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/updater/presentation/update_ui.dart',
    reason: 'settings page composes the update UI',
  ),
  (
    source: 'lib/features/settings/presentation/settings_account_sections.dart',
    target: 'lib/features/voice/presentation/voice_settings.dart',
    reason: 'settings page composes the voice settings',
  ),
  (
    source: 'lib/features/settings/presentation/settings_library_sections.dart',
    target:
        'lib/features/library/presentation/playlist_views/playlist_view_mode_tile.dart',
    reason: 'settings page composes the playlist view controls',
  ),
  (
    source:
        'lib/features/settings/presentation/settings_playback_sections.dart',
    target: 'lib/features/studio/presentation/equalizer_panel.dart',
    reason: 'settings page composes the equalizer panel',
  ),
  (
    source: 'lib/features/studio/presentation/session_aside.dart',
    target: 'lib/features/jam/presentation/jam_add_sheet.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source: 'lib/features/studio/presentation/session_aside.dart',
    target: 'lib/features/jam/presentation/jam_flows.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source: 'lib/features/studio/presentation/session_aside.dart',
    target: 'lib/features/jam/presentation/jam_qr_code.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source: 'lib/features/studio/presentation/session_aside.dart',
    target: 'lib/features/jam/presentation/jam_widgets.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source: 'lib/features/studio/presentation/studio_navigation.dart',
    target: 'lib/features/shell/presentation/bars_atelier.dart',
    reason: 'studio navigation reuses the shell bars',
  ),
  (
    source: 'lib/features/studio/presentation/studio_navigation.dart',
    target: 'lib/features/shell/presentation/bars_brasa.dart',
    reason: 'studio navigation reuses the shell bars',
  ),
  (
    source: 'lib/features/studio/presentation/studio_navigation.dart',
    target: 'lib/features/shell/presentation/bars_modern.dart',
    reason: 'studio navigation reuses the shell bars',
  ),
  (
    source: 'lib/features/studio/presentation/studio_navigation.dart',
    target: 'lib/features/shell/presentation/bars_slush_sidebar.dart',
    reason: 'studio navigation reuses the shell bars',
  ),
  (
    source: 'lib/features/studio/presentation/studio_navigation.dart',
    target: 'lib/features/shell/presentation/bars_slush_title_bar.dart',
    reason: 'studio navigation reuses the shell bars',
  ),
  (
    source: 'lib/features/studio/presentation/studio_transport.dart',
    target: 'lib/features/friends/presentation/friends_page.dart',
    reason: 'studio transport opens the friends page',
  ),
  (
    source: 'lib/features/studio/presentation/studio_transport.dart',
    target: 'lib/features/jam/presentation/jam_session_panel.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source: 'lib/features/studio/presentation/studio_transport.dart',
    target: 'lib/features/jam/presentation/jam_widgets.dart',
    reason: 'studio session and transport embed Jam controls',
  ),
  (
    source:
        'lib/features/studio/presentation/themes/slush/slush_eq_queue_screen.dart',
    target:
        'lib/features/queue/presentation/themes/slush/slush_queue_card.dart',
    reason: 'Slush equalizer screen embeds the queue card',
  ),
];
