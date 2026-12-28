import 'dart:convert';
import 'dart:io';

import 'cloud_defines.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1 ||
      !const {'linux', 'windows', 'apk'}.contains(args.single)) {
    stderr.writeln('Usage: dart scripts/build_release.dart linux|windows|apk');
    exitCode = 64;
    return;
  }

  Directory.current = File.fromUri(Platform.script).parent.parent;
  final defines = localCloudDefines(File('.env'));
  final problem = cloudProblem(defines);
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
