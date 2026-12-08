import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Maximum allowed lines for a source file. Generated code is exempt.
const _maxLines = 800;

/// Directories that hold hand-written source code.
const _sourceRoots = <String>[
  'lib',
  'test',
  'integration_test',
  'tool',
  'rust/crates',
  'rust/src',
  'android/app/src',
  'linux/runner',
  'windows/runner',
  'cloud/src',
];

/// Extensions considered source code.
const _sourceExtensions = <String>{
  '.dart',
  '.rs',
  '.kt',
  '.kts',
  '.cpp',
  '.cc',
  '.cxx',
  '.h',
  '.hpp',
  '.c',
  '.ts',
  '.tsx',
  '.js',
  '.mjs',
  '.sh',
  '.ps1',
};

void main() {
  test('no source file exceeds $_maxLines lines', () {
    final offenders = <String>[];
    for (final root in _sourceRoots) {
      final directory = Directory(root);
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(recursive: true)) {
        if (entity is! File) continue;
        final path = entity.path.replaceAll('\\', '/');
        if (!_isSource(path)) continue;
        if (_isGenerated(path)) continue;
        final lines = const LineSplitter().convert(entity.readAsStringSync());
        if (lines.length > _maxLines) {
          offenders.add('$path (${lines.length} lines)');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Split these files by responsibility; do not compact lines or use '
          'part files:\n${offenders.join('\n')}',
    );
  });
}

bool _isSource(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return _sourceExtensions.contains(path.substring(dot).toLowerCase());
}

bool _isGenerated(String path) {
  final name = path.split('/').last.toLowerCase();
  if (path.startsWith('lib/bridge/')) return true;
  if (name.contains('frb_generated')) return true;
  if (name.endsWith('.g.dart')) return true;
  if (name.contains('generated_plugin_registrant')) return true;
  return false;
}
