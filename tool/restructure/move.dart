// Restructures `lib/` into features with clean layers.
//
// Reads `tool/restructure/mapping.tsv` (old_path<TAB>new_path), moves every
// listed file with `git mv`, rewrites imports/exports in `lib/`, `test/` and
// `integration_test/`, inlines the export-only barrels left by earlier splits,
// and updates path references in non-Dart configuration files.
//
// Run from the repository root:
//
//   dart run tool/restructure/move.dart
//
// The script is idempotent: running it again only prints the summary.
import 'dart:io';

const _mappingFile = 'tool/restructure/mapping.tsv';
const _packagePrefix = 'package:aurora_music/';
const _lib = 'lib';

/// Export-only files produced by earlier splits. Their importers are pointed
/// at the real files and the barrels are removed.
const _exportOnlyBarrels = <String>[
  'lib/ui/shell/bars_slush.dart',
  'lib/ui/slush/slush_eq_queue.dart',
  'lib/ui/slush/slush_home.dart',
  'lib/ui/slush/slush_jam.dart',
  'lib/ui/slush/slush_player.dart',
];

/// Configuration/scripts that may contain paths into `lib/`.
const _configFiles = <String>[
  'analysis_options.yaml',
  'flutter_rust_bridge.yaml',
  'l10n.yaml',
  'pubspec.yaml',
];

final _directive = RegExp(
  r'''^(\s*)(import|export|part)\s+(['"])([^'"]+)\3([^;]*);''',
  multiLine: true,
);

void main() {
  final mapping = _readMapping();
  final summary = _Summary();

  _moveFiles(mapping, summary);
  _rewriteReferences(mapping, summary);
  _inlineBarrels(mapping, summary);
  _rewriteConfigReferences(mapping, summary);

  stdout.write(summary.render());
}

Map<String, String> _readMapping() {
  final file = File(_mappingFile);
  if (!file.existsSync()) {
    stderr.writeln('Missing $_mappingFile');
    exit(1);
  }
  final mapping = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    if (line.trim().isEmpty || line.startsWith('#')) continue;
    final parts = line.split('\t');
    if (parts.length != 2) {
      stderr.writeln('Bad mapping line: $line');
      exit(1);
    }
    mapping[parts[0].trim()] = parts[1].trim();
  }
  return mapping;
}

void _moveFiles(Map<String, String> mapping, _Summary summary) {
  final barrelNew = {
    for (final old in _exportOnlyBarrels)
      if (mapping[old] != null) mapping[old]!,
  };
  for (final entry in mapping.entries) {
    final old = entry.key;
    final newPath = entry.value;
    if (old == newPath) continue;
    final oldFile = File(old);
    final newFile = File(newPath);
    if (!oldFile.existsSync()) {
      if (newFile.existsSync()) {
        summary.skipped++;
        continue;
      }
      // A removed export-only barrel may be gone on a later run.
      if (barrelNew.contains(newPath)) {
        summary.skipped++;
        continue;
      }
      stderr.writeln('Missing source file: $old');
      exit(1);
    }
    Directory(File(newPath).parent.path).createSync(recursive: true);
    final result = Process.runSync('git', ['mv', old, newPath]);
    if (result.exitCode != 0) {
      stderr.writeln('git mv failed for $old -> $newPath');
      stderr.write(result.stderr);
      exit(1);
    }
    summary.moved++;
  }
}

void _rewriteReferences(Map<String, String> mapping, _Summary summary) {
  final reverse = <String, String>{
    for (final entry in mapping.entries)
      if (entry.key != entry.value) entry.value: entry.key,
  };
  for (final file in _dartFiles()) {
    final path = file.path;
    final oldPath = reverse[path] ?? path;
    final source = file.readAsStringSync();
    final rewritten = source.replaceAllMapped(_directive, (match) {
      final indent = match.group(1)!;
      final kind = match.group(2)!;
      final quote = match.group(3)!;
      final uri = match.group(4)!;
      final rest = match.group(5)!;
      final target = _resolve(uri, oldPath);
      if (target == null) return match.group(0)!;
      final mapped = mapping[target] ?? target;
      if (!mapped.startsWith('$_lib/')) return match.group(0)!;
      final newUri = '$_packagePrefix${mapped.substring(_lib.length + 1)}';
      if (newUri == uri) return match.group(0)!;
      summary.imports++;
      return '$indent$kind $quote$newUri$quote$rest;';
    });
    if (rewritten != source) {
      file.writeAsStringSync(rewritten);
      summary.files++;
    }
  }
}

void _inlineBarrels(Map<String, String> mapping, _Summary summary) {
  for (final oldBarrel in _exportOnlyBarrels) {
    final newBarrel = mapping[oldBarrel];
    if (newBarrel == null) continue;
    final barrelFile = File(newBarrel);
    if (!barrelFile.existsSync()) {
      summary.skipped++;
      continue;
    }
    final targets = <String>[];
    for (final match in _directive.allMatches(barrelFile.readAsStringSync())) {
      if (match.group(2) != 'export') continue;
      final uri = match.group(4)!;
      final target = _resolve(uri, newBarrel);
      if (target != null && File(target).existsSync()) targets.add(target);
    }
    if (targets.isEmpty) continue;
    for (final file in _dartFiles(skip: {newBarrel})) {
      final source = file.readAsStringSync();
      final path = file.path;
      final rewritten = source.replaceAllMapped(_directive, (match) {
        final target = _resolve(match.group(4)!, path);
        if (target != newBarrel) return match.group(0)!;
        final indent = match.group(1)!;
        final kind = match.group(2)!;
        final quote = match.group(3)!;
        final rest = match.group(5)!;
        final lines = _replacementImports(
          indent: indent,
          kind: kind,
          quote: quote,
          rest: rest,
          targets: targets,
        );
        return lines.join('\n');
      });
      if (rewritten != source) {
        file.writeAsStringSync(rewritten);
        summary.files++;
      }
    }
    final result = Process.runSync('git', ['rm', '--quiet', '-f', newBarrel]);
    if (result.exitCode != 0) {
      stderr.writeln('git rm failed for $newBarrel');
      stderr.write(result.stderr);
      exit(1);
    }
    summary.barrels++;
  }
}

void _rewriteConfigReferences(Map<String, String> mapping, _Summary summary) {
  final changes = {
    for (final entry in mapping.entries)
      if (entry.key != entry.value) entry.key: entry.value,
  };
  for (final name in _configFiles) {
    final file = File(name);
    if (!file.existsSync()) continue;
    var text = file.readAsStringSync();
    final before = text;
    for (final entry in changes.entries) {
      text = text.replaceAll(entry.key, entry.value);
    }
    if (text != before) {
      file.writeAsStringSync(text);
      summary.files++;
    }
  }
}

/// Builds the imports that replace an export-only barrel. When the original
/// import used `show`, each shown name is routed to the child that declares or
/// exports it, so the rewritten code has no undefined shown names.
List<String> _replacementImports({
  required String indent,
  required String kind,
  required String quote,
  required String rest,
  required List<String> targets,
}) {
  final show = RegExp(r'\bshow\s+([^;]+)').firstMatch(rest);
  if (show == null) {
    return [
      for (final child in targets)
        '$indent$kind $quote$_packagePrefix${child.substring(_lib.length + 1)}$quote$rest;',
    ];
  }
  final shown = show
      .group(1)!
      .split(',')
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  final routed = <String, List<String>>{};
  final unmatched = <String>[];
  for (final name in shown) {
    final owner = targets.cast<String?>().firstWhere(
      (target) => _declaresOrExports(target!, name),
      orElse: () => null,
    );
    if (owner == null) {
      unmatched.add(name);
    } else {
      routed.putIfAbsent(owner, () => []).add(name);
    }
  }
  if (routed.isEmpty) {
    return [
      for (final child in targets)
        '$indent$kind $quote$_packagePrefix${child.substring(_lib.length + 1)}$quote$rest;',
    ];
  }
  final lines = <String>[
    for (final entry in routed.entries)
      '$indent$kind $quote$_packagePrefix${entry.key.substring(_lib.length + 1)}'
          '$quote show ${entry.value.join(', ')};',
  ];
  if (unmatched.isNotEmpty) {
    // Keep names the barrel itself did not define so the compiler can report
    // them instead of silently dropping the import.
    final first = routed.keys.first;
    final list = routed[first]!..addAll(unmatched);
    lines[0] =
        '$indent$kind $quote$_packagePrefix${first.substring(_lib.length + 1)}'
        '$quote show ${list.join(', ')};';
  }
  return lines;
}

bool _declaresOrExports(String path, String name) {
  final file = File(path);
  if (!file.existsSync()) return false;
  final text = file.readAsStringSync();
  final declaration = RegExp(
    r'^(?:abstract\s+|base\s+|final\s+|sealed\s+)*'
    r'(?:class|enum|mixin|extension|typedef)\s+$name\b',
    multiLine: true,
  );
  if (declaration.hasMatch(text)) return true;
  final export = RegExp(
    r'''^export\s+['"][^'"]+['"][^;]*\b$name\b''',
    multiLine: true,
  );
  return export.hasMatch(text);
}

/// Resolves [uri] as written in a file that used to live at [fileOldPath].
///
/// Files under `lib/` are addressed as package libraries, so Dart clamps `..`
/// at the `lib/` root; the relative path is normalized from that root.
String? _resolve(String uri, String fileOldPath) {
  if (uri.startsWith(_packagePrefix)) {
    return '$_lib/${uri.substring(_packagePrefix.length)}';
  }
  if (uri.startsWith('dart:') || uri.startsWith('package:')) return null;
  if (fileOldPath.startsWith('$_lib/')) {
    final relative = fileOldPath.substring(_lib.length + 1);
    final base = File(relative).parent.path;
    return '$_lib/${_normalize('$base/$uri')}';
  }
  final base = File(fileOldPath).parent.path;
  return _normalize('$base/$uri');
}

String _normalize(String path) {
  final parts = <String>[];
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(segment);
    }
  }
  return parts.join('/');
}

Iterable<File> _dartFiles({Set<String> skip = const {}}) sync* {
  for (final dir in ['lib', 'test', 'integration_test', 'tool']) {
    final root = Directory(dir);
    if (!root.existsSync()) continue;
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.startsWith('lib/bridge/')) continue;
      if (skip.contains(entity.path)) continue;
      yield entity;
    }
  }
}

class _Summary {
  int moved = 0;
  int skipped = 0;
  int files = 0;
  int imports = 0;
  int barrels = 0;

  String render() =>
      '''
Restructure summary
  files moved:      $moved
  files skipped:    $skipped
  files rewritten:  $files
  imports rewritten:$imports
  barrels inlined:  $barrels
''';
}
