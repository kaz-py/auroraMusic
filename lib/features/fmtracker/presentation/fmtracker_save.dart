import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/data/fmtracker_client.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_settings_panel.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

void offerFmTrackerSave(
  BuildContext context,
  FmTrackerService service,
  Track track,
  String message,
) {
  final navigator = Navigator.of(context);
  showUndoSnackBar(
    ScaffoldMessenger.maybeOf(context),
    Text(message),
    label: 'FMTracker',
    onAction: () {
      if (navigator.mounted) {
        showFmTrackerSave(navigator.context, service, track);
      }
    },
  );
}

Future<void> showFmTrackerSave(
  BuildContext context,
  FmTrackerService service,
  Track track,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await showDialog<String>(
    context: context,
    builder: (_) => ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (service.connected) return _SaveDialog(service, track);
        return AlertDialog(
          scrollable: true,
          title: const Text('Conectar FMTracker'),
          content: SizedBox(
            width: 400,
            child: FmTrackerSettingsPanel(service: service),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        );
      },
    ),
  );
  if (result != null && messenger != null && messenger.mounted) {
    showUndoSnackBar(messenger, Text(result));
  }
}

class _SaveDialog extends StatefulWidget {
  const _SaveDialog(this.service, this.track);
  final FmTrackerService service;
  final Track track;

  @override
  State<_SaveDialog> createState() => _SaveDialogState();
}

class _SaveDialogState extends State<_SaveDialog> {
  final _password = TextEditingController();
  FmSong? _song;
  String? _error;
  bool _playlist = false;
  bool _saving = false;
  List<FmPlaylist> _lists = const [];
  Completer<FmPlaylist?>? _selection;

  @override
  void initState() {
    super.initState();
    _lookup();
  }

  @override
  void dispose() {
    _selection?.complete(null);
    _password.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    try {
      final song = await widget.service.librarySong(widget.track);
      if (mounted) setState(() => _song = song);
    } on FmTrackerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<FmPlaylist?> _choose(List<FmPlaylist> lists) {
    if (!mounted) return Future.value();
    final selection = Completer<FmPlaylist?>();
    setState(() {
      _lists = lists;
      _selection = selection;
    });
    return selection.future;
  }

  void _select(FmPlaylist? list) {
    _selection?.complete(list);
    setState(() => _selection = null);
  }

  Future<void> _save() async {
    final song = _song;
    if (song == null || _saving) return;
    if (_playlist && _password.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña de FMTracker.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final String message;
      if (_playlist) {
        final pending = widget.service.addToPlaylist(
          song,
          _password.text,
          _choose,
        );
        _password.clear();
        final name = await pending;
        if (name == null) {
          if (mounted) Navigator.pop(context);
          return;
        }
        message = 'Añadida a «$name» en FMTracker';
      } else {
        await widget.service.setLoved(song, !song.loved);
        message = song.loved
            ? 'Quitada de Me gusta de FMTracker'
            : 'Añadida a Me gusta de FMTracker';
      }
      if (mounted) Navigator.pop(context, message);
    } on FmTrackerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    final theme = Theme.of(context);
    if (_selection != null) {
      return AlertDialog(
        title: const Text('Playlists de FMTracker'),
        content: _lists.isEmpty
            ? const Text(
                'Crea una playlist en FMTracker para añadir canciones.',
              )
            : SizedBox(
                width: 360,
                height: 360,
                child: ListView.builder(
                  itemCount: _lists.length,
                  itemBuilder: (_, index) {
                    final list = _lists[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        list.hasTrack ? Icons.check : Icons.playlist_add,
                      ),
                      title: Text(list.title),
                      subtitle: list.hasTrack
                          ? const Text('Ya está en esta lista')
                          : null,
                      enabled: !list.hasTrack,
                      onTap: () => _select(list),
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => _select(null),
            child: const Text('Cancelar'),
          ),
        ],
      );
    }
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Guardar en FMTracker'),
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.track.title, style: theme.textTheme.titleMedium),
              Text(widget.track.artist, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              if (_saving || (song == null && _error == null))
                const LinearProgressIndicator()
              else if (song != null && _playlist) ...[
                Text(
                  'FMTracker requiere iniciar sesión como ${song.user} para editar playlists. '
                  'La contraseña solo se envía a FMTracker y no se guarda.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  autofocus: true,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña de FMTracker',
                  ),
                  onSubmitted: (_) => _save(),
                ),
              ] else if (song != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    song.loved ? Icons.favorite : Icons.favorite_border,
                  ),
                  title: Text(song.loved ? 'Quitar de Me gusta' : 'Me gusta'),
                  onTap: _save,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.playlist_add),
                  title: const Text('Añadir a playlist'),
                  onTap: () => setState(() {
                    _playlist = true;
                    _error = null;
                  }),
                ),
              ],
              if (_error != null)
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          if (_playlist)
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Ver playlists'),
            ),
          if (song == null && _error != null)
            TextButton(
              onPressed: () {
                setState(() => _error = null);
                _lookup();
              },
              child: const Text('Reintentar'),
            ),
        ],
      ),
    );
  }
}
