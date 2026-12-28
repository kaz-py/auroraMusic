import 'package:flutter/material.dart';

import 'package:aurora_music/features/jam/presentation/themes/modern/modern_jam_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Width under which the page is laid out for a phone.
const _phoneWidth = 700.0;

/// Width from which «Iniciar» and «Unirme» sit side by side.
const _twoColumns = 760.0;

/// Longest name a participant can type.
const _maxNameLength = 32;

/// Gap between the two cards.
const _cardGap = 24.0;

/// Jam page without a session: start one or join with a code, a link or a QR
/// image. The boards only show the active session, so it uses their cards,
/// type and outlines.
class ModernJamIdle extends StatelessWidget {
  const ModernJamIdle({
    super.key,
    required this.name,
    required this.code,
    required this.busy,
    required this.message,
    required this.onStart,
    required this.onJoin,
    required this.onScan,
    required this.scanLabel,
  });

  final TextEditingController name, code;
  final bool busy;
  final String? message;
  final VoidCallback onStart, onJoin, onScan;
  final String scanLabel;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _twoColumns + 96;
        final start = _StartCard(busy: busy, onStart: onStart);
        final join = _JoinCard(
          name: name,
          code: code,
          busy: busy,
          onJoin: onJoin,
          onScan: onScan,
          scanLabel: scanLabel,
        );
        return ListView(
          padding: modernPagePadding(box.maxWidth).copyWith(
            bottom: box.maxWidth < _phoneWidth ? modernJamPhoneClearance : null,
          ),
          children: [
            const ModernPageTitle(
              title: 'Jam',
              subtitle:
                  'Escuchen juntos: todos añaden canciones y Aurora mezcla lo '
                  'que le gusta a cada quien.',
            ),
            const SizedBox(height: 16),
            if (busy) const LinearProgressIndicator(minHeight: 2),
            if (message != null) ModernJamNotice(message!),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: start),
                  const SizedBox(width: _cardGap),
                  Expanded(child: join),
                ],
              )
            else ...[
              start,
              const SizedBox(height: _cardGap),
              join,
            ],
            const SizedBox(height: 16),
            const ModernJamNotice(
              'Cada dispositivo usa sus propias fuentes de audio; los '
              'archivos locales no se envían.',
            ),
          ],
        );
      },
    ),
  );
}

class _StartCard extends StatelessWidget {
  const _StartCard({required this.busy, required this.onStart});
  final bool busy;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return ModernPanel(
      radius: 26,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Iniciar una Jam',
            style: Cristal.ui(18, weight: 800, color: pal.text),
          ),
          const SizedBox(height: 8),
          Text(
            'Se crea al instante y te mostramos el QR y el código para '
            'invitar.',
            style: Cristal.ui(13, weight: 500, color: pal.text2),
          ),
          const SizedBox(height: 18),
          ModernOutlineButton(
            label: 'Iniciar una Jam',
            icon: Icons.group_add_outlined,
            primary: true,
            onPressed: busy ? null : onStart,
          ),
        ],
      ),
    );
  }
}

class _JoinCard extends StatelessWidget {
  const _JoinCard({
    required this.name,
    required this.code,
    required this.busy,
    required this.onJoin,
    required this.onScan,
    required this.scanLabel,
  });
  final TextEditingController name, code;
  final bool busy;
  final VoidCallback onJoin, onScan;
  final String scanLabel;

  @override
  Widget build(BuildContext context) {
    final pal = Cristal.of(context);
    return ModernPanel(
      radius: 26,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unirme a una Jam',
            style: Cristal.ui(18, weight: 800, color: pal.text),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: _maxNameLength,
            style: Cristal.ui(14, weight: 500, color: pal.text),
            decoration: const InputDecoration(
              labelText: 'Tu nombre (opcional)',
              hintText: 'Se verá junto a las canciones que añadas',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: code,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.go,
            onSubmitted: busy ? null : (_) => onJoin(),
            style: Cristal.ui(14, weight: 500, color: pal.text),
            decoration: const InputDecoration(
              labelText: 'Código o enlace de la Jam',
              hintText: 'Por ejemplo K7M2QX',
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ModernOutlineButton(
                label: 'Unirme',
                primary: true,
                onPressed: busy ? null : onJoin,
              ),
              ModernOutlineButton(
                label: scanLabel,
                icon: Icons.qr_code_scanner,
                onPressed: busy ? null : onScan,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
