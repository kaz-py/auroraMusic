import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

const _cardRadius = 22.0;
const _avatarSize = 56.0;
const _badgeHeight = 22.0;

/// Card width from which the sign-out action sits beside the name.
const _inlineActionFrom = 420.0;

/// Who is signed in, with the sign-out action.
class ModernSessionCard extends StatelessWidget {
  const ModernSessionCard({
    super.key,
    required this.username,
    required this.avatar,
    required this.onSignOut,
  });

  final String username;
  final Uint8List? avatar;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return ModernPanel(
      radius: _cardRadius,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final identity = Row(
            children: [
              _Avatar(bytes: avatar, username: username),
              const SizedBox(width: 14),
              Expanded(child: _Identity(username: username)),
            ],
          );
          final signOut = TextButton(
            key: const ValueKey('account-sign-out'),
            onPressed: onSignOut,
            style: TextButton.styleFrom(
              foregroundColor: c.text2,
              minimumSize: const Size(0, 36),
              textStyle: Cristal.ui(13, weight: 700),
            ),
            child: const Text('Cerrar sesión'),
          );
          // On phones the action goes under the name.
          if (box.maxWidth < _inlineActionFrom) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [identity, signOut],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              const SizedBox(width: 12),
              signOut,
            ],
          );
        },
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Cristal.ui(20, weight: 800, color: c.text, height: 1.2),
        ),
        const SizedBox(height: 2),
        Text(
          'Sesión iniciada con Discord',
          style: Cristal.ui(12.5, weight: 500, color: c.text2),
        ),
        const SizedBox(height: 4),
        const _ConnectedBadge(),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.bytes, required this.username});

  final Uint8List? bytes;
  final String username;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final initial = Center(
      child: Text(
        username.isEmpty ? '' : username.characters.first.toUpperCase(),
        style: Cristal.ui(23, weight: 800, color: c.accentStrong),
      ),
    );
    return Semantics(
      image: true,
      label: 'Tu foto',
      child: Container(
        width: _avatarSize,
        height: _avatarSize,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentSoft),
        child: bytes == null
            ? initial
            : Image.memory(
                bytes!,
                fit: BoxFit.cover,
                cacheWidth: 168,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => initial,
              ),
      ),
    );
  }
}

class _ConnectedBadge extends StatelessWidget {
  const _ConnectedBadge();

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      height: _badgeHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_badgeHeight / 2),
        border: Border.all(color: c.signal),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.signal),
          ),
          const SizedBox(width: 6),
          Text(
            'Discord conectado',
            style: Cristal.ui(11, weight: 600, color: c.signal),
          ),
        ],
      ),
    );
  }
}
