import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/friends/application/friends_providers.dart';
import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:aurora_music/features/friends/presentation/friends_avatar.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/friends_theme.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';

export 'package:aurora_music/features/friends/presentation/friends_avatar.dart';

void _say(BuildContext context, String text) =>
    showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(text));

class FriendsPage extends ConsumerStatefulWidget {
  const FriendsPage({
    super.key,
    required this.controller,
    required this.openChat,
    this.onSettings,
    this.onJoinJam,
    this.jam,
  });
  final AppController controller;

  /// Id del amigo con el chat abierto; `null`, la lista. Lo comparte el shell
  /// (avisos y «atrás»).
  final ValueNotifier<String?> openChat;

  /// Jam en curso, para invitar desde el chat.
  final JamController? jam;

  /// Une a la Jam con ese código (la resuelve el shell).
  final Future<void> Function(String code)? onJoinJam;

  /// Lleva a Ajustes → Cuenta cuando no hay sesión.
  final VoidCallback? onSettings;

  @override
  ConsumerState<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends ConsumerState<FriendsPage> {
  int _tab = 0;
  final _query = TextEditingController();
  Timer? _debounce;
  List<FriendUser> _results = const [];
  bool _searching = false;
  int _searchToken = 0;

  @override
  void initState() {
    super.initState();
    // Abrir un chat desde fuera (aviso, botón de un amigo) lleva a «Chats».
    if (widget.openChat.value != null) _tab = 2;
    widget.openChat.addListener(_onOpenChat);
    _friends = ref.read(friendsServiceProvider)..addListener(_sessionChanged);
    _sessionChanged();
  }

  late final FriendsService _friends;
  String? _session;
  void _sessionChanged() {
    if (_session == _friends.session) return;
    _session = _friends.session;
    _searchToken++;
    _results = const [];
    _debounce?.cancel();
    _searching = false;
    if (_session != null) {
      unawaited(_friends.loadDirectory());
      if (_tab == 2 && widget.openChat.value == null) {
        unawaited(_friends.loadInbox());
      }
    }
  }

  void _onOpenChat() {
    if (widget.openChat.value != null && _tab != 2) setState(() => _tab = 2);
    if (widget.openChat.value == null && _tab == 2) {
      unawaited(_friends.loadInbox());
    }
  }

  @override
  void dispose() {
    _friends.removeListener(_sessionChanged);
    widget.openChat.removeListener(_onOpenChat);
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQuery(String text) {
    _debounce?.cancel();
    final q = text.trim();
    final token = ++_searchToken;
    if (q.length < 3) {
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      List<FriendUser> found = const [];
      try {
        found = await ref.read(friendsServiceProvider).searchUsers(q);
      } catch (_) {
        if (mounted) _say(context, 'No se pudo buscar. Inténtalo de nuevo.');
      }
      if (mounted && token == _searchToken) {
        setState(() {
          _results = found;
          _searching = false;
        });
      }
    });
  }

  Future<void> _act(Future<String?> Function() run) async {
    final error = await run();
    if (error != null && mounted) _say(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(friendsServiceProvider);
    return ValueListenableBuilder<String?>(
      valueListenable: widget.openChat,
      builder: (context, openId, _) {
        final peer = !f.signedIn || openId == null
            ? null
            : f.friends.where((u) => u.id == openId).firstOrNull;
        if (f.loaded &&
            !f.failed &&
            openId != null &&
            peer == null &&
            !f.loading) {
          // No longer a friend (once loaded): go back to the list.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && widget.openChat.value == openId) {
              widget.openChat.value = null;
            }
          });
        }
        final data = FriendsPageData(
          friends: f,
          controller: widget.controller,
          openChat: widget.openChat,
          peer: peer,
          tab: _tab,
          onTab: (i) {
            setState(() => _tab = i);
            if (i == 2 && openId == null) unawaited(f.loadInbox());
          },
          query: _query,
          onQuery: _onQuery,
          results: _results,
          searching: _searching,
          act: _act,
          jam: widget.jam,
          onJoinJam: widget.onJoinJam,
          onSettings: widget.onSettings,
        );
        final page = friendsThemes[themeKindOf(context)]!.buildPage(
          context,
          data,
        );
        if (!f.failed) return page;
        return Column(
          children: [
            TextButton(
              onPressed: f.refresh,
              child: const Text('No se pudo actualizar. Reintentar'),
            ),
            Expanded(child: page),
          ],
        );
      },
    );
  }
}

/// Amigos solo si hay sesión; se reconstruye al iniciar/cerrar sesión. Sin
/// ProviderScope (p. ej. widgets aislados) no muestra nada.
class FriendsGate extends StatelessWidget {
  const FriendsGate({super.key, required this.builder});
  final Widget Function(BuildContext context, FriendsService friends) builder;

  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return const SizedBox.shrink();
    }
    return Consumer(
      builder: (context, ref, _) {
        final f = ref.watch(friendsServiceProvider);
        return f.signedIn ? builder(context, f) : const SizedBox.shrink();
      },
    );
  }
}

/// Botón de icono «Enviar a un amigo» para reproductores y barras.
class SendToFriendButton extends StatelessWidget {
  const SendToFriendButton({
    super.key,
    required this.track,
    this.size,
    this.color,
  });
  final Track? track;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = track;
    if (t == null || t.isLocal) return const SizedBox.shrink();
    return FriendsGate(
      builder: (context, f) => IconButton(
        key: const ValueKey('send-to-friend'),
        tooltip: 'Enviar a un amigo',
        iconSize: size,
        color: color,
        onPressed: () => showSendToFriendSheet(context, f, t),
        icon: const Icon(Icons.send_outlined),
      ),
    );
  }
}

/// Hoja para elegir a qué amigo enviar [track], con nota opcional.
Future<void> showSendToFriendSheet(
  BuildContext context,
  FriendsService friends,
  Track track,
) => showSendSheet(
  context,
  friends,
  title: 'Enviar «${track.title}»',
  send: (id, note) => friends.shareTrack(id, track, note: note),
);

/// Envía una copia de la lista [name] con [tracks] a un amigo.
Future<void> showSendPlaylistSheet(
  BuildContext context,
  FriendsService friends,
  String name,
  List<Track> tracks,
) => showSendSheet(
  context,
  friends,
  title: 'Enviar la lista «$name»',
  send: (id, note) => friends.sharePlaylist(id, name, tracks, note: note),
);

/// Invita a un amigo a la Jam con [code].
Future<void> showInviteFriendToJamSheet(
  BuildContext context,
  FriendsService friends,
  String code,
) => showSendSheet(
  context,
  friends,
  title: 'Invitar a tu Jam',
  withNote: false,
  confirmation: (name) => 'Invitación enviada a $name',
  send: (id, _) => friends.shareJamInvite(id, code),
);

/// Selector de amigo común a canciones, listas e invitaciones.
Future<void> showSendSheet(
  BuildContext context,
  FriendsService friends, {
  required String title,
  required Future<String?> Function(String friendId, String? note) send,
  bool withNote = true,
  String Function(String name)? confirmation,
}) async {
  await friends.ensureFriendsLoaded();
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      final note = TextEditingController();
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(sheet).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (withNote)
              TextField(
                key: const ValueKey('share-note'),
                controller: note,
                maxLength: 200,
                decoration: const InputDecoration(hintText: 'Nota (opcional)'),
              ),
            if (friends.friends.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Aún no tienes amigos a quienes enviar.'),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final u in friends.friends)
                      ListTile(
                        key: ValueKey('share-to-${u.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: FriendAvatar(user: u),
                        title: Text(u.username),
                        trailing: const Icon(Icons.send_outlined),
                        onTap: () async {
                          Navigator.pop(sheet);
                          final error = await send(u.id, note.text);
                          showUndoSnackBar(
                            messenger,
                            Text(
                              error ??
                                  confirmation?.call(u.username) ??
                                  'Enviada a ${u.username}',
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
