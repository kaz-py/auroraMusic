import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/shared/widgets/shell_chip.dart';
import 'package:aurora_music/features/settings/presentation/settings_context.dart';

SettingsSection identityThemeSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Identidad y tema',
    subtitle: 'Tema y modo de Aurora',
    tab: 0,
    builder: () => [
      Text('Temas', style: Theme.of(ctx.context).textTheme.titleSmall),
      const SizedBox(height: 4),
      const Text(
        'Atelier es el clásico; Modern, limpio y luminoso; Brasa, oscuro y cálido en carriles; Slush, pegatinas y colores planos.',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in const {
            'atelier': 'Atelier',
            'modern': 'Modern',
            'brasa': 'Brasa',
            'slush': 'Slush',
          }.entries)
            ShellChip(
              label: entry.value,
              selected: c.themeKind == entry.key,
              onTap: () => c.setThemeKind(entry.key),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text('Modo', style: Theme.of(ctx.context).textTheme.titleSmall),
      const SizedBox(height: 8),
      if (c.themeKind == 'brasa')
        const Text('Brasa es siempre oscuro.')
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in {
              ThemeMode.system: 'Sistema',
              ThemeMode.dark: 'Oscuro',
              ThemeMode.light: 'Claro',
            }.entries)
              ShellChip(
                label: entry.value,
                selected: c.themeMode == entry.key,
                onTap: () => c.setThemeMode(entry.key),
              ),
          ],
        ),
    ],
  );
}

SettingsSection accentSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Color de acento',
    subtitle: 'Automático toma el color de la portada actual',
    tab: 0,
    builder: () => [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in const {
            'automatic': 'Automático',
            'terracotta': 'Terracota',
            'amber': 'Ámbar',
            'forest': 'Verde bosque',
            'purple': 'Morado',
          }.entries)
            ShellChip(
              label: entry.value,
              selected: c.accentPalette == entry.key,
              onTap: () => c.setAccentPalette(entry.key),
              swatch: AppController.accentPaletteColors[entry.key],
              auto: entry.key == 'automatic',
            ),
        ],
      ),
    ],
  );
}

SettingsSection musicBarSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Barra de música',
    subtitle: 'Curvatura de las esquinas del minirreproductor',
    tab: 0,
    builder: () => [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in const <String, double?>{
            'Del tema': null,
            'Recta': 0,
            'Suave': 8,
            'Media': 16,
            'Redonda': 32,
          }.entries)
            ShellChip(
              label: option.key,
              selected: c.miniPlayerRadius == option.value,
              onTap: () => c.setMiniPlayerRadius(option.value),
            ),
        ],
      ),
    ],
  );
}

SettingsSection motionSection(ShellSettingsContext ctx) {
  final c = ctx.controller;
  return SettingsSection(
    title: 'Movimiento',
    subtitle: 'Animaciones de la interfaz',
    tab: 0,
    builder: () => [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Reducir movimiento'),
        subtitle: const Text('Una experiencia visual más tranquila.'),
        value: c.reducedMotion,
        onChanged: c.setReducedMotion,
      ),
    ],
  );
}
