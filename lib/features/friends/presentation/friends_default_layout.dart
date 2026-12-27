import 'package:flutter/material.dart';

import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:aurora_music/features/friends/presentation/chat/friend_chat_views.dart';
import 'package:aurora_music/features/friends/presentation/friends_avatar.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/friends_signed_out.dart';
import 'package:aurora_music/features/friends/presentation/friends_user_row.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/slush_decor.dart';
import 'package:aurora_music/shared/widgets/slush_pages.dart';

/// Primary Slush button: mint with ink and a control outline, 44 minimum.
ButtonStyle? _mint(BuildContext context) => isSlush(context)
    ? FilledButton.styleFrom(
        backgroundColor: Slush.mint,
        foregroundColor: Slush.ink,
        minimumSize: const Size(SlushControl.touch, SlushControl.touch),
        side: context.slush.border,
      )
    : null;

/// The shared friends layout: signed-out hint, chat thread or the
/// tabbed list. Themes that do not draw their own page build this.
class FriendsDefaultLayout extends StatelessWidget {
  const FriendsDefaultLayout({super.key, required this.data});
  final FriendsPageData data;

  @override
  Widget build(BuildContext context) {
    if (!data.signedIn) return FriendsSignedOut(onSettings: data.onSettings);
    final peer = data.peer;
    if (peer == null) return _list(context, data.friends);
    return FriendChatThread(
      key: ValueKey('chat-thread-${peer.id}'),
      friends: data.friends,
      peer: peer,
      controller: data.controller,
      jam: data.jam,
      onJoinJam: data.onJoinJam,
      onBack: () => data.openChat.value = null,
    );
  }

  Widget _list(BuildContext context, FriendsService f) {
    return LayoutBuilder(
      builder: (context, box) => ListView(
        padding: EdgeInsets.all(
          isSlush(context)
              ? SlushSpacing.margin(box.maxWidth)
              : box.maxWidth >= 700
              ? 24
              : 16,
        ),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(context, 0, 'Amigos'),
              _chip(context, 1, 'Solicitudes', f.incoming.length),
              _chip(context, 2, 'Chats', f.unseenCount),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: f.loading ? null : f.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (f.loading) const LinearProgressIndicator(),
          FriendsTabContent(data: data),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, int i, String label, [int badge = 0]) {
    final text = badge > 0 ? '$label · $badge' : label;
    void select() => data.onTab(i);
    if (isSlush(context)) {
      return SlushChip(
        text,
        key: ValueKey('friends-tab-$i'),
        color: context.slush.paper,
        selected: data.tab == i,
        onTap: select,
      );
    }
    return ChoiceChip(
      key: ValueKey('friends-tab-$i'),
      selected: data.tab == i,
      label: Text(text),
      onSelected: (_) => select(),
    );
  }
}

class FriendsTabContent extends StatelessWidget {
  const FriendsTabContent({super.key, required this.data});
  final FriendsPageData data;
  @override
  Widget build(BuildContext context) {
    final f = data.friends;
    final searching = data.query.text.trim().length >= 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.tab == 0) ...[
          TextField(
            key: const ValueKey('friends-search'),
            controller: data.query,
            onChanged: data.onQuery,
            maxLength: 32,
            decoration: InputDecoration(
              hintText: 'Buscar personas por nombre de usuario',
              counterText: '',
              prefixIcon: const Icon(Icons.person_search_outlined),
              suffixIcon: data.query.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar búsqueda',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        data.query.clear();
                        data.onQuery('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (searching)
            ..._searchResults(context, f)
          else
            ..._friendRows(context, f),
        ] else if (data.tab == 1)
          ..._requestRows(context, f)
        else if (f.friends.isEmpty)
          _empty(
            context,
            'Añade amigos para empezar a chatear.',
            title: 'Sin chats',
            icon: Icons.forum_outlined,
          )
        else
          FriendChatList(friends: f, onOpen: (id) => data.openChat.value = id),
      ],
    );
  }

  Widget _empty(
    BuildContext context,
    String text, {
    String title = 'Nada por aquí',
    IconData icon = Icons.people_outline,
  }) {
    if (isSlush(context)) {
      final h = (MediaQuery.sizeOf(context).height * .6).clamp(320.0, 520.0);
      return SizedBox(
        height: h,
        child: SlushEmpty(
          icon: icon,
          title: title,
          message: text,
          sticker: 'VACÍO',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }

  List<Widget> _searchResults(BuildContext context, FriendsService f) {
    if (data.searching) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (data.results.isEmpty) {
      return [
        _empty(
          context,
          'Nadie con ese nombre.',
          title: 'Sin resultados',
          icon: Icons.person_search_outlined,
        ),
      ];
    }
    return [
      for (final u in data.results)
        FriendUserRow(
          user: u,
          trailing: switch (f.relationTo(u.id)) {
            'friend' =>
              isSlush(context)
                  ? const SlushPill('Amigos', color: Slush.lilac)
                  : const Text('Amigos'),
            'sent' =>
              isSlush(context)
                  ? const SlushPill('Enviada', color: Slush.yellow)
                  : const Text('Enviada'),
            'incoming' => FilledButton.tonal(
              style: _mint(context),
              onPressed: () => data.act(() async {
                final r = f.incoming.firstWhere((r) => r.user.id == u.id);
                return f.accept(r.id);
              }),
              child: const Text('Aceptar'),
            ),
            _ => FilledButton.tonal(
              key: ValueKey('friends-add-${u.id}'),
              style: _mint(context),
              onPressed: () => data.act(() => f.sendRequest(u.id)),
              child: const Text('Añadir'),
            ),
          },
        ),
    ];
  }

  List<Widget> _friendRows(BuildContext context, FriendsService f) {
    if (f.friends.isEmpty) {
      return [
        _empty(
          context,
          'Aún no tienes amigos. Busca a alguien por su nombre de usuario '
          'para enviarle una solicitud.',
          title: 'Aún sin amigos',
        ),
      ];
    }
    return [
      for (final u in f.friends)
        FriendUserRow(
          user: u,
          onTap: () => data.openChat.value = u.id,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('friends-open-chat-${u.id}'),
                tooltip: 'Abrir chat',
                icon: const Icon(Icons.chat_bubble_outline),
                onPressed: () => data.openChat.value = u.id,
              ),
              PopupMenuButton<int>(
                tooltip: 'Opciones de ${u.username}',
                onSelected: (_) => _confirmRemove(context, f, u),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 0, child: Text('Eliminar de amigos')),
                ],
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _requestRows(BuildContext context, FriendsService f) {
    if (f.incoming.isEmpty && f.outgoing.isEmpty) {
      return [
        _empty(
          context,
          'No tienes solicitudes pendientes.',
          title: 'Sin solicitudes',
          icon: Icons.mark_email_unread_outlined,
        ),
      ];
    }
    return [
      for (final r in f.incoming)
        FriendUserRow(
          user: r.user,
          subtitle: 'Quiere ser tu amigo · ${friendsAgo(r.createdAt)}',
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                key: ValueKey('friends-decline-${r.id}'),
                tooltip: 'Rechazar',
                icon: const Icon(Icons.close),
                onPressed: () => data.act(() => f.decline(r.id)),
              ),
              IconButton.filledTonal(
                style: isSlush(context)
                    ? IconButton.styleFrom(
                        backgroundColor: Slush.mint,
                        foregroundColor: Slush.ink,
                        side: context.slush.border,
                      )
                    : null,
                key: ValueKey('friends-accept-${r.id}'),
                tooltip: 'Aceptar',
                icon: const Icon(Icons.check),
                onPressed: () => data.act(() => f.accept(r.id)),
              ),
            ],
          ),
        ),
      for (final r in f.outgoing)
        FriendUserRow(
          user: r.user,
          subtitle: 'Enviada · ${friendsAgo(r.createdAt)}',
          trailing: TextButton(
            onPressed: () => data.act(() => f.cancelRequest(r.id)),
            child: const Text('Cancelar'),
          ),
        ),
    ];
  }

  Future<void> _confirmRemove(
    BuildContext context,
    FriendsService f,
    FriendUser u,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Eliminar a ${u.username}?'),
        content: const Text(
          'Dejaréis de ser amigos y no podréis enviaros canciones.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok == true) await data.act(() => f.removeFriend(u.id));
  }
}
