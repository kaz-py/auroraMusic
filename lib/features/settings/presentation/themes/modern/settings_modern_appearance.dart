import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_controls.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_switch.dart';

/// Gap between the choice cards of the theme chooser.
const _cardGap = 16.0;

/// Width from which the theme chooser shows four cards in a row.
const _fourCardsWidth = 720.0;

/// Width from which the accent choices sit to the right of their heading.
const _accentRowWidth = 640.0;

/// Gap between the rows of the motion and mode block.
const _rowGap = 4.0;

/// Accent palette keys, in board order; «Automático» comes first.
const _accentKeys = ['terracotta', 'amber', 'forest', 'purple'];

/// Appearance controls of the Modern settings: theme, accent, then motion and
/// mode. Each control calls the same controller setter as the shared sections.
class ModernAppearanceSettings extends StatelessWidget {
  const ModernAppearanceSettings({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ThemeChooser(controller: controller),
        const SizedBox(height: 30),
        _AccentChooser(controller: controller),
        const SizedBox(height: 30),
        _MotionAndMode(controller: controller),
      ],
    ),
  );
}

class _ThemeChooser extends StatelessWidget {
  const _ThemeChooser({required this.controller});

  final AppController controller;

  static const _themes = [
    ('atelier', 'Atelier', 'Papel y tinta'),
    ('modern', 'Modern', 'Cristal y aura, en uso'),
    ('brasa', 'Brasa', 'Oscuro con brasa'),
    ('slush', 'Slush', 'Pegatinas, lila y lima'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ModernSettingsHeading(
        title: 'Tema',
        subtitle:
            'Cambia los colores, la tipografía y la forma de toda la app.',
        titleSize: 22,
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= _fourCardsWidth ? 4 : 2;
          final width = (box.maxWidth - _cardGap * (columns - 1)) / columns;
          return Wrap(
            spacing: _cardGap,
            runSpacing: _cardGap,
            children: [
              for (final (key, name, blurb) in _themes)
                SizedBox(
                  width: width,
                  child: _ThemeCard(
                    kind: key,
                    name: name,
                    blurb: blurb,
                    selected: controller.themeKind == key,
                    onTap: () => controller.setThemeKind(key),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.kind,
    required this.name,
    required this.blurb,
    required this.selected,
    required this.onTap,
  });

  final String kind, name, blurb;
  final bool selected;
  final VoidCallback onTap;

  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(
              color: selected ? c.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ModernThemeThumb(kind: kind),
              ),
              const SizedBox(height: 12),
              Text(
                name,
                style: Cristal.ui(15, weight: 700, color: c.text, height: 1),
              ),
              const SizedBox(height: 12),
              Text(
                blurb,
                style: Cristal.ui(
                  13,
                  weight: 500,
                  color: c.text2,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentChooser extends StatelessWidget {
  const _AccentChooser({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final colors = AppController.accentPaletteColors;
    const heading = ModernSettingsHeading(
      title: 'Color de acento',
      subtitle: 'Automático toma el color de la portada actual.',
    );
    final choices = Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ModernPillChip(
          label: 'Automático',
          selected: controller.accentPalette == 'automatic',
          onTap: () => controller.setAccentPalette('automatic'),
        ),
        for (final key in _accentKeys)
          _AccentDot(
            label: _accentLabel(key),
            color: colors[key]!,
            canvas: c.canvas,
            ink: c.text,
            selected: controller.accentPalette == key,
            onTap: () => controller.setAccentPalette(key),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= _accentRowWidth
          ? Row(
              children: [
                const Expanded(child: heading),
                const SizedBox(width: 24),
                choices,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 16), choices],
            ),
    );
  }
}

/// Spanish name of an accent palette key, as read by the screen reader.
String _accentLabel(String key) => switch (key) {
  'terracotta' => 'Terracota',
  'amber' => 'Ámbar',
  'forest' => 'Verde bosque',
  _ => 'Morado',
};

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.label,
    required this.color,
    required this.canvas,
    required this.ink,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color, canvas, ink;
  final bool selected;
  final VoidCallback onTap;

  static const _size = 36.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          boxShadow: selected
              ? [
                  BoxShadow(color: ink, spreadRadius: 5),
                  BoxShadow(color: canvas, spreadRadius: 3),
                ]
              : null,
        ),
      ),
    ),
  );
}

class _MotionAndMode extends StatelessWidget {
  const _MotionAndMode({required this.controller});

  final AppController controller;

  static const _modes = [
    (ThemeMode.system, 'Sistema'),
    (ThemeMode.dark, 'Oscuro'),
    (ThemeMode.light, 'Claro'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ModernSettingsHeading(title: 'Modo y movimiento'),
      const SizedBox(height: 8),
      _SettingRow(
        title: 'Reducir movimiento',
        subtitle: 'Quita transiciones y el giro del vinilo',
        trailing: ModernSwitch(
          label: 'Reducir movimiento',
          value: controller.reducedMotion,
          onChanged: controller.setReducedMotion,
        ),
      ),
      const SizedBox(height: _rowGap),
      _SettingRow(
        title: 'Modo',
        subtitle: 'Modern también tiene una versión clara',
        trailing: Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            for (final (mode, label) in _modes)
              ModernPillChip(
                label: label,
                selected: controller.themeMode == mode,
                onTap: () => controller.setThemeMode(mode),
              ),
          ],
        ),
      ),
    ],
  );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String title, subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Cristal.ui(15, weight: 600, color: c.text)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Cristal.ui(13, weight: 500, color: c.text2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          trailing,
        ],
      ),
    );
  }
}
