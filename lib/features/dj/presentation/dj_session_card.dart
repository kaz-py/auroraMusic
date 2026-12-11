import 'package:flutter/material.dart';
import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/dj/application/dj_modes.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/widgets/slush_decor.dart';

/// Entrada única del DJ: estado «DJ activo», modo, iniciar y detener. Todo el
/// trabajo (cola infinita, perfil, coherencia, YouTube) es del controlador.
class DjSessionCard extends StatefulWidget {
  const DjSessionCard({super.key, required this.controller});
  final AppController controller;

  @override
  State<DjSessionCard> createState() => _DjSessionCardState();
}

class _DjSessionCardState extends State<DjSessionCard> {
  bool _starting = false;
  bool _failed = false;

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _failed = false;
    });
    final c = widget.controller;
    final ok = await c.startDjSession(
      includeDiscovery: c.personalDjIncludeDiscovery,
    );
    if (mounted) {
      setState(() {
        _starting = false;
        _failed = !ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final theme = Theme.of(context);
      final active = c.personalDjActive;
      final jam = c.jamPlaybackActive;
      final brasa = isBrasa(context);
      final next = c.personalDjNextReason;
      final note = jam
          ? 'Hay una Jam en curso: el DJ queda en pausa hasta que termine.'
          : _failed && !active
          ? 'No hay con qué empezar: añade música a tu biblioteca, busca una canción o revisa tu conexión.'
          : null;
      final slush = isSlush(context);
      final card = Card(
        key: const ValueKey('dj-session-card'),
        margin: slush
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(
                vertical: brasa
                    ? 0
                    : isModern(context)
                    ? 24
                    : 12,
              ),
        color: brasa
            ? Colors.transparent
            : slush
            ? context.slush.paper
            : theme.colorScheme.surfaceContainerLow,
        clipBehavior: brasa ? Clip.antiAlias : Clip.none,
        child: Container(
          decoration: brasa
              ? const BoxDecoration(gradient: Brasa.banner)
              : null,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      active ? Icons.graphic_eq : Icons.auto_awesome_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        active
                            ? 'DJ activo · ${c.djMode.label}'
                            : 'DJ detenido',
                        key: const ValueKey('dj-status'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (isModern(context))
                      ModernBadge(
                        active ? 'ACTIVO' : 'DETENIDO',
                        tone: active ? ModernTone.mint : ModernTone.butter,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                active
                    ? (next == null
                          ? 'La cola no termina: el DJ sigue sumando canciones.'
                          : 'A continuación: $next')
                    : 'Empieza una sesión sin fin con tu perfil, tus favoritos y recomendaciones de YouTube.',
                style: TextStyle(
                  color: brasa
                      ? Brasa.cream
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in DjMode.values)
                    if (slush)
                      SlushChip(
                        mode.label,
                        selected: c.djMode == mode,
                        color: Slush.mint,
                        onTap: () => c.setDjMode(mode),
                      )
                    else
                      ChoiceChip(
                        label: Text(mode.label),
                        selected: c.djMode == mode,
                        onSelected: (_) => c.setDjMode(mode),
                        showCheckmark: !isModern(context) && !brasa,
                        side: isModern(context) || brasa
                            ? BorderSide.none
                            : null,
                        shape: brasa ? const StadiumBorder() : null,
                        backgroundColor: brasa ? Brasa.graphite : null,
                        selectedColor: brasa
                            ? Brasa.cream
                            : isModern(context)
                            ? Tracky.navy
                            : null,
                        labelStyle: brasa
                            ? TextStyle(
                                color: c.djMode == mode
                                    ? Colors.black
                                    : Brasa.cream,
                                fontWeight: FontWeight.w600,
                              )
                            : isModern(context) && c.djMode == mode
                            ? const TextStyle(color: Colors.white)
                            : null,
                      ),
                ],
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Incluir novedades de YouTube'),
                subtitle: Text(
                  'Hasta 2 búsquedas por recarga, guiadas por tu perfil.',
                  style: brasa ? const TextStyle(color: Brasa.cream) : null,
                ),
                value: c.personalDjIncludeDiscovery,
                onChanged: c.setPersonalDjIncludeDiscovery,
              ),
              FilledButton.icon(
                key: const ValueKey('dj-toggle'),
                style: slush
                    ? FilledButton.styleFrom(
                        minimumSize: const Size(0, SlushControl.bar),
                      )
                    : null,
                onPressed: _starting || jam
                    ? null
                    : active
                    ? c.stopPersonalDj
                    : _start,
                icon: _starting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        active ? Icons.stop_circle_outlined : Icons.play_circle,
                      ),
                label: Text(
                  _starting
                      ? 'Preparando el DJ…'
                      : active
                      ? 'Detener DJ'
                      : 'Iniciar DJ',
                ),
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    note,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              if (active && c.personalDjError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'El DJ seguirá con tu biblioteca: ${c.personalDjError}',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      );
      if (!slush) return card;
      final p = context.slush;
      final hot = active && theme.brightness == Brightness.dark;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: SlushSpacing.s12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SlushRadius.r24),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: hot ? Slush.mint : p.shadow,
                      offset: SlushElevation.card.offset,
                    ),
                  ]
                : const [],
          ),
          child: card,
        ),
      );
    },
  );
}
