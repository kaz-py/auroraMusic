import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_session.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_signed_out.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_sync.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Radius of the notice shown when the build has no cloud services.
const _noticeRadius = 22.0;

/// Signed-in or signed-out block of the Modern profile page. Sign-in,
/// sign-out and sync use the same controller and account service calls as
/// the settings account section; this widget only shows them.
class ModernAccountBlock extends StatefulWidget {
  const ModernAccountBlock({super.key, required this.controller});

  final AppController controller;

  @override
  State<ModernAccountBlock> createState() => _ModernAccountBlockState();
}

class _ModernAccountBlockState extends State<ModernAccountBlock> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AccountException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo completar la operación.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final accounts = c.accounts;
    if (accounts == null || !accounts.available) {
      return ModernPanel(
        radius: _noticeRadius,
        padding: const EdgeInsets.all(16),
        child: Text(
          'Los servicios en la nube no están configurados en esta compilación '
          '(AURORA_CLOUD_URL y AURORA_DISCORD_CLIENT_ID).',
          key: const ValueKey('account-unconfigured'),
          style: Cristal.ui(14, weight: 500, color: Cristal.of(context).text2),
        ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModernSessionCard(
          username: profile.username,
          avatar: c.profileAvatar,
          onSignOut: _busy ? null : () => _run(accounts.signOut),
        ),
        const SizedBox(height: 14),
        ModernSyncList(controller: c),
        if (_error != null) _errorText(Cristal.of(context).like),
      ],
    );
  }

  Widget _signedOut(AccountService accounts) => ModernSignedOut(
    controller: widget.controller,
    busy: _busy,
    onSignIn: _busy ? null : () => _run(accounts.signIn),
    error: _error == null ? null : _errorText(Cristal.of(context).like),
  );

  Widget _errorText(Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      _error!,
      key: const ValueKey('account-error'),
      style: Cristal.ui(13, weight: 600, color: color),
    ),
  );
}
