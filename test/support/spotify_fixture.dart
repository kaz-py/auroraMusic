import 'dart:async';
import 'dart:convert';

import 'package:aurora_music/features/account/data/cloud_http.dart';
import 'package:aurora_music/features/sources/data/spotify_session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const clientId = '0123456789abcdef0123456789abcdef';
const trackUri = 'spotify:track:0000000000000000000001';
const albumUri = 'spotify:album:0000000000000000000002';
const artistUri = 'spotify:artist:0000000000000000000003';
const playlistUri = 'spotify:playlist:0000000000000000000004';

Map<String, dynamic> trackData({
  String uri = trackUri,
  String name = 'Offline song',
}) => {
  'uri': uri,
  'name': name,
  'artists': [
    {'uri': artistUri, 'name': 'Offline artist'},
  ],
  'album': <String, dynamic>{'uri': albumUri, 'name': 'Offline album'},
  'duration_ms': 123000,
};

Map<String, dynamic> searchData({List<Object?>? items, bool more = false}) => {
  'tracks': {
    'total': more ? 2 : 1,
    'items': items ?? [trackData()],
    'next': more ? 'https://api.spotify.com/v1/search?offset=1' : null,
  },
};

CloudHttpResponse response(
  Object? data, {
  int status = 200,
  Map<String, String> headers = const {},
}) => CloudHttpResponse(
  status,
  data == null ? '' : jsonEncode(data),
  headers: headers,
);

typedef SpotifyCall = ({
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
});

class OfflineSpotify extends CloudHttpTransport {
  OfflineSpotify({bool linked = true}) {
    FlutterSecureStorage.setMockInitialValues({
      if (linked)
        'spotify.oauth': jsonEncode({
          'client_id': clientId,
          'refresh_token': 'saved',
        }),
    });
  }

  late final session = SpotifySession(http: this);
  final calls = <SpotifyCall>[];
  final tokens = <Map<String, String>>[];
  FutureOr<CloudHttpResponse> Function(SpotifyCall)? onQuery;
  FutureOr<CloudHttpResponse> Function(Map<String, String>)? onToken;

  @override
  Future<CloudHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    expect(url.scheme, 'https');
    if (url.host == 'accounts.spotify.com') {
      expect(url.path, '/api/token');
      expect(method, 'POST');
      expect(headers['Content-Type'], 'application/x-www-form-urlencoded');
      final fields = Uri.splitQueryString(body!);
      expect(fields.containsKey('client_secret'), isFalse);
      tokens.add(fields);
      return onToken?.call(fields) ??
          response({
            'expires_in': 3600,
            'access_token': 'access-${tokens.length}',
            'refresh_token': 'rotated-${tokens.length}',
          });
    }
    expect(url.host, 'api.spotify.com');
    expect(headers['Authorization'], startsWith('Bearer access-'));
    final call = (method: method, uri: url, headers: headers, body: body);
    calls.add(call);
    return onQuery?.call(call) ?? response(searchData());
  }
}
