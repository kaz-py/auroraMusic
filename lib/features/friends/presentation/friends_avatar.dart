import 'package:flutter/material.dart';

import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

/// Avatar genérico (silueta tintada con el acento) cuando no hay foto.
class FriendAvatar extends StatelessWidget {
  const FriendAvatar({super.key, required this.user, this.size = 40});
  final FriendUser user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final slush = isSlush(context);
    final fallback = Icon(
      Icons.person,
      size: size * .6,
      color: slush ? Slush.ink : colors.primary,
    );
    final url = user.avatarUrl;
    return Semantics(
      label: 'Avatar de ${user.username}',
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: slush ? Slush.lilac : colors.primary.withValues(alpha: .16),
          border: isSlush(context)
              ? Border.fromBorderSide(context.slush.border)
              : null,
        ),
        child: url == null
            ? fallback
            : Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: (size * 3).round(),
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

String friendsAgo(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} d';
}
