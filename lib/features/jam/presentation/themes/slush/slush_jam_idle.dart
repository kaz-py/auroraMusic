import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/slush/slush_jam_chrome.dart';

/// Jam without a session: create or join, with the same composition.
class SlushJamIdle extends StatelessWidget {
  const SlushJamIdle({
    super.key,
    required this.name,
    required this.code,
    required this.busy,
    required this.message,
    required this.onStart,
    required this.onJoin,
    required this.onScan,
    required this.scanLabel,
  });
  final TextEditingController name, code;
  final bool busy;
  final String? message;
  final VoidCallback onStart, onJoin, onScan;
  final String scanLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final text = Theme.of(context).textTheme;
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SlushJamHero(live: false),
        const SizedBox(height: SlushSpacing.s12),
        const Wrap(
          spacing: SlushSpacing.s8,
          runSpacing: SlushSpacing.s8,
          children: [
            SlushPill('SIN SESIÓN', color: Slush.yellow),
            SlushPill('ESCUCHEN JUNTOS', color: Slush.lilac),
          ],
        ),
        const SizedBox(height: SlushSpacing.s16),
        if (busy) const LinearProgressIndicator(),
        if (message != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: SlushSpacing.s12),
            padding: const EdgeInsets.all(SlushSpacing.s12),
            decoration: slushJamDecoration(
              context,
              Slush.yellow,
              SlushRadius.r16,
            ),
            child: Text(
              message!,
              style: const TextStyle(color: Slush.ink, fontSize: 14),
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(SlushSpacing.s16),
          decoration: slushJamDecoration(
            context,
            Slush.violet,
            SlushRadius.r24,
            shadow: true,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'EMPIEZA UNA JAM',
                style: TextStyle(
                  fontFamily: 'Bricolage Grotesque',
                  fontWeight: FontWeight.w800,
                  fontVariations: [FontVariation('wght', 800)],
                  fontSize: 24,
                  height: 1.2,
                  color: Slush.onViolet,
                ),
              ),
              const SizedBox(height: SlushSpacing.s4),
              const Text(
                'Se crea al instante y te mostramos el QR y el código para invitar.',
                style: TextStyle(
                  color: Slush.onViolet,
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: SlushSpacing.s12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Slush.yellow,
                ).copyWith(side: jamOnVioletButton(context).side),
                onPressed: busy ? null : onStart,
                icon: const Icon(Icons.group_add_outlined, size: 18),
                label: const Text('INICIAR UNA JAM'),
              ),
            ],
          ),
        ),
      ],
    );
    final side = KeyedSubtree(
      key: const ValueKey('jam-idle-side'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(SlushSpacing.s16),
            decoration: slushJamDecoration(
              context,
              slushJamSurface(context, Slush.lilac),
              SlushRadius.r24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Unirme a una Jam', style: text.titleLarge),
                const SizedBox(height: SlushSpacing.s12),
                TextField(
                  controller: name,
                  maxLength: 32,
                  decoration: const InputDecoration(
                    labelText: 'Tu nombre (opcional)',
                  ),
                ),
                TextField(
                  controller: code,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.go,
                  onSubmitted: busy ? null : (_) => onJoin(),
                  decoration: const InputDecoration(
                    labelText: 'Código o enlace de la Jam',
                    hintText: 'Por ejemplo K7M2QX',
                  ),
                ),
                const SizedBox(height: SlushSpacing.s12),
                Wrap(
                  spacing: SlushSpacing.s12,
                  runSpacing: SlushSpacing.s8,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.ink,
                        foregroundColor: p.paper,
                      ),
                      onPressed: busy ? null : onJoin,
                      child: const Text('UNIRME CON CÓDIGO'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onScan,
                      icon: const Icon(Icons.qr_code_scanner, size: 18),
                      label: Text(scanLabel.toUpperCase()),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: SlushSpacing.s16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(SlushSpacing.s16),
            decoration: slushJamDecoration(
              context,
              slushJamSurface(context, Slush.lilac),
              SlushRadius.r24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cómo funciona', style: text.titleLarge),
                const SizedBox(height: SlushSpacing.s12),
                for (final step in const [
                  'Invitados agregan canciones',
                  'Audio sincronizado en cada equipo',
                  'Escanea el QR o usa el código',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: SlushSpacing.s8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_circle, color: p.ink, size: 20),
                        const SizedBox(width: SlushSpacing.s8),
                        Expanded(
                          child: Text(
                            step,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              height: 1.35,
                              color: p.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: SlushSpacing.s16),
          Text(
            'Cada dispositivo usa sus propias fuentes de audio; los archivos locales no se envían.',
            style: TextStyle(fontSize: 12, height: 1.4, color: p.ink2),
          ),
        ],
      ),
    );
    return SlushJamColumns(left: main, right: side);
  }
}
