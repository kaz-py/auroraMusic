import 'package:flutter/material.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_widgets.dart';

/// "Let others change what plays": pause and skip for every guest.
bool jamGuestsControl(JamService s) {
  final guests = s.participants.where((p) => p.role == JamRole.guest);
  return guests.isNotEmpty &&
      guests.every((p) => p.permissions.pause && p.permissions.skip);
}

/// Grants or revokes pause and skip to every guest.
void jamSetGuestsControl(JamController c, bool allow) {
  for (final p in c.service.participants.where(
    (p) => p.role == JamRole.guest,
  )) {
    c.setPermissions(p.id, p.permissions.copyWith(pause: allow, skip: allow));
  }
}

/// Host-only Jam settings: guest control, approval, votes, autoplay, access
/// limit and (online) code rotation.
class JamHostSettings extends StatelessWidget {
  const JamHostSettings({super.key, required this.controller});
  final JamController controller;

  JamController get c => controller;
  JamService get s => c.service;

  @override
  Widget build(BuildContext context) {
    final r = s.rules;
    Widget sw(
      String title,
      String sub,
      bool value,
      Future<void> Function(bool) set,
    ) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
      value: value,
      onChanged: (v) => jamGuard(context, () => set(v)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        jamSectionTitle(context, 'Ajustes de la Jam'),
        sw(
          'Permitir que otros cambien lo que suena',
          'Los invitados podrán pausar y saltar. Si no, solo añaden canciones.',
          jamGuestsControl(s),
          (v) async => jamSetGuestsControl(c, v),
        ),
        sw(
          'Aprobar sugerencias',
          'Lo que añadan los invitados espera tu visto bueno.',
          r.approve,
          (v) => s.setRules(r.copyWith(approve: v)),
        ),
        sw(
          'Votos',
          'Pueden votar canciones y proponer saltar la que suena.',
          r.votes,
          (v) => s.setRules(r.copyWith(votes: v)),
        ),
        sw(
          'Autoplay de la Jam',
          'Apagado: solo suena lo que añade la gente. Encendido: si la cola se queda corta, Aurora añade música que le guste al grupo.',
          r.autoplay,
          (v) => s.setRules(r.copyWith(autoplay: v)),
        ),
        sw(
          'Aceptar nuevas personas',
          'Apágalo para cerrar el acceso sin terminar la Jam.',
          r.open,
          (v) => s.setRules(r.copyWith(open: v)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Límite de personas: ${r.maxGuests + 1}'),
          subtitle: Slider(
            min: 1,
            max: s.isRemote ? 14 : 15,
            divisions: s.isRemote ? 13 : 14,
            label: '${r.maxGuests + 1}',
            semanticFormatterCallback: (v) => '${v.round() + 1} personas',
            value: r.maxGuests.toDouble(),
            onChanged: (v) => s.setRules(r.copyWith(maxGuests: v.round())),
          ),
        ),
        if (s.isRemote)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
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
              icon: const Icon(Icons.autorenew),
              label: const Text('Cambiar código'),
            ),
          ),
      ],
    );
  }
}
