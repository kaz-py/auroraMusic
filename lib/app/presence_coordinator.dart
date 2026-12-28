import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/discord/application/discord_presence.dart';
import 'package:aurora_music/features/dj/application/reco_memory.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/library_store.dart';

/// Discord Rich Presence and the Jam hooks that feed it.
class PresenceCoordinator {
  PresenceCoordinator(this.ctx, this.library);

  final AppContext ctx;
  final LibraryStore library;

  AppState get state => ctx.state;

  bool get discordPresence => ctx.discord.enabled;

  void setDiscordPresence(bool value) {
    ctx.discord.enabled = value;
    unawaited(ctx.preferences.setBool('discordPresence', value));
    updateDiscord();
  }

  /// What is really playing: the Jam track or the personal queue one.
  Track? get nowTrack =>
      state.jamPlaybackActive ? state.jamNowPlaying : libraryCurrentTrack;

  Track? get libraryCurrentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  /// Jam listeners and session, only for Discord presence.
  void setJamParty(String? sessionId, int size) {
    state.jamSessionId = sessionId;
    state.jamPartySize = size;
    updateDiscord();
  }

  void updateDiscord() {
    if (!discordAvailable) return;
    final loaded = libraryCurrentTrack;
    final jam = state.jamPlaybackActive;
    ctx.discord.update(
      jam
          ? state.jamNowPlaying
          : loaded != null && state.loadedTrackId == loaded.id
          ? loaded
          : null,
      playing: ctx.audio.isPlaying,
      position: ctx.audio.position,
      jam: jam,
      partySize: jam ? state.jamPartySize : 0,
      partyId: state.jamSessionId,
    );
  }

  void setJamNowPlaying(Track? track) {
    if (state.jamNowPlaying?.id == track?.id) return;
    state.jamNowPlaying = track;
    updateDiscord();
    ctx.notify();
  }

  /// History/profile for what plays in the Jam; without touching the personal
  /// queue.
  Future<void> noteJamPlay(Track track) async {
    await library.remember(track);
    await ctx.database.recordPlay(track.id);
    state.recentTracks = [
      track,
      ...state.recentTracks.where((item) => item.id != track.id),
    ].take(100).toList();
    await RecsMemory.shared.record([track], DateTime.now());
    ctx.notify();
  }
}
