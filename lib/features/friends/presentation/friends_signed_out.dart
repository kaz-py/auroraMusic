import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/slush_pages.dart';

class FriendsSignedOut extends StatelessWidget {
  const FriendsSignedOut({super.key, this.onSettings});
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    if (isSlush(context)) {
      return KeyedSubtree(
        key: const ValueKey('friends-signin-hint'),
        child: SlushEmpty(
          icon: Icons.people_outline,
          title: 'Crea una cuenta para añadir amigos',
          message:
              'Crea una cuenta para añadir amigos y enviarles canciones. Ve a Ajustes → Cuenta.',
          sticker: 'AÚN NO',
          actionLabel: onSettings == null ? null : 'Abrir Ajustes',
          onAction: onSettings,
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          key: const ValueKey('friends-signin-hint'),
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_outline, size: 48),
            const SizedBox(height: 12),
            Text(
              'Crea una cuenta para añadir amigos y enviarles canciones.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text('Ve a Ajustes → Cuenta.', textAlign: TextAlign.center),
            if (onSettings != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onSettings,
                child: const Text('Abrir Ajustes'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
