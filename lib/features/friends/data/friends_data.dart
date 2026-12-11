import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'package:aurora_music/features/account/data/cloud_api.dart';

/// Data layer for Friends (raw rows). The real implementation talks to the
/// Aurora Worker; tests use a fake.
abstract class FriendsData {
  Future<List<Map<String, dynamic>>> searchProfiles(
    String prefix, {
    required String excludeId,
    int limit = 20,
  });
  Future<List<Map<String, dynamic>>> profilesByIds(List<String> ids);
  Future<List<Map<String, dynamic>>> listRequests();
  Future<void> insertRequest(String toId, {String? username});
  Future<void> setRequestStatus(String id, String status);
  Future<void> deleteRequest(String id);
  Future<void> removeFriend(String userId);
  Future<void> insertShare(
    String toId,
    String kind,
    Map<String, Object?> payload,
    String? note,
  );

  /// Sends in both directions, newest first. With [peer], only that thread.
  Future<List<Map<String, dynamic>>> listShares({
    required int limit,
    DateTime? before,
    String? peer,
  });
  Future<void> markSeen(List<String> ids);
  Future<int> countUnseen();

  /// Watches new friend requests with a slow foreground poll. Messages are not
  /// polled (a conversation is fetched when opened). Returns the cancel handle.
  Future<Future<void> Function()> subscribe({
    required void Function(String event, Map<String, dynamic> row) onRequest,
    required void Function(Map<String, dynamic> row) onShare,
  });
}

/// The Worker rejects shorter user searches.
const minSearchLength = 3;

/// Worker-backed [FriendsData].
///
/// Pending requests use `GET /friends/requests`. Messages are fetched per
/// friend on demand (never polled), and "seen" is kept in memory as the Worker
/// does not store it.
class CloudFriendsData implements FriendsData {
  CloudFriendsData(
    this.api, {
    bool Function()? foreground,
    this.pollEvery = const Duration(seconds: 60),
  }) : _foreground = foreground ?? appIsForeground;

  final CloudApi api;
  final Duration pollEvery;
  final bool Function() _foreground;
  final _profiles = <String, Map<String, dynamic>>{};
  final _seen = <String>{};
  final _unseen = <String>{};
  final _cached = <Map<String, dynamic>>[];
  Timer? _timer;
  bool _polling = false;
  Set<String> _pendingIds = const {};
  void Function(String event, Map<String, dynamic> row)? _onRequest;

  String get _uid => api.auth.identity?.id ?? '';

  void setForeground(bool value) {
    if (!value) {
      _timer?.cancel();
      _timer = null;
    } else {
      _ensureTimer();
    }
  }

  void _ensureTimer() {
    if (_timer != null) return;
    // The timer may keep ticking in the background; _poll() skips network
    // calls there, and resumes on its own when the app returns to the front.
    _timer = Timer.periodic(pollEvery, (_) {
      if (_foreground()) unawaited(_poll());
    });
  }

  @override
  Future<List<Map<String, dynamic>>> searchProfiles(
    String prefix, {
    required String excludeId,
    int limit = 20,
  }) async {
    // The Worker only accepts lowercase names of at least three characters.
    final query = prefix.trim().toLowerCase();
    if (query.length < minSearchLength) return const [];
    final json = await api.getJson('/users/search', query: {'q': query});
    final users = (json['users'] as List?)?.whereType<Map>() ?? const [];
    return [
      for (final user in users)
        if (user['id'] is String && user['id'] != excludeId)
          _cacheProfile(user),
    ].take(limit).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> profilesByIds(List<String> ids) async => [
    for (final id in ids)
      if (_profiles[id] != null) _profiles[id]!,
  ];

  @override
  Future<List<Map<String, dynamic>>> listRequests() async {
    final friends = await _friends(force: true);
    final pending = await _pending();
    return [
      for (final friend in friends)
        {
          'id': 'friend:${friend['id']}',
          'from_id': _uid,
          'to_id': friend['id'],
          'status': 'accepted',
          'created_at': _iso(0),
        },
      ...pending,
    ];
  }

  Future<List<Map<String, dynamic>>> _friends({bool force = false}) async {
    if (!force && _cached.isNotEmpty) return _cached;
    final json = await api.getJson('/friends');
    final friends = (json['friends'] as List?)?.whereType<Map>() ?? const [];
    _cached
      ..clear()
      ..addAll([
        for (final friend in friends)
          if (friend['id'] is String)
            _cacheProfile({
              'user_id': friend['id'],
              'username': friend['username'],
              'avatar_url': friend['avatar_url'],
            }),
      ]);
    return _cached;
  }

  Future<List<Map<String, dynamic>>> _pending() async {
    final json = await api.getJson('/friends/requests');
    final requests = (json['requests'] as List?)?.whereType<Map>() ?? const [];
    final rows = <Map<String, dynamic>>[];
    for (final request in requests) {
      if (request['id'] is! String) continue;
      final other = request['other_id'];
      if (other is String) {
        _cacheProfile({
          'user_id': other,
          'username': request['other_username'],
          'avatar_url': request['other_avatar_url'],
        });
      }
      rows.add({
        'id': request['id'],
        'from_id': request['from_id'],
        'to_id': request['to_id'],
        'status': request['status'],
        'created_at': _iso(
          request['created_at'] is num
              ? (request['created_at'] as num).toInt()
              : 0,
        ),
      });
    }
    _pendingIds = {for (final row in rows) row['id'] as String};
    return rows;
  }

  Map<String, dynamic> _cacheProfile(Map user) {
    final id = user['user_id'] ?? user['id'];
    final username = user['username'];
    if (id is! String || username is! String) {
      return {'id': id is String ? id : '', 'username': username ?? ''};
    }
    final avatar = user['avatar_url'];
    final row = {
      'id': id,
      'username': username,
      'avatar_path': avatar is String ? avatar : null,
      'avatar_url': avatar is String ? avatar : null,
    };
    _profiles[id] = row;
    return row;
  }

  @override
  Future<void> insertRequest(String toId, {String? username}) async {
    final name = username ?? _profiles[toId]?['username'];
    if (name is! String || name.isEmpty) {
      throw const CloudApiException('user_not_found', 404);
    }
    await api.postJson('/friends/requests', body: {'username': name});
  }

  @override
  Future<void> setRequestStatus(String id, String status) async {
    final action = switch (status) {
      'accepted' => 'accept',
      'declined' => 'decline',
      _ => throw ArgumentError.value(status, 'status'),
    };
    await api.postJson('/friends/requests/$id/$action');
  }

  @override
  Future<void> deleteRequest(String id) =>
      api.deleteJson('/friends/requests/$id');

  @override
  Future<void> removeFriend(String userId) =>
      api.deleteJson('/friends/$userId');

  @override
  Future<void> insertShare(
    String toId,
    String kind,
    Map<String, Object?> payload,
    String? note,
  ) async {
    final body = kind == 'jam'
        ? '${payload['code'] ?? ''}'
        : jsonEncode({
            ...payload,
            if (note != null && note.isNotEmpty) 'note': note,
          });
    await api.postJson('/messages/$toId', body: {'kind': kind, 'body': body});
  }

  @override
  Future<List<Map<String, dynamic>>> listShares({
    required int limit,
    DateTime? before,
    String? peer,
  }) async {
    final capped = limit.clamp(1, 50);
    if (peer != null) {
      return _messagesFor(peer, capped, before);
    }
    final friends = await _friends();
    final all = <Map<String, dynamic>>[];
    for (final friend in friends.take(20)) {
      final id = friend['id'];
      if (id is! String) continue;
      try {
        all.addAll(await _messagesFor(id, capped.clamp(1, 20), before));
      } catch (_) {
        // One broken thread must not hide the others.
      }
    }
    all.sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    return all.take(capped).toList();
  }

  Future<List<Map<String, dynamic>>> _messagesFor(
    String peer,
    int limit,
    DateTime? before,
  ) async {
    final json = await api.getJson(
      '/messages/$peer',
      query: {
        'limit': '$limit',
        if (before != null)
          'before': '${before.toUtc().millisecondsSinceEpoch}',
      },
    );
    final messages = (json['messages'] as List?)?.whereType<Map>() ?? const [];
    return [
      for (final message in messages)
        if (message['id'] is String) _messageRow(message),
    ];
  }

  Map<String, dynamic> _messageRow(Map message) {
    final id = message['id'] as String;
    final kind = message['kind'] is String ? message['kind'] as String : 'text';
    final body = message['body'] is String ? message['body'] as String : '';
    Object? payload;
    String? note;
    if (kind == 'jam') {
      payload = {'code': body};
    } else if (kind == 'text') {
      payload = {'text': body};
    } else {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          final removed = map.remove('note');
          note = removed is String ? removed : null;
          payload = map;
        }
      } catch (_) {
        payload = null;
      }
    }
    if (message['from_id'] != _uid && !_seen.contains(id)) _unseen.add(id);
    return {
      'id': id,
      'from_id': message['from_id'],
      'to_id': message['to_id'],
      'kind': kind,
      'track': payload,
      'note': note,
      'created_at': _iso(
        message['created_at'] is num
            ? (message['created_at'] as num).toInt()
            : 0,
      ),
      'seen': _seen.contains(id) || message['from_id'] == _uid,
    };
  }

  @override
  Future<void> markSeen(List<String> ids) async {
    _seen.addAll(ids);
    _unseen.removeAll(ids);
  }

  @override
  Future<int> countUnseen() async => _unseen.length;

  @override
  Future<Future<void> Function()> subscribe({
    required void Function(String event, Map<String, dynamic> row) onRequest,
    required void Function(Map<String, dynamic> row) onShare,
  }) async {
    _onRequest = onRequest;
    _ensureTimer();
    void cancel() {
      _timer?.cancel();
      _timer = null;
      _polling = false;
      _onRequest = null;
    }

    return () async => cancel();
  }

  Future<void> _poll() async {
    if (_polling || !_foreground()) return;
    _polling = true;
    try {
      await _friends(force: true);
      final before = _pendingIds;
      final pending = await _pending();
      final callback = _onRequest;
      if (callback != null) {
        for (final row in pending) {
          final id = row['id'];
          if (id is String && !before.contains(id)) callback('insert', row);
        }
      }
    } catch (_) {
      // Best effort: the next poll retries.
    } finally {
      _polling = false;
    }
  }

  static String _iso(int millis) => DateTime.fromMillisecondsSinceEpoch(
    millis,
    isUtc: true,
  ).toIso8601String();
}

/// Real app lifecycle state; logic-only callers can inject a fake.
bool appIsForeground() {
  try {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  } catch (_) {
    return true;
  }
}
