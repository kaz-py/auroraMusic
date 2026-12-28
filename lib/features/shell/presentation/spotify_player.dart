import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_save.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:aurora_music/features/sources/domain/spotify_models.dart';

String spotifyError(Object error) => error is SpotifyMetadataException
    ? error.message
    : 'No se pudo conectar con Spotify. Revisa tu conexión e inténtalo de nuevo.';

class SpotifyPlayer extends StatefulWidget {
  const SpotifyPlayer({
    super.key,
    required this.spotify,
    required this.fmtracker,
  });
  final SpotifyConnect spotify;
  final FmTrackerService? fmtracker;

  @override
  State<SpotifyPlayer> createState() => SpotifyPlayerState();
}

class SpotifyPlayerState extends State<SpotifyPlayer> {
  late final AppLifecycleListener _lifecycle;
  SpotifyPlayback? _state;
  SpotifyConnect get _api => widget.spotify;
  int _generation = 0;
  bool _busy = false;
  Timer? _timer;
  double? _drag;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: refresh,
      onPause: () {
        if (widget.fmtracker?.active != true) _stop();
      },
    );
    refresh();
  }

  void _stop() {
    _timer?.cancel();
    _generation++;
  }

  @override
  void dispose() {
    _stop();
    _observe(null);
    _lifecycle.dispose();
    super.dispose();
  }

  void _error(Object error) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(spotifyError(error))));
  }

  // Only confirmed Connect positions count, never the interpolated slider clock.
  void _observe(SpotifyPlayback? state, {bool suspended = false}) {
    final track = state?.privateSession == true ? null : state?.item?.track;
    widget.fmtracker?.observe(
      track,
      playing: track != null && !suspended && state?.playing == true,
      position: state?.position ?? Duration.zero,
      duration: track?.duration ?? Duration.zero,
    );
  }

  Future<void> refresh() async {
    _stop();
    final generation = _generation;
    try {
      final state = await _api.playback();
      if (!mounted || generation != _generation) return;
      final started =
          _state?.playing != true || _state?.item?.uri != state?.item?.uri;
      _observe(state);
      setState(() {
        _state = state;
        _position = state?.position ?? Duration.zero;
      });
      if (state == null || !state.playing) {
        if (widget.fmtracker?.active == true) {
          _timer = Timer(const Duration(seconds: 20), refresh);
        }
        return;
      }
      final duration = state.item?.track?.duration ?? Duration.zero;
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() => _position += const Duration(seconds: 1));
        // Report Now Playing early, then stay below the scrobbler's 15 s cap.
        final interval = widget.fmtracker?.active == true
            ? (started ? 4 : 10)
            : 20;
        if (timer.tick >= interval ||
            duration > Duration.zero && _position >= duration) {
          refresh();
        }
      });
    } on Exception catch (error) {
      if (mounted && generation == _generation) {
        _observe(_state, suspended: true);
        _error(error);
      }
    }
  }

  Future<String?> _pick() async {
    final devices = await _api.devices();
    if (!mounted) return null;
    return showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Spotify Connect'),
        children: [
          if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Text(
                'No hay dispositivos disponibles. Abre Spotify en el teléfono o el ordenador, inicia la reproducción y vuelve a intentarlo.',
              ),
            ),
          for (final device in devices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, device.id),
              child: ListTile(
                leading: Icon(
                  device.active ? Icons.speaker : Icons.speaker_outlined,
                ),
                title: Text(device.name),
                selected: device.active,
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _command(Future<void> Function() action) async {
    if (_busy) return;
    _stop();
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      // Connect acknowledges a command before publishing the updated state.
      _timer = Timer(const Duration(milliseconds: 600), refresh);
    } on Exception catch (error) {
      if (mounted) {
        _observe(_state, suspended: true);
        _error(error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> chooseDevice() => _command(() async {
    final id = await _pick();
    if (id != null) await _api.transfer(id);
  });

  Future<void> play(
    List<SpotifyMetadataEntity> items,
    int index, {
    String? playlist,
  }) {
    final uris = items.map((item) => item.uri);
    return _start(
      (device) => _api.play(
        uris: uris,
        index: index,
        playlist: playlist,
        deviceId: device,
      ),
    );
  }

  Future<void> _start(Future<void> Function(String?) start) =>
      _command(() async {
        try {
          await start(null);
        } on SpotifyException catch (error) {
          if (error.status != 404 || !mounted) rethrow;
          final id = await _pick();
          if (id != null) await start(id);
        }
      });

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final item = state?.item;
    final duration = item?.track?.duration.inMilliseconds.toDouble() ?? 0;
    final playing = state?.playing == true;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Elegir dispositivo Spotify Connect',
                  onPressed: _busy ? null : chooseDevice,
                  icon: const Icon(Icons.devices),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item?.name ?? 'Spotify Connect',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        state?.device ?? 'Elegir dispositivo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (item?.track case final track?
                    when state?.privateSession != true &&
                        widget.fmtracker?.connected == true)
                  IconButton(
                    tooltip: 'Guardar en FMTracker',
                    icon: const Icon(Icons.library_add_outlined),
                    onPressed: () =>
                        showFmTrackerSave(context, widget.fmtracker!, track),
                  ),
                if (state != null)
                  IconButton(
                    tooltip: 'Anterior',
                    icon: const Icon(Icons.skip_previous),
                    onPressed: _busy
                        ? null
                        : () => _command(() => _api.skip(forward: false)),
                  ),
                IconButton.filled(
                  tooltip: playing ? 'Pausar Spotify' : 'Reproducir en Spotify',
                  onPressed: _busy
                      ? null
                      : () => playing
                            ? _command(_api.pause)
                            : _start((device) => _api.play(deviceId: device)),
                  icon: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                    color: theme.colorScheme.onPrimary,
                  ),
                ),
                if (state != null)
                  IconButton(
                    tooltip: 'Siguiente',
                    icon: const Icon(Icons.skip_next),
                    onPressed: _busy
                        ? null
                        : () => _command(() => _api.skip(forward: true)),
                  ),
              ],
            ),
            if (duration > 0)
              Slider(
                value: (_drag ?? _position.inMilliseconds.toDouble()).clamp(
                  0,
                  duration,
                ),
                max: duration,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _drag = value),
                onChangeEnd: (value) {
                  _drag = null;
                  _command(
                    () => _api.seek(Duration(milliseconds: value.round())),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
