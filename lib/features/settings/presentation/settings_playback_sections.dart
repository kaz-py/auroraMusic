import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/application/stream_orchestrator.dart'
    show AudioQuality;
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart';
import 'package:aurora_music/shared/widgets/shell_chip.dart';
import 'package:aurora_music/shared/widgets/shell_sheets.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';
import 'package:aurora_music/features/settings/presentation/spotify_settings_tile.dart';

/// Only offered when the source and platform support progressive playback.
SettingsSection? experimentalPlaybackSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  if (!c.source.supportsExperimentalProgressivePlayback) return null;
  return SettingsSection(
    title: 'Reproducción experimental',
    subtitle: 'Descarga mientras se reproduce',
    tab: 1,
    builder: () => [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Descargar mientras se reproduce'),
        subtitle: Text(
          c.source.supportsExperimentalProgressivePlayback
              ? 'Empieza antes; puede esperar en zonas aún no descargadas o fallar. La descarga completa sigue siendo la opción estable.'
              : 'No disponible para esta fuente o plataforma.',
        ),
        value: c.experimentalProgressivePlayback,
        onChanged: c.source.supportsExperimentalProgressivePlayback
            ? c.setExperimentalProgressivePlayback
            : null,
      ),
    ],
  );
}

SettingsSection playbackSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Reproducción',
    subtitle: 'Cola y reproducción automática',
    tab: 1,
    builder: () => [
      SpotifySettingsTile(controller: c),
      const Divider(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Autoplay: rellenar la cola automáticamente'),
        subtitle: const Text(
          'Al acabarse la cola, Aurora añade canciones afines a tus gustos.',
        ),
        value: c.autoRefill,
        onChanged: c.setAutoRefill,
      ),
      const SizedBox(height: 8),
      Text(
        'Calidad de audio',
        style: Theme.of(ctx.context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (q, label) in const [
            (AudioQuality.high, 'Alta'),
            (AudioQuality.normal, 'Normal'),
            (AudioQuality.saver, 'Ahorro de datos'),
          ])
            ShellChip(
              label: label,
              selected: c.audioQuality == q,
              onTap: () => c.setAudioQuality(q),
            ),
        ],
      ),
      const SizedBox(height: 4),
      const Text(
        'Alta: Opus ~160 kbps. Normal: AAC ~128 kbps. Ahorro de datos: ~50 kbps. Se aplica desde la siguiente canción que se cargue.',
      ),
    ],
  );
}

SettingsSection equalizerSection(ShellSettingsContext ctx) => SettingsSection(
  title: 'Ecualizador',
  subtitle: 'Bandas paramétricas, presets y comparación A/B',
  tab: 1,
  builder: () => [EqualizerPanel(controller: ctx.controller)],
);

SettingsSection sleepSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  String remaining() => c.sleepRemaining == null
      ? 'Temporizador desactivado'
      : '${c.sleepRemaining!.inMinutes + 1} minutos restantes';
  return SettingsSection(
    title: 'Sueño',
    subtitle: remaining(),
    tab: 1,
    builder: () => [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.bedtime_outlined),
        title: const Text('Temporizador de sueño'),
        subtitle: Text(
          c.sleepRemaining == null
              ? 'Desactivado'
              : '${c.sleepRemaining!.inMinutes + 1} minutos restantes',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showSleepTimerSheet(ctx.context, c),
      ),
    ],
  );
}
