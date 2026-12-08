import 'dart:async';
import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/library/data/local_file_metadata.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/slush_decor.dart';
import 'package:aurora_music/shared/widgets/slush_pages.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_studio_rows.dart';
import 'package:aurora_music/features/downloads/presentation/downloads_studio_style.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

class DownloadsStudioPage extends StatefulWidget {
  const DownloadsStudioPage({super.key, required this.controller});
  final AppController controller;
  @override
  State<DownloadsStudioPage> createState() => _DownloadsStudioPageState();
}

class _DownloadsStudioPageState extends State<DownloadsStudioPage> {
  Map<String, int> _sizes = {};
  String? _sizeSignature;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncSizes);
    _syncSizes();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncSizes);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DownloadsStudioPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncSizes);
      widget.controller.addListener(_syncSizes);
      _sizeSignature = null;
      _syncSizes();
    }
  }

  void _syncSizes() {
    final paths =
        widget.controller.downloads
            .where((j) => j.status == DownloadStatus.completed)
            .map((j) => j.localPath ?? j.track.localPath)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    final signature = widget.controller.downloads
        .map(
          (j) => '${j.id}|${j.localPath ?? j.track.localPath}|${j.status.name}',
        )
        .join('\u0000');
    if (signature == _sizeSignature) return;
    _sizeSignature = signature;
    unawaited(
      localFileSizes(paths).then((sizes) {
        if (mounted && signature == _sizeSignature) {
          setState(() => _sizes = sizes);
        }
      }),
    );
  }

  int _tab = 0;
  String _filter = '';
  void _pending(String feature) => showUndoSnackBar(
    ScaffoldMessenger.maybeOf(context),
    Text('$feature: no implementado todavía.'),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final c = widget.controller;
        final complete = c.downloads
            .where((j) => j.status == DownloadStatus.completed)
            .toList();
        final active = c.downloads
            .where(
              (j) =>
                  j.status == DownloadStatus.queued ||
                  j.status == DownloadStatus.downloading,
            )
            .toList();
        final conflicts = c.downloads
            .where(
              (j) =>
                  j.status == DownloadStatus.failed ||
                  j.status == DownloadStatus.cancelled,
            )
            .toList();
        final rows =
            (_tab == 0
                    ? complete
                    : _tab == 1
                    ? active
                    : conflicts)
                .where(
                  (j) =>
                      '${j.track.title} ${j.track.artist} ${downloadFormat(j)}'
                          .toLowerCase()
                          .contains(_filter.toLowerCase()),
                )
                .toList();
        // Slush: relleno menta (tema) y etiqueta de tinta; blanco sobre menta no se lee.
        Widget tabChip(int tab, String label) {
          final brasa = isBrasa(context);
          final slush = isSlush(context);
          final modern = isModern(context) && !slush;
          final selected = _tab == tab;
          if (slush) {
            return SlushChip(
              label,
              color: context.slush.paper,
              selected: selected,
              onTap: () => setState(() => _tab = tab),
            );
          }
          return ChoiceChip(
            showCheckmark: !isModern(context) && !brasa,
            selectedColor: brasa
                ? Brasa.cream
                : modern
                ? Tracky.navy
                : null,
            shape: slush
                ? null
                : RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      brasa
                          ? 9999
                          : modern
                          ? 8
                          : 4,
                    ),
                  ),
            label: Text(label),
            selected: selected,
            labelStyle: brasa && selected
                ? const TextStyle(color: Colors.black)
                : modern && selected
                ? const TextStyle(color: Colors.white)
                : null,
            onSelected: (_) => setState(() => _tab = tab),
          );
        }

        final desktop =
            constraints.maxWidth >= 960 &&
            MediaQuery.textScalerOf(context).scale(1) < 1.5;
        return ListView(
          padding: EdgeInsets.all(
            isSlush(context)
                ? SlushSpacing.margin(constraints.maxWidth)
                : constraints.maxWidth < 600
                ? 16
                : 24,
          ),
          children: [
            downloadPanel(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CONSOLA DE DEPÓSITO LOCAL  /  MATRIZ DE BLOQUES DE AUDIO',
                    style: downloadStamp(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Depósito Local & Archivo Físico',
                        style: isSlush(context)
                            ? slushHeadline(
                                26,
                                height: 1.15,
                                color: context.slush.ink,
                              )
                            : const TextStyle(
                                fontFamily: 'Newsreader',
                                fontSize: 36,
                                height: 1.2,
                              ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed:
                                c.canConfigureDownloadDirectory &&
                                    !c.configuringDownloadDirectory
                                ? c.chooseDownloadDirectory
                                : null,
                            icon: const Icon(
                              StudioSymbols.driveFileMove,
                              size: 18,
                            ),
                            label: Text(
                              c.configuringDownloadDirectory
                                  ? 'Abriendo selector…'
                                  : 'Cambiar carpeta',
                            ),
                          ),
                          FilledButton.icon(
                            style: isSlush(context)
                                ? FilledButton.styleFrom(
                                    backgroundColor: Slush.mint,
                                    foregroundColor: Slush.ink,
                                    minimumSize: const Size(
                                      SlushControl.touch,
                                      SlushControl.touch,
                                    ),
                                    side: context.slush.border,
                                  )
                                : null,
                            onPressed: c.openDownloadDirectory,
                            icon: const Icon(StudioSymbols.folder, size: 18),
                            label: Text(
                              c.canConfigureDownloadDirectory
                                  ? 'Explorador Windows'
                                  : 'Abrir carpeta',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  downloadWell(
                    context,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Carpeta de descargas',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          c.downloadsDirectoryPath,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Los cambios se aplican a las próximas descargas.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  downloadWell(
                    context,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 24,
                          runSpacing: 8,
                          children: [
                            Text(
                              '${_sizes.isEmpty ? 'Tamaño no medido' : '${downloadBytes(_sizes.values.fold(0, (sum, size) => sum + size))} medidos'} · ${complete.length} archivos descargados',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text('${active.length} en progreso'),
                            Text('${conflicts.length} requieren atención'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            isSlush(context)
                                ? SlushRadius.pill
                                : isBrasa(context)
                                ? 9999
                                : isModern(context)
                                ? 8
                                : 3,
                          ),
                          child: LinearProgressIndicator(
                            value: c.downloads.isEmpty
                                ? 0
                                : complete.length / c.downloads.length,
                            minHeight: isSlush(context)
                                ? 6
                                : isBrasa(context)
                                ? 4
                                : 10,
                            color: isSlush(context)
                                ? Slush.mint
                                : isBrasa(context)
                                ? Brasa.cream
                                : isModern(context)
                                ? Tracky.mint
                                : Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                            backgroundColor: isSlush(context)
                                ? context.slush.paper
                                : Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHigh,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Archivos de Aurora · Espacio libre y fidelidad de audio no medidos',
                          style: downloadStamp(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                tabChip(0, 'Descargadas  ${complete.length}'),
                tabChip(1, 'En progreso  ${active.length}'),
                tabChip(2, 'Conflictos / Re-sincronizar  ${conflicts.length}'),
                TextButton.icon(
                  onPressed: c.importFiles,
                  icon: const Icon(StudioSymbols.uploadFile),
                  label: const Text('Importar archivos externos'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: c.importFiles,
                  icon: const Icon(StudioSymbols.findInPage),
                  label: const Text('Escanear nuevos archivos'),
                ),
                const Text('Selecciona los archivos que quieras importar.'),
                OutlinedButton.icon(
                  onPressed: () => _pending('Exportar a USB'),
                  icon: const Icon(StudioSymbols.usb),
                  label: const Text('Exportar a USB · pendiente'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 10,
                  color: isSlush(context)
                      ? Slush.orange
                      : isBrasa(context)
                      ? Brasa.accent
                      : Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'COLA DE ESCRITURA EN DISCO EN TIEMPO REAL',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (active.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No hay descargas pendientes.',
                  style: isSlush(context)
                      ? TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.slush.ink2,
                        )
                      : null,
                ),
              )
            else if (desktop)
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: active
                    .map(
                      (j) => SizedBox(
                        width: (constraints.maxWidth - 64) / 2,
                        child: DownloadJobCard(controller: c, job: j),
                      ),
                    )
                    .toList(),
              )
            else
              ...active.map((j) => DownloadJobCard(controller: c, job: j)),
            const SizedBox(height: 24),
            downloadPanel(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pistas Descargadas Recientemente al Depósito Local',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _tab == 0
                        ? 'Archivos disponibles sin conexión. El formato corresponde a la extensión del archivo.'
                        : 'Estado de las descargas de Aurora.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: isSlush(context)
                        ? const InputDecoration(
                            labelText: 'Filtrar por pista o formato',
                            suffixIcon: Icon(StudioSymbols.search),
                          )
                        : const InputDecoration(
                            labelText: 'Filtrar por pista o formato',
                            suffixIcon: Icon(StudioSymbols.search),
                            border: OutlineInputBorder(),
                          ),
                    onChanged: (value) => setState(() => _filter = value),
                  ),
                  const SizedBox(height: 16),
                  if (rows.isEmpty)
                    isSlush(context)
                        ? SizedBox(
                            height: 340,
                            child: SlushEmpty(
                              icon: Icons.download_outlined,
                              title: c.downloads.isEmpty
                                  ? 'Aún no hay descargas'
                                  : 'Sin resultados',
                              message: c.downloads.isEmpty
                                  ? 'Aún no hay descargas. Elige Descargar audio en el menú de una canción.'
                                  : 'Sin archivos para esta selección.',
                              sticker: 'VACÍO',
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              c.downloads.isEmpty
                                  ? 'Aún no hay descargas. Elige Descargar audio en el menú de una canción.'
                                  : 'Sin archivos para esta selección.',
                            ),
                          )
                  else if (desktop)
                    DownloadsTable(controller: c, jobs: rows, sizes: _sizes)
                  else
                    ...rows.map(
                      (j) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: DownloadJobCard(controller: c, job: j),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Mostrando ${rows.length} de ${c.downloads.length} descargas locales',
                    style: downloadStamp(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final feature in [
                  'Auditoría CRC & Hash',
                  'Motor de Escritura Directa',
                  'Respaldo Automático',
                ])
                  SizedBox(
                    width: desktop
                        ? (constraints.maxWidth - 80) / 3
                        : double.infinity,
                    child: downloadPanel(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            feature,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'No implementado. Aurora no certifica integridad acústica, escritura directa ni copias de seguridad automáticas.',
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => _pending(feature),
                            child: const Text('Pendiente'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
