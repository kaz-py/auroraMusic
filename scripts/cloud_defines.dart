import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/core/cloud_config.dart';

// Never forward unrelated .env credentials to Flutter.
Map<String, String> localCloudDefines(File env) {
  final values = <String, String>{};
  if (!env.existsSync()) return values;
  for (final line in env.readAsLinesSync()) {
    final separator = line.indexOf('=');
    if (separator < 0) continue;
    final key = line.substring(0, separator).trim();
    if (key != 'AURORA_CLOUD_URL' && key != 'AURORA_DISCORD_CLIENT_ID') {
      continue;
    }
    var value = line.substring(separator + 1).trim();
    if (value.length >= 2 &&
        (value.startsWith('"') || value.startsWith("'")) &&
        value.endsWith(value[0])) {
      value = value.substring(1, value.length - 1);
    }
    values[key] = value;
  }
  return values;
}

String? cloudProblem(Map<String, String> values) => CloudConfig.validate(
  values['AURORA_CLOUD_URL'] ?? '',
  values['AURORA_DISCORD_CLIENT_ID'] ?? '',
);

void main(List<String> args) {
  // Explicit Flutter configuration wins as a pair, including offline builds.
  for (final encoded in args.expand((arg) => arg.split(','))) {
    final key = utf8.decode(base64Decode(encoded)).split('=').first;
    if (key == 'AURORA_CLOUD_URL' || key == 'AURORA_DISCORD_CLIENT_ID') return;
  }
  final env = File.fromUri(Platform.script.resolve('../.env'));
  final values = localCloudDefines(env);
  if (values.isEmpty) return;
  final problem = cloudProblem(values);
  if (problem != null) {
    stderr.writeln('.env: $problem');
    exitCode = 78;
    return;
  }
  stdout.write(
    values.entries
        .map((entry) {
          return base64Encode(utf8.encode('${entry.key}=${entry.value}'));
        })
        .join(','),
  );
}
