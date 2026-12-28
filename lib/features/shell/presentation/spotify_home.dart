import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/window_controls.dart';
import 'package:aurora_music/features/fmtracker/application/fmtracker_service.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_save.dart';
import 'package:aurora_music/features/fmtracker/presentation/fmtracker_settings_panel.dart';
import 'package:aurora_music/features/online/presentation/online_settings.dart';
import 'package:aurora_music/features/settings/presentation/spotify_settings_tile.dart';
import 'package:aurora_music/features/sources/application/spotify_connect.dart';
import 'package:aurora_music/features/sources/application/spotify_metadata_provider.dart';
import 'package:aurora_music/features/studio/presentation/studio_navigation.dart';
import 'spotify_player.dart';

class SpotifyHome extends ConsumerStatefulWidget {
  const SpotifyHome({super.key});

  @override
  ConsumerState<SpotifyHome> createState() => _SpotifyHomeState();
}

enum _Section {
  search('Buscar', Icons.search),
  playlists('Playlists', Icons.queue_music),
  likes('Me gusta', Icons.favorite_outline),
  settings('Ajustes', Icons.settings_outlined);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _SpotifyHomeState extends ConsumerState<SpotifyHome> {
  late final _controller = ref.read(controllerProvider);
  late final _spotify = _controller.spotifyConnect;
  late final _catalog = SpotifyMetadataProvider(session: _spotify.session);
  final _player = GlobalKey<SpotifyPlayerState>();
  final _query = TextEditingController();
  _Section _section = _Section.playlists;
  SpotifyEntityType _type = SpotifyEntityType.track;
  SpotifyMetadataEntity? _detail;
  String _term = '';
  int _revision = 0;

  @override
  void dispose() {
    _catalog.close();
    _query.dispose();
    super.dispose();
  }

  void _navigate(_Section section) {
    FocusScope.of(context).unfocus();
    setState(() {
      _section = section;
      _detail = null;
    });
  }

  Future<void> _create() async {
    var name = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Nueva playlist privada'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre'),
          onChanged: (value) => name = value,
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _spotify.createPlaylist(result);
      if (mounted) setState(() => _revision++);
    } on Exception catch (error) {
      if (mounted) _notify(context, spotifyError(error));
    }
  }

  Future<SpotifyMetadataPage> _load(int offset) {
    final detail = _detail;
    if (detail != null) return _catalog.trackPage(detail, offset: offset);
    if (_section == _Section.search) {
      return _catalog.search(_term, type: _type, offset: offset);
    }
    return _spotify.library(
      playlists: _section == _Section.playlists,
      offset: offset,
    );
  }

  void _search() {
    FocusScope.of(context).unfocus();
    setState(() {
      _term = _query.text.trim();
      _revision++;
    });
  }

  Widget _searchField() => TextField(
    controller: _query,
    onSubmitted: (_) => _search(),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: 'Buscar en Spotify',
      prefixIcon: PopupMenuButton<SpotifyEntityType>(
        tooltip: 'Tipo de búsqueda',
        icon: Icon(_icon(_type)),
        initialValue: _type,
        onSelected: (type) {
          _type = type;
          _search();
        },
        itemBuilder: (_) => [
          for (final entry in const {
            SpotifyEntityType.track: 'Canciones',
            SpotifyEntityType.artist: 'Artistas',
            SpotifyEntityType.album: 'Álbumes',
            SpotifyEntityType.playlist: 'Playlists',
          }.entries)
            PopupMenuItem(value: entry.key, child: Text(entry.value)),
        ],
      ),
      suffixIcon: IconButton(
        tooltip: 'Buscar en Spotify',
        onPressed: _search,
        icon: const Icon(Icons.search),
      ),
    ),
  );

  Widget _body() {
    final detail = _detail;
    final searching = detail == null && _section == _Section.search;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: Row(
            children: [
              if (detail != null)
                BackButton(onPressed: () => _navigate(_section)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spotify',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      detail?.name ?? _section.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
              if (detail == null && _section == _Section.playlists)
                IconButton(
                  tooltip: 'Crear playlist',
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                ),
              if (_section != _Section.settings)
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: () {
                    setState(() => _revision++);
                    _player.currentState?.refresh();
                  },
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
        ),
        if (searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _searchField(),
          ),
        Expanded(
          child: _section == _Section.settings
              ? ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    SpotifySettingsTile(
                      controller: _controller,
                      onConnected: () {
                        _navigate(_Section.playlists);
                        _player.currentState?.refresh();
                      },
                    ),
                    if (_controller.fmtracker case final tracker?)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('FMTracker'),
                        subtitle: const Text('Escuchas, Me gusta y playlists'),
                        children: [FmTrackerSettingsPanel(service: tracker)],
                      ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Servicios en línea de Aurora'),
                      children: [OnlineSettings(status: _controller.online)],
                    ),
                  ],
                )
              : searching && _term.isEmpty
              ? const _Message('Busca una canción, artista, álbum o playlist.')
              : _Collection(
                  key: ValueKey((
                    _section,
                    _type,
                    detail?.uri,
                    _term,
                    _revision,
                  )),
                  spotify: _spotify,
                  fmtracker: _controller.fmtracker,
                  load: _load,
                  favorites: _section == _Section.likes,
                  playlist: detail?.type == SpotifyEntityType.playlist
                      ? detail!.uri
                      : null,
                  onOpen: (item) => setState(() => _detail = item),
                  onPlay: (items, index) => _player.currentState?.play(
                    items,
                    index,
                    playlist: detail?.type == SpotifyEntityType.playlist
                        ? detail!.uri
                        : null,
                  ),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760 && size.height >= 520;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: _detail == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _navigate(_section);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (WindowControls.supported)
                StudioTitleBar(
                  sessionText: 'Spotify Connect',
                  onSession: () => _player.currentState?.chooseDevice(),
                  onNavigate: (index) => _navigate(
                    index == 7 ? _Section.settings : _Section.search,
                  ),
                ),
              Expanded(
                child: Row(
                  children: [
                    if (wide)
                      NavigationRail(
                        selectedIndex: _section.index,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (index) =>
                            _navigate(_Section.values[index]),
                        destinations: [
                          for (final page in _Section.values)
                            NavigationRailDestination(
                              icon: Icon(page.icon),
                              label: Text(page.label),
                            ),
                        ],
                      ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: _body(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Offstage(
                offstage: typing,
                child: SpotifyPlayer(
                  key: _player,
                  spotify: _spotify,
                  fmtracker: _controller.fmtracker,
                ),
              ),
              if (!wide && !typing)
                NavigationBar(
                  selectedIndex: _section.index,
                  labelBehavior: MediaQuery.textScalerOf(context).scale(14) > 17
                      ? NavigationDestinationLabelBehavior.alwaysHide
                      : NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (index) =>
                      _navigate(_Section.values[index]),
                  destinations: [
                    for (final page in _Section.values)
                      NavigationDestination(
                        icon: Icon(page.icon),
                        label: page.label,
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

void _notify(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

IconData _icon(SpotifyEntityType type) => switch (type) {
  SpotifyEntityType.track => Icons.music_note_outlined,
  SpotifyEntityType.artist => Icons.person_outline,
  SpotifyEntityType.album => Icons.album_outlined,
  SpotifyEntityType.playlist => Icons.queue_music,
};

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _Collection extends StatefulWidget {
  const _Collection({
    super.key,
    required this.spotify,
    required this.load,
    required this.onOpen,
    this.fmtracker,
    this.favorites = false,
    this.playlist,
    this.onPlay,
  });

  final SpotifyConnect spotify;
  final FmTrackerService? fmtracker;
  final Future<SpotifyMetadataPage> Function(int offset) load;
  final ValueChanged<SpotifyMetadataEntity> onOpen;
  final void Function(List<SpotifyMetadataEntity>, int)? onPlay;
  final bool favorites;
  final String? playlist;

  @override
  State<_Collection> createState() => _CollectionState();
}

enum _Action { add, remove, open, fmtracker }

class _CollectionState extends State<_Collection> {
  final _items = <SpotifyMetadataEntity>[];
  final _liked = <String>{};
  final _changing = <String>{};
  bool _loading = false;
  String? _error;
  int? _next = 0;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || _next == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.load(_next!);
      if (!mounted) return;
      final tracks = [
        for (final item in page.items)
          if (item.track != null) item.uri,
      ];
      final liked = widget.favorites
          ? tracks
          : await widget.spotify.liked(tracks);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _liked.addAll(liked);
        _next = page.nextOffset;
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _error = spotifyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(SpotifyMetadataEntity item, _Action? action) async {
    if (!_changing.add(item.uri)) return;
    setState(() {});
    try {
      final api = widget.spotify;
      final fm = widget.fmtracker;
      switch (action) {
        case _Action.fmtracker:
          await showFmTrackerSave(context, fm!, item.track!);
        case null:
          final liked = !_liked.contains(item.uri);
          await api.setLiked(item.uri, liked);
          if (!mounted) return;
          if (liked) {
            _liked.add(item.uri);
            if (fm != null && fm.connected) {
              offerFmTrackerSave(
                context,
                fm,
                item.track!,
                'Añadida a Me gusta de Spotify',
              );
            }
          } else {
            _liked.remove(item.uri);
            if (widget.favorites) _remove(item);
          }
        case _Action.open:
          await api.openInSpotify(item);
        case _Action.add:
          final list = await showDialog<SpotifyMetadataEntity>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Añadir a playlist'),
              content: SizedBox(
                width: 440,
                height: 380,
                child: _Collection(
                  spotify: api,
                  load: (offset) =>
                      api.library(playlists: true, offset: offset),
                  onOpen: (list) => Navigator.pop(context, list),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          );
          if (list == null || !mounted) return;
          await api.changePlaylist(list.uri, item.uri, add: true);
          if (!mounted) return;
          final message = 'Añadida a ${list.name}';
          if (fm != null && fm.connected) {
            offerFmTrackerSave(context, fm, item.track!, message);
          } else {
            _notify(context, message);
          }
        case _Action.remove:
          final remove = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Quitar de la playlist'),
              content: Text(
                'Se quitarán todas las apariciones de «${item.name}» en esta playlist.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Quitar'),
                ),
              ],
            ),
          );
          if (remove != true || !mounted) return;
          await api.changePlaylist(widget.playlist!, item.uri, add: false);
          if (mounted) _remove(item);
      }
    } on Exception catch (error) {
      if (mounted) _notify(context, spotifyError(error));
    } finally {
      if (mounted) setState(() => _changing.remove(item.uri));
    }
  }

  void _remove(SpotifyMetadataEntity item) {
    final before = _items.length;
    _items.removeWhere((entry) => entry.uri == item.uri);
    if (_next != null) _next = _next! - (before - _items.length);
  }

  Widget _row(int index) {
    final item = _items[index];
    final track = item.track != null;
    final liked = _liked.contains(item.uri);
    final busy = _changing.contains(item.uri);
    final fallback = Icon(_icon(item.type));
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: SizedBox.square(
        dimension: 46,
        child: item.artworkUrl == null
            ? fallback
            : Image.network(
                item.artworkUrl!,
                fit: BoxFit.contain,
                cacheWidth: 144,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: item.subtitle.isEmpty
          ? null
          : Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () =>
          track ? widget.onPlay?.call(_items, index) : widget.onOpen(item),
      trailing: widget.onPlay == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (track)
                  IconButton(
                    tooltip: liked ? 'Quitar de Me gusta' : 'Añadir a Me gusta',
                    icon: Icon(liked ? Icons.favorite : Icons.favorite_border),
                    color: liked ? Theme.of(context).colorScheme.primary : null,
                    onPressed: busy || _loading
                        ? null
                        : () => _change(item, null),
                  ),
                PopupMenuButton<_Action>(
                  enabled: !busy && !_loading,
                  tooltip: 'Opciones de ${item.name}',
                  onSelected: (action) => _change(item, action),
                  itemBuilder: (_) => [
                    if (track)
                      const PopupMenuItem(
                        value: _Action.add,
                        child: Text('Añadir a playlist'),
                      ),
                    if (track && widget.fmtracker?.connected == true)
                      const PopupMenuItem(
                        value: _Action.fmtracker,
                        child: Text('Guardar en FMTracker'),
                      ),
                    if (widget.playlist != null)
                      const PopupMenuItem(
                        value: _Action.remove,
                        child: Text('Quitar de la playlist'),
                      ),
                    const PopupMenuItem(
                      value: _Action.open,
                      child: Text('Abrir en Spotify'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && _next == null) {
      return const _Message('No hay resultados en Spotify.');
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _items.length + 1,
      itemBuilder: (context, index) {
        if (index < _items.length) return _row(index);
        if (_loading) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Column(
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            if (_next != null)
              TextButton(
                onPressed: _more,
                child: Text(_error == null ? 'Cargar más' : 'Reintentar'),
              ),
          ],
        );
      },
    );
  }
}
