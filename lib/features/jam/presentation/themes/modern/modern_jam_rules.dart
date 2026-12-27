import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/presentation/jam_host_settings.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';
import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_switch.dart';

/// Bounds of the guest limit slider (guests, host not counted).
const _minGuests = 1.0, _maxGuests = 15.0;

/// Host rules of the Jam as outlined switches: guest control, approval, votes,
/// autoplay, access, size limit and the code rotation.
class ModernJamRules extends StatelessWidget {
  const ModernJamRules({super.key, required this.jam});
  final JamController jam;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    final s = jam.service;
    final r = s.rules;
    Widget rule(
      String title,
      String sub,
      bool value,
      Future<void> Function(bool) set,
    ) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Cristal.ui(14, weight: 700, color: pal.text),
                ),
                const SizedBox(height: 2),
                Text(sub, style: Cristal.ui(12, weight: 500, color: pal.text2)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ModernSwitch(
            label: title,
            value: value,
            onChanged: (v) => jamGuard(context, () => set(v)),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ModernJamHeading('Ajustes de la Jam', size: 18),
        const SizedBox(height: 4),
        rule(
          'Permitir que otros cambien lo que suena',
          'Los invitados podrán pausar y saltar. Si no, solo añaden '
              'canciones.',
          jamGuestsControl(s),
          (v) async => jamSetGuestsControl(jam, v),
        ),
        rule(
          'Aprobar sugerencias',
          'Lo que añadan los invitados espera tu visto bueno.',
          r.approve,
          (v) => s.setRules(r.copyWith(approve: v)),
        ),
        rule(
          'Votos',
          'Pueden votar canciones y proponer saltar la que suena.',
          r.votes,
          (v) => s.setRules(r.copyWith(votes: v)),
        ),
        rule(
          'Autoplay de la Jam',
          'Apagado: solo suena lo que añade la gente. Encendido: si la cola '
              'se queda corta, Aurora añade música que le guste al grupo.',
          r.autoplay,
          (v) => s.setRules(r.copyWith(autoplay: v)),
        ),
        rule(
          'Aceptar nuevas personas',
          'Apágalo para cerrar el acceso sin terminar la Jam.',
          r.open,
          (v) => s.setRules(r.copyWith(open: v)),
        ),
        const SizedBox(height: 8),
        Text(
          'Límite de personas: ${r.maxGuests + 1}',
          style: Cristal.ui(14, weight: 700, color: pal.text),
        ),
        Slider(
          min: _minGuests,
          max: s.isRemote ? 14 : _maxGuests,
          divisions: ((s.isRemote ? 14 : _maxGuests) - _minGuests).round(),
          label: '${r.maxGuests + 1}',
          semanticFormatterCallback: (v) => '${v.round() + 1} personas',
          value: r.maxGuests.toDouble(),
          onChanged: (v) => s.setRules(r.copyWith(maxGuests: v.round())),
        ),
        if (s.isRemote)
          Align(
            alignment: Alignment.centerLeft,
            child: ModernOutlineButton(
              label: 'Cambiar código',
              icon: Icons.autorenew,
              height: 40,
              onPressed: () => jamGuard(context, () async {
                if (await jamConfirm(
                  context,
                  'Cambiar el código',
                  'El código y el QR anteriores dejarán de funcionar.',
                  'Cambiar código',
                )) {
                  await s.rotateCode();
                }
              }),
            ),
          ),
      ],
    );
  }
}
