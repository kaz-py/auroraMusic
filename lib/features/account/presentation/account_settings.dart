import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';
import 'package:aurora_music/features/account/presentation/account_avatar.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';

String syncAgo(DateTime? at, [DateTime? now]) {
  if (at == null) return 'Última sincronización: pendiente';
  final d = (now ?? DateTime.now()).difference(at);
  if (d.inSeconds < 60) return 'Última sincronización: hace un momento';
  if (d.inMinutes < 60) return 'Última sincronización: hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'Última sincronización: hace ${d.inHours} h';
  return 'Última sincronización: hace ${d.inDays} d';
}

/// Account section: Discord sign-in (OAuth + PKCE), sync status and sign-out.
///
/// Discord blurple is used only for the sign-in icon; the button itself follows
/// the active theme.
const _discordBlurple = Color(0xFF5865F2);

class AccountSettings extends StatefulWidget {
  const AccountSettings({super.key, required this.controller});
  final AppController controller;

  @override
  State<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettings> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action, {String? ok}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (ok != null && mounted) _snack(ok);
    } on AccountException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo completar la operación.';
    }
    if (mounted) setState(() => _busy = false);
  }

  void _snack(String text) =>
      showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(text));

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final accounts = c.accounts;
    if (accounts == null || !accounts.available) {
      return const Text(
        'Los servicios en la nube no están configurados en esta compilación '
        '(AURORA_CLOUD_URL y AURORA_DISCORD_CLIENT_ID).',
        key: ValueKey('account-unconfigured'),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([accounts, if (c.sync != null) c.sync!]),
      builder: (context, _) {
        final profile = accounts.profile;
        return profile == null
            ? _signedOut(accounts)
            : _signedIn(accounts, profile);
      },
    );
  }

  Widget _signedIn(AccountService accounts, AccountProfile profile) {
    final c = widget.controller;
    final sync = c.sync;
    final paused = sync?.paused ?? false;
    final status = sync == null
        ? ''
        : sync.syncing
        ? 'Sincronizando…'
        : sync.lastError ??
              (paused ? CloudBudgetExceeded.message : syncAgo(sync.lastSync));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AccountAvatar(bytes: c.profileAvatar, radius: 28),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.username,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    status,
                    key: const ValueKey('account-status'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: sync == null || sync.syncing || paused
                  ? null
                  : sync.syncNow,
              icon: const Icon(Icons.sync_rounded),
              label: Text(
                paused ? 'En pausa hasta mañana' : 'Sincronizar ahora',
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy || c.profileAvatar == null
                  ? null
                  : () => _run(() async {
                      await accounts.removeAvatar();
                      await c.setProfileAvatar(null);
                    }),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Quitar foto'),
            ),
            FilledButton.icon(
              key: const ValueKey('account-sign-out'),
              onPressed: _busy ? null : () => _run(accounts.signOut),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Cerrar sesión'),
            ),
          ],
        ),
        if (_error != null) _errorText(),
      ],
    );
  }

  Widget _errorText() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      _error!,
      key: const ValueKey('account-error'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _signedOut(AccountService accounts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Inicia sesión con Discord para sincronizar tu biblioteca, ver a tus '
          'amigos y usar la Jam por internet. Se abre el navegador de tu '
          'sistema; Aurora nunca ve tu contraseña.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('account-sign-in'),
          onPressed: _busy ? null : () => _run(accounts.signIn),
          icon: const Icon(Icons.discord, color: _discordBlurple),
          label: Text(
            _busy ? 'Abriendo el navegador…' : 'Iniciar sesión con Discord',
          ),
        ),
        if (_error != null) _errorText(),
      ],
    );
  }
}
