import 'package:flutter/material.dart';

import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_account.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_stats.dart';
import 'package:aurora_music/shared/theme/modern_back_scope.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Gaps of the board: under the heading and above the stats.
const _headerGap = 12.0;
const _blockGap = 24.0;

/// Modern account page: «Cuenta» heading with the sync action, the account
/// block of the board, and the FMTracker stats below it.
class ModernProfilePage extends StatelessWidget {
  const ModernProfilePage({super.key, required this.data});

  final ProfilePageData data;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final accounts = c.accounts;
    final sync = c.sync;
    final navigator = Navigator.of(context);
    final back =
        ModernBackScope.maybeOf(context) ??
        (navigator.canPop() ? () => navigator.maybePop() : null);
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(
        listenable: Listenable.merge([?accounts, ?sync]),
        builder: (context, _) {
          final signedIn =
              accounts?.available == true && accounts?.profile != null;
          final padding = modernPagePadding(box.maxWidth);
          return ListView(
            padding: padding,
            children: [
              ModernPageTitle(
                title: 'Cuenta',
                subtitle: signedIn
                    ? 'Tu música viaja con vos. Esto es lo que ya está '
                          'guardado y lo que falta subir.'
                    : 'Una cuenta para llevar favoritos, listas e '
                          'historial a todos tus equipos.',
                actions: [
                  if (back != null)
                    ModernOutlineButton(
                      key: const ValueKey('account-back'),
                      label: 'Volver',
                      icon: Icons.arrow_back_rounded,
                      onPressed: back,
                    ),
                  if (signedIn)
                    ModernOutlineButton(
                      label: 'Sincronizar ahora',
                      icon: Icons.sync_rounded,
                      primary: true,
                      onPressed: sync == null || sync.syncing || sync.paused
                          ? null
                          : sync.syncNow,
                    ),
                ],
              ),
              const SizedBox(height: _headerGap),
              ModernAccountBlock(controller: c),
              const SizedBox(height: _headerGap),
              Align(
                alignment: Alignment.centerLeft,
                child: ModernOutlineButton(
                  label: 'Historial de reproducción',
                  icon: Icons.history,
                  onPressed: data.onHistory,
                ),
              ),
              const SizedBox(height: _blockGap),
              ModernProfileStats(data: data),
            ],
          );
        },
      ),
    );
  }
}
