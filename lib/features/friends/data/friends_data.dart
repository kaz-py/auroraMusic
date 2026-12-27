import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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
  Future<List<Map<String, dynamic>>> listRequests({bool friendsOnly = false});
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
    String? beforeId,
    String? peer,
  });
  Future<void> markSeen(List<String> ids);
  Future<int> countUnseen();
}

/// The Worker rejects shorter user searches.
const minSearchLength = 3;

/// Worker-backed [FriendsData].
///
class CloudFriendsData implements FriendsData {
  CloudFriendsData(this.api) : _uid = api.auth.identity?.id ?? '';
  final CloudApi api;
  final String _uid;
  final _profiles = <String, Map<String, dynamic>>{};
  final _seen = <String, int>{};
  final _expires = <String, int>{};
  final _unseen = <String>{};
  String get _seenKey => 'friends.seen.$_uid';

  Future<void> _restoreSeen() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final saved = prefs.getString(_seenKey);
    if (saved != null) {
      final values = jsonDecode(saved) as Map;
      for (final entry in values.entries) {
        if (entry.value is int && entry.value > now)
          _seen[entry.key as String] = entry.value as int;
      }
    }
    _seen.removeWhere((_, expiry) => expiry <= now);
    if (saved != null && jsonEncode(_seen) != saved)
      await prefs.setString(_seenKey, jsonEncode(_seen));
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
  Future<List<Map<String, dynamic>>> listRequests({
    bool friendsOnly = false,
  }) async {
    final friends = await _friends();
    final pending = friendsOnly
        ? const <Map<String, dynamic>>[]
        : await _pending();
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

  Future<List<Map<String, dynamic>>> _friends() async {
    final json = await api.getJson('/friends');
    final friends = (json['friends'] as List?)?.whereType<Map>() ?? const [];
    return [
      for (final friend in friends)
        if (friend['id'] is String) _cacheProfile(friend),
    ];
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
    String? beforeId,
    String? peer,
  }) async {
    await _restoreSeen();
    return _messagesFor(peer, limit.clamp(1, 50), before, beforeId);
  }

  Future<List<Map<String, dynamic>>> _messagesFor(
    String? peer,
    int limit,
    DateTime? before,
    String? beforeId,
  ) async {
    final json = await api.getJson(
      peer == null ? '/messages' : '/messages/$peer',
      query: {
        'limit': '$limit',
        if (beforeId != null) 'beforeId': beforeId,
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
    final expiry = message['expires_at'];
    if (expiry is int) _expires[id] = expiry;
    if (message['from_id'] != _uid && !_seen.containsKey(id)) _unseen.add(id);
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
      'seen': _seen.containsKey(id) || message['from_id'] == _uid,
    };
  }

  @override
  Future<void> markSeen(List<String> ids) async {
    for (final id in ids) {
      if (_expires[id] case final int expiry) _seen[id] = expiry;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_seenKey, jsonEncode(_seen));
    _unseen.removeAll(ids);
  }

  @override
  Future<int> countUnseen() async => _unseen.length;

  static String _iso(int millis) => DateTime.fromMillisecondsSinceEpoch(
    millis,
    isUtc: true,
  ).toIso8601String();
}
