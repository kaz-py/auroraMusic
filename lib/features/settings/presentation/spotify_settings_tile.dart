import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/domain/auth_service.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';

class SpotifySettingsTile extends StatefulWidget {
  const SpotifySettingsTile({
    super.key,
    required this.controller,
    this.onConnected,
  });

  final AppController controller;
  final VoidCallback? onConnected;

  @override
  State<SpotifySettingsTile> createState() => _SpotifySettingsTileState();
}

class _SpotifySettingsTileState extends State<SpotifySettingsTile> {
  bool _busy = false;
  bool _authorizing = false;
  String? _error;
  SpotifyConnect get _spotify => widget.controller.spotifyConnect;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      await _spotify.session.restore();
      if (mounted) setState(() {});
    } on Exception {
      if (mounted) {
        setState(() => _error = 'No se pudo leer la sesión de Spotify.');
      }
    }
  }

  @override
  void dispose() {
    if (_authorizing) _spotify.session.cancelLogin();
    super.dispose();
  }

  Future<void> _change(bool enabled, {bool disconnect = false}) async {
    if (_busy) return;
    final controller = widget.controller;
    final session = _spotify.session;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (enabled) {
        await session.restore();
        if (!mounted) return;
        if (!session.connected) {
          final id = session.clientId.isNotEmpty
              ? session.clientId
              : await showDialog<String>(
                  context: context,
                  builder: (_) => const _ClientIdDialog(),
                );
          if (id == null || !mounted) return;
          setState(() => _authorizing = true);
          await session.connect(id);
          if (!mounted) return;
          setState(() => _authorizing = false);
        }
        if (controller.spotifyEnabled) {
          await _spotify.checkAccount();
          if (mounted) widget.onConnected?.call();
          return;
        }
      }
      try {
        await controller.setSpotifyEnabled(enabled, disconnect: disconnect);
      } on Exception {
        if (enabled || !_spotify.startedHere || !mounted) rethrow;
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('No se pudo pausar Spotify'),
            content: const Text(
              'Puede seguir sonando en otro dispositivo. ¿Cambiar a YouTube Music de todos modos?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Cambiar'),
              ),
            ],
          ),
        );
        if (leave == true && mounted) {
          await controller.setSpotifyEnabled(
            false,
            disconnect: disconnect,
            leavePlaying: true,
          );
        }
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error) {
          SpotifyException() => error.message,
          AuthException() => error.message,
          _ =>
            'No se pudo conectar con Spotify. Revisa tu conexión e inténtalo otra vez.',
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _authorizing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.controller.spotifyEnabled;
    final jam = widget.controller.jamPlaybackActive;
    final linked = _spotify.session.connected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Usar Spotify por defecto'),
          subtitle: Text(
            jam
                ? 'Sal de la Jam para cambiar de servicio.'
                : enabled
                ? 'Búsqueda y reproducción con Spotify Connect.'
                : 'Ahora usas YouTube Music. Spotify requiere Premium y un dispositivo Connect.',
          ),
          value: enabled,
          onChanged: _busy || jam ? null : _change,
        ),
        if (_busy && (_authorizing || linked)) const LinearProgressIndicator(),
        if (_authorizing)
          TextButton(
            onPressed: _spotify.session.cancelLogin,
            child: const Text('Cancelar inicio de sesión'),
          ),
        if (linked && !_busy)
          TextButton.icon(
            onPressed: () => _change(false, disconnect: true),
            icon: const Icon(Icons.link_off),
            label: const Text('Desconectar Spotify'),
          ),
        if (!linked && enabled && !_busy)
          FilledButton(
            onPressed: () => _change(true),
            child: const Text('Volver a conectar Spotify'),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}

class _ClientIdDialog extends StatefulWidget {
  const _ClientIdDialog();

  @override
  State<_ClientIdDialog> createState() => _ClientIdDialogState();
}

class _ClientIdDialogState extends State<_ClientIdDialog> {
  final _id = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Conectar Spotify'),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'En Spotify for Developers, registra esta dirección de redirección para tu aplicación Web API:',
        ),
        const SizedBox(height: 8),
        const SelectableText(SpotifyConnect.redirect),
        const SizedBox(height: 20),
        TextField(
          controller: _id,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Client ID',
            helperText: 'No introduzcas el Client Secret.',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _id.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _id.text.trim()),
        child: const Text('Continuar en Spotify'),
      ),
    ],
  );
}
