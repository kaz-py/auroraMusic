import 'package:flutter/material.dart';
import 'package:aurora_music/features/friends/presentation/chat/friend_chat_views.dart';
import 'package:aurora_music/features/friends/presentation/friends_default_layout.dart';
import 'package:aurora_music/features/friends/presentation/friends_page_data.dart';
import 'package:aurora_music/features/friends/presentation/friends_signed_out.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

class ModernFriendsPage extends StatelessWidget {
  const ModernFriendsPage({super.key, required this.data});
  final FriendsPageData data;

  @override
  Widget build(BuildContext context) {
    if (!data.signedIn) return FriendsSignedOut(onSettings: data.onSettings);
    final f = data.friends;
    final peer = data.peer;
    final thread = peer == null
        ? null
        : FriendChatThread(
            key: ValueKey('chat-thread-${peer.id}'),
            friends: f,
            peer: peer,
            controller: data.controller,
            jam: data.jam,
            onJoinJam: data.onJoinJam,
            onBack: () => data.openChat.value = null,
          );
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900;
          if (!wide && thread != null) return thread;
          final list = ListView(
            padding: modernPagePadding(
              box.maxWidth,
            ).add(const EdgeInsets.only(bottom: 110)),
            children: [
              ModernPageTitle(
                title: 'Amigos',
                subtitle: 'Comparte música e invita a tus amigos a una Jam.',
                actions: [
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: f.loading ? null : f.refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, label, count) in [
                    (0, 'Amigos', 0),
                    (1, 'Solicitudes', f.incoming.length),
                    (2, 'Chats', f.unseenCount),
                  ])
                    ModernOutlineButton(
                      key: ValueKey('friends-tab-$i'),
                      label: count == 0 ? label : '$label ($count)',
                      icon: const [
                        Icons.people_outline,
                        Icons.mail_outline,
                        Icons.forum_outlined,
                      ][i],
                      primary: data.tab == i,
                      onPressed: () {
                        if (i != 2) data.openChat.value = null;
                        data.onTab(i);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (f.loading) const LinearProgressIndicator(),
              if (f.loaded || !f.loading) FriendsTabContent(data: data),
            ],
          );
          if (!wide || data.tab != 2) return list;
          return Row(
            children: [
              SizedBox(width: box.maxWidth * .43, child: list),
              const VerticalDivider(width: 1),
              Expanded(
                child:
                    thread ??
                    const Center(child: Text('Selecciona una conversación')),
              ),
            ],
          );
        },
      ),
    );
  }
}
