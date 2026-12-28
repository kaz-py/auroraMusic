import 'dart:convert';
import 'dart:io';

import 'package:aurora_music/core/cloud_config.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1 ||
      !const {'linux', 'windows', 'apk'}.contains(args.single)) {
    stderr.writeln('Usage: dart scripts/build_release.dart linux|windows|apk');
    exitCode = 64;
    return;
  }

  Directory.current = File.fromUri(Platform.script).parent.parent;
  final env = File('.env');
  final defines = <String, String>{};
  if (env.existsSync()) {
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
      defines[key] = value;
    }
  }
  final problem = CloudConfig.validate(
    defines['AURORA_CLOUD_URL'] ?? '',
    defines['AURORA_DISCORD_CLIENT_ID'] ?? '',
  );
  if (problem != null) {
    stderr.writeln('.env: $problem');
    exitCode = 78;
    return;
  }

  // Never pass unrelated .env credentials to Flutter.
  final temp = Directory.systemTemp.createTempSync('aurora-');
  try {
    final file = File('${temp.path}/defines.json');
    file.writeAsStringSync(jsonEncode(defines));
    final build = await Process.start(
      Platform.isWindows ? 'flutter.bat' : 'flutter',
      [
        'build',
        args.single,
        '--release',
        '--no-pub',
        if (args.single == 'apk') '--target-platform=android-arm64',
        '--dart-define-from-file=${file.path}',
      ],
      runInShell: Platform.isWindows,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await build.exitCode;
  } finally {
    temp.deleteSync(recursive: true);
  }
}
