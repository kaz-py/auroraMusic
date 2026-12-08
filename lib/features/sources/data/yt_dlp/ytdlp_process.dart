import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_cookie.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_context.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_errors.dart';
import 'package:aurora_music/features/sources/data/yt_dlp/ytdlp_tools.dart';

/// Starts yt-dlp with an argument list and tears down its process tree.
class YtDlpProcessRunner {
  YtDlpProcessRunner({
    required YtDlpContext context,
    required YtDlpCookieStore cookies,
    required YtDlpToolManager tools,
  }) : _context = context,
       _cookies = cookies,
       _tools = tools;

  final YtDlpContext _context;
  final YtDlpCookieStore _cookies;
  final YtDlpToolManager _tools;

  static String _exe(String name) => Platform.isWindows ? '$name.exe' : name;

  static const _safe = [
    '--ignore-config',
    '--no-plugin-dirs',
    '--no-remote-components',
    '--no-warnings',
    '--sleep-requests',
    '1',
    '--socket-timeout',
    '15',
    '--retries',
    '0',
    '--extractor-retries',
    '0',
    '--fragment-retries',
    '0',
  ];

  Future<String> run(
    List<String> arguments, {
    String? jobId,
    void Function(double)? onProgress,
  }) async {
    return _context.operation(
      () => arguments.contains('--version')
          ? _runProcess(arguments, jobId: jobId, onProgress: onProgress)
          : _context.requests.run(
              () =>
                  _runProcess(arguments, jobId: jobId, onProgress: onProgress),
              retryTransient: jobId == null,
            ),
    );
  }

  Future<String> _runProcess(
    List<String> arguments, {
    String? jobId,
    void Function(double)? onProgress,
  }) async {
    if (!YtDlpToolManager.isDesktop) {
      throw UnsupportedError('Esta fuente requiere Windows, Linux o Android.');
    }
    final directory = _tools.toolDirectory;
    if (directory == null) {
      throw StateError(
        'Selecciona la carpeta de yt-dlp, FFmpeg y Deno en Ajustes.',
      );
    }
    final executable = p.join(directory, _exe('yt-dlp'));
    if (!await File(executable).exists()) {
      throw StateError('No se encuentra ${_exe('yt-dlp')}.');
    }
    final deno = p.join(directory, _exe('deno'));
    if (jobId != null && _context.cancelled.remove(jobId)) {
      throw StateError('Descarga cancelada.');
    }
    final process = await Process.start(executable, [
      ..._safe,
      if (_cookies.file != null) ...[
        '--cookies',
        await _cookies.validate(_cookies.file!),
      ],
      if (await File(deno).exists()) ...['--js-runtimes', 'deno:$deno'],
      ...arguments,
    ], runInShell: false);
    final id = jobId ?? 'operation-${DateTime.now().microsecondsSinceEpoch}';
    _context.jobs[id] = process;
    if (!id.startsWith('resolve-')) _context.startingJobs.remove(id);
    if (_context.cancelled.contains(id)) {
      await killTree(process);
    }
    final output = StringBuffer(), errors = StringBuffer();
    int outputBytes = 0;
    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) {
          final previousBytes = outputBytes;
          outputBytes += line.length;
          if (outputBytes > 8 * 1024 * 1024) {
            if (previousBytes <= 8 * 1024 * 1024) {
              unawaited(killTree(process));
            }
            return;
          }
          output.writeln(line);
          if (onProgress != null && line.startsWith('AURORA_PROGRESS:')) {
            final percent = double.tryParse(
              line.substring(16).trim().replaceAll('%', ''),
            );
            if (percent != null) onProgress((percent / 100).clamp(0, 1));
          }
        });
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach((chunk) {
          if (errors.length < 8192) errors.write(chunk);
        });
    try {
      final code = await process.exitCode.timeout(
        jobId == null
            ? const Duration(seconds: 90)
            : const Duration(minutes: 30),
        onTimeout: () async {
          await killTree(process);
          throw TimeoutException('La fuente tardó demasiado.');
        },
      );
      await Future.wait([stdoutDone, stderrDone]);
      if (_context.cancelled.remove(id)) {
        throw StateError('Descarga cancelada.');
      }
      if (outputBytes > 8 * 1024 * 1024) {
        throw StateError('La respuesta supera el límite permitido.');
      }
      if (code != 0) {
        _context.requests.recordFailure(errors.toString());
        throw StateError(
          'yt-dlp: ${YtDlpErrors.describe(errors.toString().trim())}',
        );
      }
      return output.toString();
    } finally {
      _context.jobs.remove(id);
    }
  }

  Future<void> killTree(Process process) async {
    if (!Platform.isWindows) return _killTreePosix(process);
    try {
      final taskkill = p.join(
        Platform.environment['SystemRoot'] ?? r'C:\Windows',
        'System32',
        'taskkill.exe',
      );
      await Process.run(taskkill, [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ], runInShell: false);
    } on ProcessException {
      // The process may already have exited while its streams were draining.
    } finally {
      process.kill();
    }
  }

  /// Linux/macOS: yt-dlp's children (deno for the JS player) get the signal
  /// first so none is orphaned, then yt-dlp itself; SIGKILL after 2 s if it
  /// ignored SIGTERM. `pkill` missing (minimal images) only skips children.
  Future<void> _killTreePosix(Process process) async {
    Future<void> signalChildren(String signal) async {
      try {
        await Process.run('pkill', [
          '-$signal',
          '-P',
          '${process.pid}',
        ], runInShell: false);
      } on ProcessException {
        // No pkill: the parent is still signalled below.
      }
    }

    await signalChildren('TERM');
    process.kill(ProcessSignal.sigterm);
    final exited = await process.exitCode
        .then((_) => true)
        .timeout(const Duration(seconds: 2), onTimeout: () => false);
    if (exited) return;
    await signalChildren('KILL');
    process.kill(ProcessSignal.sigkill);
  }
}
