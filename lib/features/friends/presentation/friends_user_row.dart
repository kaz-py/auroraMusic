import 'package:flutter/material.dart';

import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:aurora_music/features/friends/presentation/friends_avatar.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';

/// A friend/user row shared by the friends layouts.
class FriendUserRow extends StatelessWidget {
  const FriendUserRow({
    super.key,
    required this.user,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final FriendUser user;
  final String? subtitle;
  final Widget? trailing;

  /// Pulsar en cualquier parte de la fila (los botones del final actúan solos).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (isSlush(context)) {
      final p = context.slush;
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: p.divider, width: SlushStroke.divider),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: SlushSpacing.s8),
              child: Row(
                children: [
                  FriendAvatar(user: user, size: 44),
                  const SizedBox(width: SlushSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: p.ink2,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: SlushSpacing.s8),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: FriendAvatar(user: user),
      title: Text(user.username, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
