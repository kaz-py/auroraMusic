import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/features/discord/application/duvet_presence.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/settings/presentation/desktop_settings_tiles.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/shortcuts_settings_panel.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';

SettingsSection? miniPlayerSection(ShellSettingsContext ctx) {
  if (!WindowControls.supported) return null;
  return SettingsSection(
    title: 'Mini reproductor',
    subtitle: 'Ventana compacta siempre visible',
    tab: 4,
    builder: () => [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Mini reproductor'),
        subtitle: const Text(
          'Reduce la ventana a una tarjeta siempre visible con la portada, el progreso y los controles. Se sale con el botón de la tarjeta.',
        ),
        value: ctx.miniWindow,
        onChanged: ctx.onSetMiniWindow,
      ),
    ],
  );
}

SettingsSection? windowTraySection(ShellSettingsContext ctx) {
  if (!WindowControls.traySupported && !DuvetPresence.platformSupported) {
    return null;
  }
  return SettingsSection(
    title: WindowControls.traySupported ? 'Ventana y bandeja' : 'Duvet',
    subtitle: WindowControls.supported
        ? 'Cierre, bandeja del sistema e inicio'
        : WindowControls.traySupported
        ? 'Cierre y bandeja del sistema'
        : 'Lo que escuchas, en tu perfil',
    tab: 4,
    builder: () => [DesktopSettingsTiles(shell: ctx.desktop, duvet: ctx.duvet)],
  );
}

SettingsSection shortcutsSection(ShellSettingsContext ctx) => SettingsSection(
  title: 'Atajos',
  subtitle: 'Teclado y combinaciones',
  tab: 4,
  builder: () => [ShortcutsSettingsPanel(service: ctx.shortcuts)],
);

SettingsSection toolsSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Herramientas, sesión y diagnóstico',
    subtitle: 'Fuentes locales y utilidades opcionales',
    tab: 4,
    builder: () => [
      Text(
        defaultTargetPlatform == TargetPlatform.android
            ? 'Herramientas integradas en este dispositivo'
            : c.source.toolDirectory == null
            ? 'Configura la carpeta de herramientas para las descargas explícitas de vídeos.'
            : 'Herramientas: ${c.source.toolDirectory}',
        style: Theme.of(ctx.context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          if (defaultTargetPlatform != TargetPlatform.android)
            OutlinedButton.icon(
              onPressed: c.configureTools,
              icon: const Icon(Icons.folder_open),
              label: const Text('Carpeta de herramientas'),
            ),
          OutlinedButton.icon(
            onPressed: c.diagnosing ? null : c.runDiagnostics,
            icon: const Icon(Icons.health_and_safety_outlined),
            label: Text(
              c.diagnosing ? 'Comprobando…' : 'Comprobar configuración',
            ),
          ),
          OutlinedButton.icon(
            onPressed:
                c.source.updatingTools ||
                    c.busy ||
                    c.audio.isPlaying ||
                    c.audio.isBuffering
                ? null
                : c.source.checkForUpdates,
            icon: const Icon(Icons.system_update_alt),
            label: Text(
              c.source.updatingTools
                  ? 'Comprobando nightly…'
                  : 'Comprobar yt-dlp nightly',
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Nightly se comprueba automáticamente como máximo cada 24 horas, cuando no se reproduce música. Python, QuickJS y FFmpeg en Android se actualizan con la app.',
      ),
      if (c.source.toolUpdateMessage != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(c.source.toolUpdateMessage!),
        ),
      if (c.diagnostics != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: SelectableText(c.diagnostics!),
        ),
      const SizedBox(height: 16),
      Text(
        c.hasYouTubeSession
            ? 'Sesión de YouTube configurada'
            : 'Sesión de YouTube opcional sin importar',
        style: Theme.of(ctx.context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      const Text(
        'Importa un archivo cookies.txt en formato Netscape exportado por ti de tu sesión de YouTube. Aurora guarda una copia local. Puedes reemplazarla o eliminarla desde aquí. Una sesión no garantiza resolver límites de YouTube ni errores 429.',
        style: TextStyle(height: 1.6),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          OutlinedButton.icon(
            onPressed: c.sessionBusy ? null : c.importYouTubeSession,
            icon: const Icon(Icons.person_outline),
            label: Text(
              c.sessionBusy
                  ? 'Procesando sesión…'
                  : c.hasYouTubeSession
                  ? 'Reemplazar sesión'
                  : 'Importar sesión',
            ),
          ),
          if (c.hasYouTubeSession)
            TextButton.icon(
              onPressed: c.sessionBusy ? null : c.clearYouTubeSession,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar sesión'),
            ),
          OutlinedButton.icon(
            onPressed: () async {
              if (await ctx.confirm(
                'Limpiar caché',
                'Se eliminarán los archivos temporales. Tus descargas y listas se conservarán.',
              )) {
                c.clearCache();
              }
            },
            icon: const Icon(Icons.cleaning_services_outlined),
            label: const Text('Limpiar caché temporal'),
          ),
        ],
      ),
    ],
  );
}
