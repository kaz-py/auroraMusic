import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/accent_transition.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/jam/application/jam_protocol.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:aurora_music/bridge/api/crash.dart';
import 'package:aurora_music/bridge/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/crash_log.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/application/account_wiring.dart';
import 'package:aurora_music/features/playback/data/rust_music_audio.dart';
import 'package:aurora_music/features/playback/data/android_music_audio.dart';
import 'package:aurora_music/features/library/data/library_database.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_storage.dart';
import 'package:aurora_music/features/sources/data/yt_dlp_source.dart';
import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/features/playback/data/upstream_network.dart';
import 'package:aurora_music/features/terms/data/terms_acceptance.dart';
import 'package:aurora_music/features/terms/presentation/terms_screen.dart';
import 'package:aurora_music/features/shell/presentation/aurora_shell.dart';
import 'package:aurora_music/features/shell/presentation/spotify_home.dart';

/// Registro de cierres en `<soporte>/logs`; null si no se pudo abrir.
CrashLog? _crashLog;

Future<void> main(List<String> args) async {
  // Errores async sin capturar (unawaited) no deben dejar la app inconsistente.
  await runZonedGuarded(() => _main(args), (e, s) {
    debugPrint('Error no capturado: $e\n$s');
    _crashLog?.record('Error no capturado', e, s);
  });
}

Future<void> _main(List<String> args) async {
  WindowControls.launchArguments = args;
  WidgetsFlutterBinding.ensureInitialized();
  // Por defecto Flutter retiene hasta 100 MB de imágenes decodificadas; las
  // portadas se vuelven a decodificar rápido, así que 32 MB bastan.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 32 << 20
    ..maximumSize = 300;
  // Antes de cargar Rust: si la biblioteca nativa falla, también queda anotado.
  final crashLog = _crashLog = await _openCrashLog();
  FlutterError.onError = (d) {
    debugPrint('FlutterError: ${d.exceptionAsString()}');
    crashLog?.record('FlutterError', d.exceptionAsString(), d.stack);
  };
  PlatformDispatcher.instance.onError = (e, s) {
    debugPrint('Error de plataforma: $e\n$s');
    crashLog?.record('Error de plataforma', e, s);
    return true;
  };
  await RustLib.init();
  if (crashLog != null) {
    installCrashLog(dir: crashLog.directory.path, version: crashLog.version);
  }
  // Diagnóstico del audio de YouTube (cliente, itag, latencia y ruta de red)
  // en la consola; un proxy SOCKS que no se puede usar se avisa al arrancar.
  UpstreamNetwork.log = (line) => debugPrint(line);
  debugPrint('[aurora.stream] red: ${UpstreamNetwork.describe()}');
  // Puerta de términos: sin aceptar no arranca protocolo, audio, proxy ni red.
  final terms = TermsAcceptance(await SharedPreferences.getInstance());
  if (terms.isAccepted) {
    _start();
    return;
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: auroraTheme(Brightness.dark, const Color(0xffe86927)),
      home: TermsScreen(
        onAccept: () async {
          await terms.accept();
          _start();
        },
      ),
    ),
  );
}

void _start() {
  unawaited(registerAuroraProtocol()); // aurora://jam/CODIGO (HKCU)
  runApp(const AuroraBootstrap());
}

Future<CrashLog?> _openCrashLog() async {
  try {
    final support = await getApplicationSupportDirectory();
    final info = await PackageInfo.fromPlatform();
    return CrashLog(
      Directory(p.join(support.path, 'logs')),
      version: '${info.version}+${info.buildNumber}',
    );
  } catch (e) {
    debugPrint('Sin registro de cierres: $e');
    return null;
  }
}

class AuroraBootstrap extends StatefulWidget {
  const AuroraBootstrap({super.key});
  @override
  State<AuroraBootstrap> createState() => _AuroraBootstrapState();
}

class _AuroraBootstrapState extends State<AuroraBootstrap> {
  late Future<AppController> _startup = _createController();
  AppController? _controller;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onInactive: () {
      if (_controller != null) unawaited(_controller!.persistSession());
    },
  );

  Future<AppController> _createController() async {
    final preferences = await SharedPreferences.getInstance();
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final database = await LibraryDatabase.open();
    // Restos de la integración anterior (token, cola, ajustes).
    await removeLegacyScrobbleData(
      directory,
      preferences.getKeys(),
      preferences.remove,
    );
    // Opcional y apagado por defecto: sin interruptor ni sesión no hace nada.
    final fmtracker = FmTrackerService(
      preferences: preferences,
      tokenStore: SecureTokenStore(),
      queueStore: FileListenQueueStore(directory),
    );
    await fmtracker.init();
    final controller = AppController(
      fmtracker: fmtracker,
      audio: Platform.isAndroid ? AndroidMusicAudio() : RustMusicAudio.create(),
      source: InnerTubeSource(YtDlpSource(preferences)),
      database: database,
      preferences: preferences,
      supportDirectory: directory,
    );
    await controller.initialize();
    if (!controller.ready) {
      final message = controller.error ?? 'No se pudo iniciar el reproductor.';
      controller.dispose();
      throw StateError(message);
    }
    try {
      await connectAccount(controller);
    } catch (_) {} // la cuenta es opcional: nunca bloquea el arranque
    _controller = controller;
    return controller;
  }

  @override
  Widget build(BuildContext context) {
    // Keep the listener alive without stopping background playback on Android.
    _lifecycle;
    return FutureBuilder<AppController>(
      future: _startup,
      builder: (context, snapshot) {
        final controller = snapshot.data;
        if (controller != null) {
          return ProviderScope(
            overrides: [
              controllerProvider.overrideWith((ref) => controller),
              accountServiceProvider.overrideWith(
                (ref) => controller.accounts ?? AccountService(config: null),
              ),
            ],
            child: const AuroraApp(),
          );
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: auroraTheme(Brightness.dark, const Color(0xffe86927)),
          home: Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.graphic_eq_rounded, size: 48),
                    const SizedBox(height: 20),
                    Text(
                      snapshot.hasError
                          ? 'No se pudo iniciar Aurora'
                          : 'Preparando tu música',
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(height: 16),
                    if (snapshot.hasError) ...[
                      Text('${snapshot.error}', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => setState(() {
                          _startup = _createController();
                        }),
                        child: const Text('Reintentar'),
                      ),
                    ] else
                      const CircularProgressIndicator(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }
}

class AuroraApp extends ConsumerWidget {
  const AuroraApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(
      controllerProvider.select(
        (controller) => (
          controller.themeMode,
          controller.accentColor,
          controller.reducedMotion,
          controller.themeKind,
          controller.spotifyEnabled,
        ),
      ),
    );
    final build = switch (settings.$4) {
      'modern' => modernTheme,
      'brasa' => brasaTheme,
      'slush' => slushTheme,
      _ => auroraTheme,
    };
    return AccentTransition(
      accent: settings.$2,
      instant: settings.$3,
      builder: (context, accent, moving) => MaterialApp(
        title: 'Aurora',
        debugShowCheckedModeBanner: false,
        themeMode: settings.$4 == 'brasa' ? ThemeMode.dark : settings.$1,
        theme: build(
          settings.$4 == 'brasa' ? Brightness.dark : Brightness.light,
          accent,
        ),
        darkTheme: build(Brightness.dark, accent),
        // El acento ya llega interpolado fotograma a fotograma: animarlo otra
        // vez en AnimatedTheme sería una segunda animación encima. Cambiar de
        // tema o de modo sí conserva su fundido.
        themeAnimationDuration: settings.$3 || moving
            ? Duration.zero
            : const Duration(milliseconds: 300),
        builder: (context, child) {
          final media = MediaQuery.of(context);
          WindowControls.setBackground(Theme.of(context).colorScheme.surface);
          return AccentScope(
            accent: accent,
            child: MediaQuery(
              data: media.copyWith(
                disableAnimations: media.disableAnimations || settings.$3,
              ),
              child: child!,
            ),
          );
        },
        home: settings.$5 ? const SpotifyHome() : const AuroraShell(),
      ),
    );
  }
}
