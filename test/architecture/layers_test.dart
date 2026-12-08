import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'layer_allowlist.dart';

/// Directives that pull another library into a file.
final _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

const _featuresRoot = 'lib/features';
const _packagePrefix = 'package:aurora_music/';

void main() {
  test('feature layers respect the dependency rules', () {
    final violations = <_Violation>[];
    final features = Directory(_featuresRoot);
    if (!features.existsSync()) {
      fail('Missing $_featuresRoot');
    }
    for (final entity in features.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = _normalize(entity.path);
      final location = _layerOf(source);
      if (location == null) continue;
      final content = entity.readAsStringSync();
      for (final match in _directive.allMatches(content)) {
        final uri = match.group(1)!;
        final violation = _check(source, location, uri);
        if (violation != null) violations.add(violation);
      }
    }

    final allow = _buildAllowlist();
    final unexpected = violations.where((v) => !allow.containsKey(v.key));
    final stale = allow.keys.where(
      (key) => !violations.any((v) => v.key == key),
    );

    final messages = <String>[
      for (final violation in unexpected)
        '${violation.describe()} (no allowlist entry)',
      for (final key in stale)
        'stale allowlist entry: $key (${allow[key]!.reason})',
    ];
    expect(
      messages,
      isEmpty,
      reason:
          'Fix the layering or document a real exception in '
          'test/architecture/layer_allowlist.dart:\n${messages.join('\n')}',
    );
  });
}

_Violation? _check(String source, _Location location, String uri) {
  if (uri.startsWith('package:flutter/')) {
    return location.layer == 'domain'
        ? _Violation(source, uri, 'domain imports Flutter')
        : null;
  }
  if (uri == 'dart:io' || uri.startsWith('dart:io/')) {
    return location.layer == 'domain'
        ? _Violation(source, uri, 'domain imports dart:io')
        : null;
  }
  final target = _resolve(source, uri);
  if (target == null) return null;
  final targetLocation = _layerOf(target);
  if (targetLocation == null) return null;

  if (location.layer == 'domain') {
    if (const {
      'data',
      'application',
      'presentation',
    }.contains(targetLocation.layer)) {
      return _Violation(
        source,
        target,
        'domain imports ${targetLocation.layer}',
      );
    }
  } else if (location.layer == 'application') {
    if (targetLocation.layer == 'presentation') {
      return _Violation(source, target, 'application imports presentation');
    }
  } else if (location.layer == 'presentation') {
    final otherFeature = targetLocation.feature != location.feature;
    if (!otherFeature) return null;
    if (targetLocation.layer == 'data') {
      return _Violation(
        source,
        target,
        'presentation imports another feature data',
      );
    }
    if (targetLocation.layer == 'presentation' && location.feature != 'shell') {
      return _Violation(
        source,
        target,
        'presentation imports another feature presentation',
      );
    }
  }
  return null;
}

Map<String, LayerAllowlistEntry> _buildAllowlist() {
  final allow = <String, LayerAllowlistEntry>{};
  for (final entry in layerAllowlist) {
    final key = '${entry.source}\t${entry.target}';
    if (allow.containsKey(key)) {
      fail('Duplicate allowlist entry for $key');
    }
    allow[key] = entry;
  }
  return allow;
}

_Location? _layerOf(String path) {
  final match = RegExp(
    r'^lib/features/([^/]+)/(domain|data|application|presentation)/',
  ).firstMatch(path);
  if (match == null) return null;
  return _Location(match.group(1)!, match.group(2)!);
}

String? _resolve(String source, String uri) {
  if (uri.startsWith(_packagePrefix)) {
    return 'lib/${uri.substring(_packagePrefix.length)}';
  }
  if (uri.startsWith('dart:') || uri.startsWith('package:')) return null;
  final base = File(source).parent.path;
  return _normalize('$base/$uri');
}

String _normalize(String path) {
  final parts = <String>[];
  for (final segment in path.replaceAll('\\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(segment);
    }
  }
  return parts.join('/');
}

class _Location {
  const _Location(this.feature, this.layer);
  final String feature;
  final String layer;
}

class _Violation {
  const _Violation(this.source, this.target, this.kind);
  final String source;
  final String target;
  final String kind;

  String get key => '$source\t$target';

  String describe() => '$kind: $source -> $target';
}
