import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/application/sync_overview.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_overview.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

const _cardRadius = 26.0;
const _tileRadius = 14.0;
const _tileGap = 10.0;
const _cardHeight = 546.0;
const _browserColumn = 400.0;
const _columnGap = 24.0;

/// Width from which the cards take the board's size and sit side by side.
const _wideWidth = 900.0;

/// Width from which the type tiles use three columns.
const _threeTiles = 520.0;

/// Signed-out board: what the account carries and the Discord sign-in, plus
/// the browser step while that sign-in is running.
class ModernSignedOut extends StatelessWidget {
  const ModernSignedOut({
    super.key,
    required this.controller,
    required this.busy,
    required this.onSignIn,
    this.error,
  });

  final AppController controller;
  final bool busy;
  final VoidCallback? onSignIn;
  final Widget? error;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= _wideWidth;
      final main = _MainCard(
        controller: controller,
        busy: busy,
        onSignIn: onSignIn,
        error: error,
        fill: wide,
      );
      if (!busy) {
        return wide ? SizedBox(height: _cardHeight, child: main) : main;
      }
      if (!wide) {
        return Column(
          children: [
            main,
            const SizedBox(height: _columnGap),
            const _BrowserCard(),
          ],
        );
      }
      return SizedBox(
        height: _cardHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: main),
            const SizedBox(width: _columnGap),
            const SizedBox(width: _browserColumn, child: _BrowserCard()),
          ],
        ),
      );
    },
  );
}

class _MainCard extends StatelessWidget {
  const _MainCard({
    required this.controller,
    required this.busy,
    required this.onSignIn,
    required this.error,
    required this.fill,
  });

  final AppController controller;
  final bool busy, fill;
  final VoidCallback? onSignIn;
  final Widget? error;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final footer = Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 15, color: c.text2),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sin cuenta también podés escuchar. La cuenta sólo suma.',
              style: Cristal.ui(12, weight: 500, color: c.text2),
            ),
          ),
        ],
      ),
    );
    return ModernPanel(
      radius: _cardRadius,
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 46,
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 22,
                  color: c.accentStrong,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tu cuenta, en todos tus equipos',
                      style: Cristal.ui(
                        26,
                        weight: 800,
                        color: c.text,
                        tracking: -.02,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lo que guardás acá aparece en el teléfono y en la '
                      'compu, sin pasar por Spotify.',
                      style: Cristal.ui(13.5, weight: 500, color: c.text2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Tiles(controller: controller),
          const SizedBox(height: 20),
          ModernOutlineButton(
            key: const ValueKey('account-sign-in'),
            label: busy
                ? 'Abriendo el navegador…'
                : 'Iniciar sesión con Discord',
            icon: Icons.open_in_new_rounded,
            primary: true,
            height: 46,
            radius: 23,
            onPressed: onSignIn,
          ),
          const SizedBox(height: 8),
          Text(
            'Gratis, sin tarjeta. La sesión se abre en tu navegador con '
            'Discord: Aurora nunca ve tu contraseña.',
            style: Cristal.ui(12, weight: 500, color: c.text2),
          ),
          ?error,
          if (fill) const Spacer() else const SizedBox(height: 16),
          footer,
        ],
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => ModernSyncOverviewBuilder(
    controller: controller,
    builder: (context, overview) => LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= _threeTiles ? 3 : 2;
        final width = (box.maxWidth - _tileGap * (columns - 1)) / columns;
        final c = Cristal.of(context);
        return Wrap(
          spacing: _tileGap,
          runSpacing: _tileGap,
          children: [
            for (final kind in SyncKind.values)
              SizedBox(
                width: width,
                child: ModernPanel(
                  radius: _tileRadius,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        syncKindName(kind),
                        style: Cristal.ui(13, weight: 700, color: c.text),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        switch (overview?.rows
                            .where((row) => row.kind == kind)
                            .firstOrNull) {
                          null => '',
                          final row => syncRowDetail(row),
                        },
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Cristal.ui(11.5, weight: 500, color: c.text2),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// The browser step of a running sign-in.
class _BrowserCard extends StatelessWidget {
  const _BrowserCard();

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return ModernPanel(
      radius: _cardRadius,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ModernPill('Paso 2 de 3', color: c.accent),
              const Spacer(),
              Text(
                'esperando autorización',
                style: Cristal.ui(11.5, weight: 500, color: c.text2),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Continuar en el navegador',
            style: Cristal.ui(21, weight: 800, color: c.text),
          ),
          const SizedBox(height: 10),
          Text(
            'Abrimos una pestaña segura. Iniciá sesión ahí y volvé: esta '
            'ventana se conecta sola.',
            style: Cristal.ui(13, weight: 500, color: c.text2, height: 1.35),
          ),
          const SizedBox(height: 14),
          const _Step(number: 1, label: 'Abrimos el navegador', done: true),
          const _Step(
            number: 2,
            label: 'Iniciá sesión o creá tu cuenta',
            current: true,
          ),
          const _Step(number: 3, label: 'Volvé a Aurora'),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.label,
    this.done = false,
    this.current = false,
  });

  final int number;
  final String label;
  final bool done, current;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final color = done
        ? c.signal
        : current
        ? c.accentStrong
        : c.text2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: done || current ? color : c.border),
            ),
            child: done
                ? Icon(Icons.check_rounded, size: 13, color: color)
                : Text('$number', style: Cristal.mono(12, color: color)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Cristal.ui(
                13.5,
                weight: 600,
                color: done || current ? c.text : c.text2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
