import 'package:flutter/material.dart';

import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';
import 'package:aurora_music/features/studio/presentation/studio_navigation.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

/// Slush top bar.
/// Barra superior Slush.
Widget slushTitleBar(
  StudioTitleBar bar,
  BuildContext context,
  BoxConstraints constraints,
  bool largeText,
) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    height: largeText ? 60 : 52,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(color: colors.surface, border: null),
    child: Row(
      children: [
        GestureDetector(
          onPanStart: (_) => WindowControls.invoke('drag'),
          onDoubleTap: () => WindowControls.invoke('maximize'),
          child: Row(
            children: [
              const _ModernLogo(),
              const SizedBox(width: 8),
              if (constraints.maxWidth > (largeText ? 450 : 400))
                Text(
                  'Aurora',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.18,
                    color: colors.onSurface,
                  ),
                ),
            ],
          ),
        ),
        if (constraints.maxWidth > 850 && !largeText) ...[
          const SizedBox(width: 16),
          SizedBox(
            height: 14,
            child: VerticalDivider(color: colors.surfaceContainerHighest),
          ),
          const SizedBox(width: 12),
          for (final item in [
            (2, 'Biblioteca'),
            (4, 'Modo Vinilo'),
            (6, 'Estudio Analógico'),
          ]) ...[
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => bar.onNavigate(item.$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  item.$2,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
        // Empty bar area: dragging moves the window, double-click maximises.
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => WindowControls.invoke('drag'),
            onDoubleTap: () => WindowControls.invoke('maximize'),
            child: const SizedBox.expand(),
          ),
        ),
        if (constraints.maxWidth > 700 && !largeText)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: bar.onSession ?? () => bar.onNavigate(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: bar.activeSession
                    ? Tracky.mint
                    : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    StudioSymbols.wifiTethering,
                    size: 14,
                    color: bar.activeSession ? Tracky.navy : colors.outline,
                  ),
                  const SizedBox(width: 4),
                  StudioStamp(
                    bar.sessionText,
                    color: bar.activeSession ? Tracky.navy : null,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.circle,
                    size: 6,
                    color: bar.activeSession ? Tracky.navy : colors.outline,
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(width: 16),
        Builder(
          builder: (ctx) => IconButton.filled(
            tooltip: 'Perfil y ajustes',
            style: IconButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              minimumSize: const Size(32, 32),
              padding: bar.avatar == null
                  ? const EdgeInsets.all(6)
                  : EdgeInsets.zero,
            ),
            onPressed: () => bar.profile(ctx),
            icon: bar.profileGlyph(32, 18),
          ),
        ),
        if (WindowControls.supported) ...[
          const SizedBox(width: 12),
          for (final item in [
            ('minimize', StudioSymbols.minimize, 'Minimizar'),
            (
              'maximize',
              StudioSymbols.checkBoxOutlineBlank,
              'Maximizar o restaurar',
            ),
            ('close', StudioSymbols.close, 'Cerrar ventana'),
          ])
            IconButton(
              tooltip: item.$3,
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                if (!await WindowControls.invoke(item.$1) && context.mounted) {
                  showStudioPending(context, 'Control de ventana Windows');
                }
              },
              icon: Icon(item.$2, size: 15),
            ),
        ],
      ],
    ),
  );
}

/// Modern logo: navy circle with a play symbol.
class _ModernLogo extends StatelessWidget {
  const _ModernLogo();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(color: Tracky.navy, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: 32,
      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
    ),
  );
}
