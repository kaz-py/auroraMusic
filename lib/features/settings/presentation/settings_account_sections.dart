import 'package:flutter/material.dart';

import 'package:aurora_music/features/account/presentation/account_settings.dart';
import 'package:aurora_music/core/feature_flags.dart';
import 'package:aurora_music/features/discord/application/discord_presence.dart';
import 'package:aurora_music/features/online/presentation/online_settings.dart';
import 'package:aurora_music/features/account/presentation/profile_settings.dart';
import 'package:aurora_music/features/remote/presentation/remote_control_settings.dart';
import 'package:aurora_music/features/updater/presentation/update_ui.dart';
import 'package:aurora_music/features/voice/presentation/voice_settings.dart';
import 'package:aurora_music/features/lastfm/presentation/lastfm_settings_panel.dart';
import 'package:aurora_music/features/account/presentation/lan_sync_panel.dart';
import 'package:aurora_music/features/account/presentation/profile_page.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';

/// Account tab: profile, account, online services, QR transfer, updates,
SettingsSection profileSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Perfil',
    subtitle: 'Tu foto y nombre en la Jam',
    tab: 3,
    builder: () => [
      ProfileSettings(controller: c),
      ListTile(
        leading: const Icon(Icons.query_stats_rounded),
        title: const Text('Estadísticas de escucha'),
        subtitle: const Text('Canción, artista y género más escuchados'),
        onTap: () => Navigator.of(ctx.context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Perfil')),
              body: ProfilePage(controller: c),
            ),
          ),
        ),
      ),
    ],
  );
}

SettingsSection? accountSection(ShellSettingsContext ctx) {
  if (!supabaseServicesEnabled) return null;
  return SettingsSection(
    title: 'Cuenta',
    subtitle: 'Sincroniza tu biblioteca entre dispositivos',
    tab: 3,
    builder: () => [AccountSettings(controller: ctx.controller)],
  );
}

SettingsSection onlineServicesSection(ShellSettingsContext ctx) =>
    SettingsSection(
      title: 'Servicios en línea',
      subtitle: 'Jam, cuentas y modo local',
      tab: 3,
      builder: () => [OnlineSettings(status: ctx.controller.online)],
    );

SettingsSection qrTransferSection(ShellSettingsContext ctx) => SettingsSection(
  title: 'Transferir por QR',
  subtitle: 'Pasa tu biblioteca a otro dispositivo de tu red',
  tab: 3,
  builder: () => [LanSyncPanel(controller: ctx.controller)],
);

SettingsSection updatesSection(ShellSettingsContext ctx) => SettingsSection(
  title: 'Actualizaciones',
  subtitle: 'Nuevas versiones desde GitHub Releases',
  tab: 3,
  builder: () => [UpdateSettings(controller: ctx.updates)],
);

SettingsSection? lastfmSection(ShellSettingsContext ctx) {
  final lastfm = ctx.controller.lastfm;
  if (lastfm == null) return null;
  return SettingsSection(
    title: 'Last.fm',
    subtitle: 'Opcional: historial y recomendaciones',
    tab: 3,
    builder: () => [LastfmSettingsPanel(service: lastfm)],
  );
}

SettingsSection? discordSection(ShellSettingsContext ctx) {
  if (!discordSupported) return null;
  final c = ctx.controller;
  return SettingsSection(
    title: 'Discord',
    subtitle: 'Presencia enriquecida',
    tab: 3,
    builder: () => [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Mostrar en Discord'),
        subtitle: Text(
          discordAvailable
              ? 'Muestra la canción que suena en tu perfil.'
              : 'Esta compilación no incluye la clave de Discord, así que '
                    'no puede mostrar la canción. Instala una versión '
                    'oficial de Aurora.',
        ),
        value: c.discordPresence,
        onChanged: discordAvailable ? c.setDiscordPresence : null,
      ),
    ],
  );
}

SettingsSection? voiceSection(ShellSettingsContext ctx) {
  if (!ctx.voice.supported) return null;
  return SettingsSection(
    title: 'Comandos de voz',
    subtitle: 'Di «Aurora, pausa», «Aurora, siguiente»…',
    tab: 3,
    builder: () => [VoiceSettings(service: ctx.voice)],
  );
}

SettingsSection? remoteControlSection(ShellSettingsContext ctx) {
  if (!ctx.remote.supported) return null;
  return SettingsSection(
    title: 'Control remoto (Stream Deck)',
    subtitle: 'API local para pausar, saltar e iniciar la Jam',
    tab: 3,
    builder: () => [RemoteControlSettings(service: ctx.remote)],
  );
}
