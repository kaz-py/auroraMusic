import 'package:flutter/material.dart';

import 'package:aurora_music/features/playback/application/equalizer_controller.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_switch.dart';

const _pillRadius = 22.0;

/// Title of the board with the power switch, A/B and preset actions.
class ModernEqHeader extends StatelessWidget {
  const ModernEqHeader({super.key, required this.data});

  final EqualizerPageData data;

  EqualizerController get _eq => data.controller.eq;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final eq = _eq;
    final supported = eq.supported;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Ecualizador',
                style: Cristal.ui(
                  44,
                  weight: 800,
                  color: c.text,
                  tracking: -.03,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              supported
                  ? 'Arrastrá una banda o elegila para ajustarla con precisión.'
                  : 'Este dispositivo no ofrece un ecualizador compatible.',
              style: Cristal.ui(16, weight: 500, color: c.text2, height: 1.4),
            ),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IgnorePointer(
                  ignoring: !supported,
                  child: ModernSwitch(
                    label: 'Ecualizador encendido',
                    value: eq.enabled,
                    onChanged: eq.setEnabled,
                  ),
                ),
                const SizedBox(width: 10),
                Text('Encendido', style: Cristal.ui(14, color: c.text)),
              ],
            ),
            Tooltip(
              message: 'Compara con y sin ecualizador sin perder el ajuste',
              child: Semantics(
                toggled: eq.bypass,
                child: ModernOutlineButton(
                  label: 'A/B sin EQ',
                  primary: eq.bypass,
                  radius: _pillRadius,
                  onPressed: supported && eq.enabled
                      ? () => eq.setBypass(!eq.bypass)
                      : null,
                ),
              ),
            ),
            _presetMenu(context),
            ModernOutlineButton(
              label: 'Guardar preset',
              radius: _pillRadius,
              onPressed: supported ? data.onSave : null,
            ),
            _moreMenu(c),
          ],
        ),
      ],
    );
  }

  Widget _presetMenu(BuildContext context) {
    final c = Cristal.of(context);
    final eq = _eq;
    return PopupMenuButton<int>(
      tooltip: 'Elegir preset',
      enabled: eq.supported,
      position: PopupMenuPosition.under,
      onSelected: (i) {
        eq.applyPreset(eq.presets[i]);
        data.onEngage();
      },
      itemBuilder: (_) => [
        for (final (i, preset) in eq.presets.indexed)
          CheckedPopupMenuItem(
            value: i,
            checked: eq.presetName == preset.name,
            child: Text(preset.name),
          ),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_pillRadius),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                'Preset: ${eq.presetName ?? 'Personalizado'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(15, weight: 700, color: c.text),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.keyboard_arrow_down, size: 18, color: c.text),
          ],
        ),
      ),
    );
  }

  Widget _moreMenu(Cristal c) => PopupMenuButton<VoidCallback>(
    tooltip: 'Importar o exportar presets',
    icon: Icon(Icons.more_horiz, size: 20, color: c.text2),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: data.onImport,
        child: const Text('Importar presets'),
      ),
      PopupMenuItem(
        value: data.onExport,
        child: const Text('Exportar presets'),
      ),
      for (final preset in _eq.userPresets)
        PopupMenuItem(
          value: () => _eq.deletePreset(preset.name),
          child: Text('Eliminar preset ${preset.name}'),
        ),
    ],
  );
}
