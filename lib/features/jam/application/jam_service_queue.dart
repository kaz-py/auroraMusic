import 'dart:async';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_suggestions.dart';

/// Queue mutations produced by guest commands, plus the group suggestion
/// ordering ("A continuación").
extension JamServiceQueue on JamService {
  /// `add`: appends a track (or promotes an existing suggestion to the queue).
  void addToQueue(
    String id,
    JamParticipant participant,
    Map<String, dynamic> data,
  ) {
    if (participant.muted) throw const JamException('muted');
    if (!participant.permissions.add) {
      throw const JamException('permissions');
    }
    final track = JamTrack.fromJson(data['track']);
    final dup = queue.indexWhere(
      (entry) => entry.track.keys.any(track.keys.contains),
    );
    if (dup >= 0) {
      // Adding a suggestion as "Next" moves it to the normal queue.
      final old = queue[dup];
      if (old.status == JamEntryStatus.suggested &&
          old.id != playback?.entryId) {
        queue = [...queue]
          ..[dup] = old.copyWith(
            status: rules.approve && !participant.isStaff
                ? JamEntryStatus.pending
                : JamEntryStatus.queued,
            addedBy: id,
          );
        changed();
      }
      return;
    }
    if (queue.length >= 200) throw const JamException('full');
    if (!participant.isStaff &&
        queue.where((e) => e.addedBy == id).length >= rules.maxPerGuest) {
      throw const JamException('limit');
    }
    queue = [
      ...queue,
      JamQueueEntry(
        id: jamRandomSecret(12),
        track: track,
        addedBy: id,
        status: participant.isStaff
            ? (data['suggested'] == true
                  ? JamEntryStatus.suggested
                  : JamEntryStatus.queued)
            : rules.approve
            ? JamEntryStatus.pending
            : JamEntryStatus.queued,
      ),
    ];
    changed();
  }

  /// `suggest`: publishes this device's "A continuación" suggestions.
  void receiveSuggestions(
    String id,
    JamParticipant participant,
    Map<String, dynamic> data,
  ) {
    final raw = data['items'];
    if (!rules.suggest || participant.muted) {
      throw const JamException('permissions');
    }
    if (raw is! List || raw.length > jamSuggestionsPerPerson) {
      throw const JamException('invalid');
    }
    final last = lastSuggest[id];
    if (last != null && clock().difference(last) < jamSuggestionsInterval) {
      throw const JamException('rate');
    }
    suggestions[id] = raw.map(JamSuggestion.fromJson).toList();
    lastSuggest[id] = clock();
    rebuildSuggested();
    changed();
  }

  /// `vote`: casts a vote on a suggestion (1 up, -1 down, 0 clears it).
  void receiveVote(
    String id,
    JamParticipant participant,
    Map<String, dynamic> data,
  ) {
    if (!rules.votes || participant.muted) {
      throw const JamException('permissions');
    }
    final v = data['v'];
    if (v is! int || v < -1 || v > 1) {
      throw const JamException('Datos de Jam inválidos.');
    }
    _vote(id, jamIdentifier(data['entryId']), v);
  }

  /// `voteskip`: a strict majority of connected participants skips the track.
  void receiveVoteSkip(String id, JamParticipant participant) {
    if (!rules.votes || participant.muted) {
      throw const JamException('permissions');
    }
    skipVotes.add(id);
    final voters = participants.where((p) => p.connected).length;
    if (skipVotes.length * 2 > voters) {
      skipVotes.clear();
      unawaited(onSkip?.call());
    }
    notifyChanged();
  }

  /// `remove`: removes a queue entry (also stops it if it was playing).
  void removeFromQueue(
    String id,
    JamParticipant participant,
    Map<String, dynamic> data,
  ) {
    if (!participant.permissions.remove) {
      throw const JamException('permissions');
    }
    final entryId = jamIdentifier(data['entryId']);
    queue = queue.where((entry) => entry.id != entryId).toList();
    if (playback?.entryId == entryId) {
      playback = JamPlayback(
        sequence: (playback?.sequence ?? 0) + 1,
        serverTimeMs: clock().millisecondsSinceEpoch,
      );
    }
    changed();
  }

  /// `reorder`: moves an entry to another queue index.
  void reorderQueue(
    String id,
    JamParticipant participant,
    Map<String, dynamic> data,
  ) {
    if (!participant.permissions.reorder) {
      throw const JamException('permissions');
    }
    final entryId = jamIdentifier(data['entryId']);
    final target = jamInt(data['to'], max: 199);
    final index = queue.indexWhere((entry) => entry.id == entryId);
    if (index < 0 || target >= queue.length) {
      throw const JamException('invalid');
    }
    final copy = [...queue];
    final entry = copy.removeAt(index);
    copy.insert(target, entry);
    queue = copy;
    changed();
  }

  /// Approval of a pending entry by the host.
  void approve(String entryId, {required bool accept}) {
    requireHost();
    queue = [
      for (final e in queue)
        if (e.id != entryId)
          e
        else if (accept)
          e.copyWith(status: JamEntryStatus.queued),
    ];
    changed();
  }

  void _vote(String id, String entryId, int v) {
    final index = queue.indexWhere((e) => e.id == entryId);
    if (index < 0) throw const JamException('invalid');
    final e = queue[index];
    final up = e.up.where((x) => x != id).toList();
    final down = e.down.where((x) => x != id).toList();
    if (v > 0) up.add(id);
    if (v < 0) down.add(id);
    final copy = [...queue]..[index] = e.copyWith(up: up, down: down);
    queue = _sortedSuggested(copy);
    changed();
  }

  /// Sorted suggestions are ordered by votes (stable) reusing their slots.
  List<JamQueueEntry> _sortedSuggested(List<JamQueueEntry> list) {
    final slots = [
      for (var i = 0; i < list.length; i++)
        if (list[i].status == JamEntryStatus.suggested &&
            list[i].id != playback?.entryId)
          i,
    ];
    final order = [...slots]
      ..sort((a, b) {
        final byScore = list[b].score.compareTo(list[a].score);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    final copy = [...list];
    for (var k = 0; k < slots.length; k++) {
      copy[slots[k]] = list[order[k]];
    }
    return copy;
  }

  /// "A continuación": interleaves (round-robin) each participant's lists,
  /// without duplicates or the same artist twice in a row, honouring per-guest
  /// limits.
  void rebuildSuggested() {
    final playing = playback?.entryId;
    final fixed = [
      for (final e in queue)
        if (e.status != JamEntryStatus.suggested || e.id == playing) e,
    ];
    final old = {
      for (final e in queue)
        if (e.status == JamEntryStatus.suggested && e.id != playing)
          e.track.key: e,
    };
    final seen = <String>{for (final e in fixed) ...e.track.keys};
    final order = [
      for (final p in participants)
        if (suggestions[p.id]?.isNotEmpty == true) p,
    ];
    final pools = {
      for (final p in order) p.id: [...suggestions[p.id]!],
    };
    final out = <JamQueueEntry>[];
    String? lastArtist = fixed.isEmpty
        ? null
        : _artist(fixed.last.track.artist);
    var progress = true;
    while (progress && fixed.length + out.length < 200) {
      progress = false;
      for (final p in order) {
        final pool = pools[p.id]!;
        pool.removeWhere((s) => s.track.keys.any(seen.contains));
        if (pool.isEmpty) continue;
        if (!p.isStaff &&
            [...fixed, ...out].where((e) => e.addedBy == p.id).length >=
                rules.maxPerGuest) {
          pool.clear();
          continue;
        }
        final pick = pool.firstWhere(
          (s) => _artist(s.track.artist) != lastArtist,
          orElse: () => pool.first,
        );
        pool.remove(pick);
        seen.addAll(pick.track.keys);
        final entry =
            old[pick.track.key] ??
            JamQueueEntry(
              id: jamRandomSecret(12),
              track: pick.track,
              addedBy: p.id,
              suggestedFor: p.id,
              status: rules.approve && !p.isStaff
                  ? JamEntryStatus.pending
                  : JamEntryStatus.suggested,
            );
        out.add(entry);
        lastArtist = _artist(entry.track.artist);
        progress = true;
      }
    }
    queue = _sortedSuggested([...fixed, ...out]);
  }
}

String _artist(String artist) => artist.split(',').first.trim().toLowerCase();
