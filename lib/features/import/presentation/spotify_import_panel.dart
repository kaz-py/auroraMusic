import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_page_data.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_theme.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/import/presentation/spotify_import_flow.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';

/// «Importar de Spotify»: data export and public playlist link, with progress
/// and result counters. It only talks to the controller; the matching itself
/// lives in the coordinator.
class SpotifyImportPanel extends StatefulWidget {
  const SpotifyImportPanel({
    super.key,
    required this.controller,
    this.onOpenLibrary,
  });

  final AppController controller;
  final VoidCallback? onOpenLibrary;

  @override
  State<SpotifyImportPanel> createState() => _SpotifyImportPanelState();
}

class _SpotifyImportPanelState extends State<SpotifyImportPanel> {
  late final _flow = SpotifyImportFlow(widget.controller);

  AppController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _flow.load();
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      spotifyImportThemes[themeKindOf(context)]!.buildPage(
        context,
        SpotifyImportPageData(
          controller: widget.controller,
          flow: _flow,
          buildDefault: _buildDefault,
          onOpenLibrary: widget.onOpenLibrary,
        ),
      );

  /// The shared layout every theme starts from.
  Widget _buildDefault(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _flow]),
    builder: (context, _) {
      final running = _controller.spotifyMatching;
      final total = _controller.spotifyMatchTotal;
      final done = _controller.spotifyMatchDone;
      final error = _controller.error;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Importar de Spotify',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Sin iniciar sesión, sin Premium y sin cuenta de desarrollador. '
              'El audio siempre se busca después en YouTube.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            _ImportCard(
              title: 'Archivo de datos',
              icon: Icons.folder_zip_outlined,
              children: [
                const _Step(
                  number: '1',
                  text: 'Abre Spotify → Configuración → Privacidad.',
                ),
                const _Step(
                  number: '2',
                  text:
                      'Pulsa «Descargar tus datos» y espera el correo de '
                      'Spotify (puede tardar unos días).',
                ),
                const _Step(
                  number: '3',
                  text:
                      'Elige YourLibrary.json o el ZIP completo. Ahí están '
                      'tus «Me gusta», álbumes, artistas y listas.',
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _flow.busy || running ? null : _flow.pickArchive,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: Text(_flow.busy ? 'Importando…' : 'Elegir archivo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ImportCard(
              title: 'Lista pública',
              icon: Icons.link,
              children: [
                const _Step(
                  number: '1',
                  text: 'En Spotify abre «Canciones que te gustan».',
                ),
                const _Step(
                  number: '2',
                  text:
                      'Selecciona todo con Ctrl+A (Cmd+A en Mac) y añádelo a '
                      'una lista nueva.',
                ),
                const _Step(
                  number: '3',
                  text: 'Pon la lista en pública y pega su enlace aquí.',
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('spotify-import-link-field'),
                  controller: _flow.link,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Enlace de la lista',
                    hintText: 'https://open.spotify.com/playlist/…',
                  ),
                  onSubmitted: (_) => _flow.importLink(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _flow.busy || running
                          ? null
                          : _flow.importLink,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Importar enlace'),
                    ),
                    if (_flow.linkInfo != null)
                      OutlinedButton.icon(
                        key: const ValueKey('spotify-reimport'),
                        onPressed: _flow.busy ? null : _flow.reimport,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reimportar'),
                      ),
                  ],
                ),
                if (_flow.linkInfo != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Última lista: ${_flow.linkInfo!.name.isEmpty ? 'sin nombre' : _flow.linkInfo!.name}. '
                    'Reimportar solo añade las canciones nuevas.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
            if (running || total > 0) ...[
              const SizedBox(height: 12),
              _ImportCard(
                title: 'Progreso',
                icon: Icons.sync,
                children: [
                  Text(
                    running
                        ? 'Emparejando $done de $total canciones…'
                        : 'Último emparejamiento: $done de $total.',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: total == 0 ? null : (done / total).clamp(0, 1),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _CountChip(
                        label: 'Encontradas',
                        value: _controller.spotifyImportFound,
                      ),
                      _CountChip(
                        label: 'Dudosas',
                        value: _controller.spotifyImportDoubtful,
                      ),
                      _CountChip(
                        label: 'No encontradas',
                        value: _controller.spotifyImportMissing,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (running)
                        OutlinedButton.icon(
                          onPressed: _controller.cancelSpotifyMatch,
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Text('Cancelar'),
                        ),
                      if (!running &&
                          (_controller.spotifyImportDoubtful > 0 ||
                              _controller.tracks.any(
                                (track) => track.isPendingSpotifyMatch,
                              )))
                        TextButton.icon(
                          onPressed: () => _flow.reviewDoubtful(context),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Revisar dudosas'),
                        ),
                    ],
                  ),
                ],
              ),
            ],
            if (_flow.notice != null) ...[
              const SizedBox(height: 12),
              Text(
                _flow.notice!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _ImportCard extends StatelessWidget {
  const _ImportCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final modern = isModern(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: modern ? Colors.transparent : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: modern
              ? colors.outlineVariant
              : colors.outline.withValues(alpha: .35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Theme.of(context).colorScheme.secondaryContainer,
          ),
          child: Text(number, style: Theme.of(context).textTheme.labelSmall),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text('$label: $value'),
    );
  }
}
