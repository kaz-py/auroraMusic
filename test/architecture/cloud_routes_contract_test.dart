import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Client paths and Worker routes are tested on each side with fakes, so a
/// mismatch between them (e.g. a `/v1` prefix on only one side) passes both
/// suites. This test reads both sources and checks every client path exists
/// on the Worker.
void main() {
  test('every cloud path the client calls is served by the Worker', () {
    final workerRoutes = _workerRoutes();
    expect(workerRoutes, isNotEmpty, reason: 'no Worker routes found');

    final clientPaths = _clientPaths();
    expect(clientPaths, isNotEmpty, reason: 'no client paths found');

    final missing = [
      for (final path in clientPaths)
        if (!workerRoutes.any((route) => _matches(route, path))) path,
    ];
    expect(missing, isEmpty, reason: 'paths without a Worker route');
  });
}

final _routeLiteral = RegExp(
  r'''(?:path|[A-Z_]*PATH|[A-Z_]*PREFIX)\s*[:=]\s*"(/[^"]*)"''',
);

/// Route patterns declared in `cloud/src`, with `:param` segments.
Set<String> _workerRoutes() {
  final routes = <String>{};
  var authPrefix = '';
  for (final file in _sources('cloud/src', '.ts')) {
    final text = file.readAsStringSync();
    for (final match in _routeLiteral.allMatches(text)) {
      final value = match.group(1)!;
      if (match.group(0)!.contains('PREFIX')) {
        authPrefix = value;
      } else {
        routes.add(value);
      }
    }
  }
  // Auth routes are dispatched under a prefix (`/v1/auth/<action>`).
  if (authPrefix.isNotEmpty) routes.add('$authPrefix/:action');
  return routes;
}

final _clientLiteral = RegExp(
  r"""['"](/(?:v1/)?(?:auth|sync|friends|messages|presence|jam/rooms|me|users)[^'"]*)['"]""",
);

/// Paths the cloud client code requests, with interpolations as wildcards.
Set<String> _clientPaths() {
  final paths = <String>{};
  for (final dir in [
    'lib/features/account',
    'lib/features/friends',
    'lib/features/jam/data',
    'lib/features/online',
    'lib/core',
  ]) {
    for (final file in _sources(dir, '.dart')) {
      for (final match in _clientLiteral.allMatches(file.readAsStringSync())) {
        paths.add(match.group(1)!.split('?').first);
      }
    }
  }
  return paths;
}

bool _matches(String route, String path) {
  final routeParts = route.split('/').where((s) => s.isNotEmpty).toList();
  final pathParts = path.split('/').where((s) => s.isNotEmpty).toList();
  if (routeParts.length != pathParts.length) return false;
  for (var i = 0; i < routeParts.length; i++) {
    final expected = routeParts[i];
    final actual = pathParts[i];
    if (expected.startsWith(':') || actual.startsWith(r'$')) continue;
    if (expected != actual) return false;
  }
  return true;
}

Iterable<File> _sources(String dir, String extension) sync* {
  final root = Directory(dir);
  if (!root.existsSync()) return;
  for (final entity in root.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith(extension)) yield entity;
  }
}
