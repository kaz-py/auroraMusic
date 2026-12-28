/// Barra superior de escritorio del tema Modern: fina y transparente sobre el
/// aura (arrastre de ventana, búsqueda, chip de Jam, perfil y controles de
/// ventana). Dueño: tema Modern.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_glyph.dart';
import 'package:aurora_music/shared/widgets/studio_components.dart';

/// Search shortcut chip shown when the shortcut service gives no label.
const String kModernSearchShortcut = 'Ctrl K';

class ModernTopBar extends StatelessWidget {
  const ModernTopBar({
    super.key,
    required this.onNavigate,
    required this.sessionText,
    this.activeSession = false,
    this.onSession,
    this.searchController,
    this.searchFocus,
    this.onSearch,
    this.onSearchChanged,
    this.searchHint = kModernSearchShortcut,
    this.onBack,
    this.onForward,
    this.canGoBack = false,
    this.canGoForward = false,
  });

  /// Shell history: the arrows are disabled when there is nowhere to go.
  final VoidCallback? onBack, onForward;
  final bool canGoBack, canGoForward;

  final ValueChanged<int> onNavigate;
  final String sessionText;
  final bool activeSession;
  final VoidCallback? onSession;

  /// Sin controlador no hay campo de búsqueda (la página Buscar tiene el suyo).
  final TextEditingController? searchController;
  final FocusNode? searchFocus;
  final ValueChanged<String>? onSearch, onSearchChanged;

  /// Atajo de enfocar la búsqueda, como pista en el campo.
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    return LayoutBuilder(
      builder: (context, box) {
        final showJam = box.maxWidth > 700 && !largeText;
        final drag = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => WindowControls.invoke('drag'),
          onDoubleTap: () => WindowControls.invoke('maximize'),
          child: const SizedBox.expand(),
        );
        // The search field is centred; it yields to the side clusters.
        final searchWidth = (box.maxWidth - 2 * _kSideCluster).clamp(
          0.0,
          _kSearchWidth,
        );
        final showSearch = searchController != null && searchWidth >= 240;
        return SizedBox(
          height: largeText ? 76 : _kBarHeight,
          child: Stack(
            children: [
              Positioned.fill(child: drag),
              if (showSearch)
                Positioned(
                  left: (box.maxWidth - searchWidth) / 2,
                  top: 12,
                  width: searchWidth,
                  child: _SearchPill(
                    controller: searchController!,
                    focus: searchFocus,
                    onSearch: onSearch,
                    onChanged: onSearchChanged,
                    hint: searchHint.isEmpty
                        ? kModernSearchShortcut
                        : searchHint,
                  ),
                ),
              Positioned(
                left: 24,
                top: 12,
                bottom: 0,
                child: Row(
                  children: [
                    _BarButton(
                      ModernGlyphs.back,
                      'Atrás',
                      canGoBack ? onBack : null,
                    ),
                    const SizedBox(width: 4),
                    _BarButton(
                      ModernGlyphs.forward,
                      'Adelante',
                      canGoForward ? onForward : null,
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 16,
                top: 12,
                bottom: 0,
                child: Row(
                  children: [
                    if (showJam)
                      _JamChip(
                        text: sessionText,
                        active: activeSession,
                        onTap: onSession ?? () => onNavigate(9),
                      ),
                    if (WindowControls.supported) ...[
                      if (showJam)
                        Container(
                          width: 1,
                          height: 24,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          color: c.border,
                        ),
                      for (final (i, item) in const [
                        ('minimize', ModernGlyphs.minimize, 'Minimizar', 16.0),
                        (
                          'maximize',
                          ModernGlyphs.maximize,
                          'Maximizar o restaurar',
                          14.0,
                        ),
                        ('close', ModernGlyphs.close, 'Cerrar ventana', 16.0),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        _BarButton(
                          item.$2,
                          item.$3,
                          () async {
                            if (!await WindowControls.invoke(item.$1) &&
                                context.mounted) {
                              showStudioPending(
                                context,
                                'Control de ventana Windows',
                              );
                            }
                          },
                          extent: 36,
                          size: item.$4,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Width of the centred search field and room kept for the side clusters.
const double _kSearchWidth = 560;
const double _kSideCluster = 250;

/// Board height of the bar: 12 px of top padding included.
const double _kBarHeight = 64;

/// Square icon button of the bar: arrows and window controls.
class _BarButton extends StatelessWidget {
  const _BarButton(
    this.glyph,
    this.label,
    this.onTap, {
    this.extent = 40,
    this.size = 20,
  });

  final ModernGlyphData glyph;
  final String label;
  final VoidCallback? onTap;
  final double extent, size;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: Size.square(extent),
        minimumSize: Size.square(extent),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: ModernGlyph(
        glyph,
        size: size,
        color: onTap == null ? c.text3.withValues(alpha: .6) : c.text2,
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.controller,
    required this.focus,
    required this.onSearch,
    required this.onChanged,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode? focus;
  final ValueChanged<String>? onSearch, onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return ModernGlass(
      radius: 22,
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            const SizedBox(width: 18),
            ModernGlyph(ModernGlyphs.commandSearch, size: 18, color: c.text3),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focus,
                textInputAction: TextInputAction.search,
                onSubmitted: onSearch,
                onChanged: onChanged,
                style: Cristal.ui(15, weight: 500, color: c.text),
                cursorColor: c.accent,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  hintText: 'Buscá una canción, un artista o pegá un enlace',
                  hintStyle: Cristal.ui(15, weight: 500, color: c.text3),
                ),
              ),
            ),
            if (hint.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Text(
                  hint,
                  style: Cristal.mono(12, color: c.text2, tracking: 0),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _JamChip extends StatelessWidget {
  const _JamChip({
    required this.text,
    required this.active,
    required this.onTap,
  });

  final String text;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final color = active ? c.signal : c.text;
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: active ? c.signalBorder : c.border),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ModernGlyph(ModernGlyphs.jam, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cristal.ui(14, weight: 600, color: c.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
