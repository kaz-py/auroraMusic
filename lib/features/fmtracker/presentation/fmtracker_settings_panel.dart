import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/application/scrobbler.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';

class FmTrackerSettingsPanel extends StatefulWidget {
  const FmTrackerSettingsPanel({super.key, required this.service});
  final FmTrackerService service;
  @override
  State<FmTrackerSettingsPanel> createState() => _State();
}

class _State extends State<FmTrackerSettingsPanel> {
  final _input = TextEditingController();
  bool _device = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _open(String path) async {
    final url = Uri.https('fm.elisiei.cc', path);
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // The user can still open the verification page manually.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Abre $url en el navegador.')));
    }
  }

  static String _tracking(Scrobbler sc) {
    final t = sc.tracking;
    if (t == null) return 'Ahora mismo no se sigue ninguna pista.';
    final need = sc.trackingThreshold;
    final state = sc.trackingCounted
        ? sc.lastError == null
              ? 'contada'
              : 'sin confirmar'
        : need == null
        ? 'demasiado corta para contar'
        : 'contará tras ${need.inSeconds} s escuchados';
    return 'Siguiendo: ${t.title} — ${t.artist} ($state).';
  }

  static String _ago(DateTime at) {
    final d = DateTime.now().difference(at);
    return d.inMinutes < 1 ? 'hace unos segundos' : 'hace ${d.inMinutes} min';
  }

  Future<void> _connect() async {
    final value = _input.text;
    _input.clear();
    await widget.service.connect(value, device: _device);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.service,
    builder: (context, _) {
      final s = widget.service;
      final working = s.status == FmStatus.working;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'FMTracker guarda tu historial cuando activas el envío. Comparte '
            'artista, título, álbum, duración, hora de inicio y lo que suena ahora. '
            'La visibilidad depende de tu perfil. El token se guarda en el almacén seguro del sistema.',
          ),
          if (s.secureUnavailable) ...[
            const SizedBox(height: 8),
            const Text(
              'Este sistema no ofrece almacenamiento seguro para la sesión: '
              'FMTracker no está disponible.',
            ),
          ],
          if (s.connected && !s.authorized)
            const Text(
              'Para usar recomendaciones y perfiles privados, vuelve a conectar con OAuth.',
            ),
          if (s.needsEnable) ...[
            const SizedBox(height: 8),
            const Text(
              'Cuenta conectada, pero el interruptor está apagado: no se envía '
              'ninguna escucha. Actívalo para empezar a publicar.',
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: isBrasa(context) ? Brasa.cream : null,
            activeThumbColor: isBrasa(context) ? Brasa.void_ : null,
            title: const Text('Enviar mi historial a FMTracker'),
            subtitle: Text(
              s.connected
                  ? 'Cuenta: ${s.username ?? '—'}. Al apagarlo se borra la cola pendiente.'
                  : 'Conecta tu cuenta para poder activarlo.',
            ),
            value: s.enabled,
            onChanged: !s.connected || s.secureUnavailable || working
                ? null
                : (v) => s.setEnabled(v),
          ),
          if (!s.hasSession && !working) ...[
            Text(
              _device
                  ? 'Para recomendaciones y perfiles privados, registra una aplicación en FMTracker sin URI de redirección y copia su ID público.'
                  : 'Crea un token de reproductor en los ajustes de FMTracker. Sirve para enviar escuchas y consultar perfiles públicos.',
            ),
            TextButton(
              onPressed: () => _open('/'),
              child: const Text('Abrir FMTracker'),
            ),
            TextField(
              controller: _input,
              obscureText: !_device,
              enableSuggestions: false,
              autocorrect: false,
              enabled: !s.secureUnavailable,
              decoration: InputDecoration(
                labelText: _device
                    ? 'ID público de aplicación'
                    : 'Token de reproductor',
              ),
              onSubmitted: (_) => _connect(),
            ),
            const SizedBox(height: 8),
          ],
          if (s.deviceCode case final code?) ...[
            const Text(
              'Introduce este código en FMTracker y autoriza el acceso:',
            ),
            SelectableText(
              code,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            FilledButton(
              onPressed: () => _open('/oauth/device'),
              child: const Text('Autorizar en FMTracker'),
            ),
            TextButton(
              onPressed: s.cancelAuthorization,
              child: const Text('Cancelar'),
            ),
          ] else if (working)
            const LinearProgressIndicator(),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!s.hasSession && !working) ...[
                FilledButton.icon(
                  onPressed: s.secureUnavailable ? null : _connect,
                  icon: const Icon(Icons.login),
                  label: Text(_device ? 'Obtener código' : 'Conectar'),
                ),
                TextButton(
                  onPressed: () {
                    _input.clear();
                    setState(() => _device = !_device);
                  },
                  child: Text(
                    _device
                        ? 'Usar token de reproductor'
                        : 'Usar OAuth con código',
                  ),
                ),
              ],
              if (s.hasSession || s.pending > 0)
                OutlinedButton.icon(
                  onPressed: working ? null : s.signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Desconectar y borrar sesión y cola'),
                ),
            ],
          ),
          if (s.message != null) ...[
            const SizedBox(height: 8),
            Text(s.message!),
          ],
          if (s.active) ...[
            const SizedBox(height: 12),
            Text(_tracking(s.scrobbler)),
            const SizedBox(height: 4),
            Text(
              s.scrobbler.lastSentAt == null
                  ? 'Aún no se ha enviado ninguna escucha en esta sesión.'
                  : 'Enviadas esta sesión: ${s.scrobbler.sentCount}. '
                        'Último envío: ${_ago(s.scrobbler.lastSentAt!)}.',
            ),
            if (s.scrobbler.lastError != null) ...[
              const SizedBox(height: 4),
              Text('Último error: ${s.scrobbler.lastError}'),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: working ? null : s.scrobbler.flush,
              icon: const Icon(Icons.sync),
              label: const Text('Enviar pendientes ahora'),
            ),
          ],
          if (s.pending > 0) ...[
            const SizedBox(height: 8),
            Text('${s.pending} escuchas pendientes de enviar.'),
          ],
        ],
      );
    },
  );
}
