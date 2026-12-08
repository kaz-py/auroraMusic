import 'package:aurora_music/app/app_context.dart';

/// Persists the play queue, its index and the resume position.
class SessionStore {
  SessionStore(this.ctx);

  final AppContext ctx;

  Future<void> saveQueue() async {
    final state = ctx.state;
    if (state.jamPlaybackActive) return;
    await ctx.preferences.setStringList(
      'queue',
      state.queue.map((t) => t.id).toList(),
    );
    await ctx.preferences.setInt('queueIndex', state.queueIndex);
    await ctx.preferences.setInt(
      'position',
      (state.loadedTrackId == null ? state.resumePosition : ctx.audio.position)
          .inMilliseconds,
    );
  }

  Future<void> persistSession() => saveQueue();
}
