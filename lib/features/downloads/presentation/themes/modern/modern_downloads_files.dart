import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Width from which the rows keep every column of the board.
const _tableWidth = 560.0;

const _coverColumn = 44.0;
const _formatColumn = 96.0;
const _sizeColumn = 72.0;
const _actionColumn = 40.0;
const _gap = 16.0;
const _headerHeight = 18.0;

/// Folder bar of the board: path, summary and the folder actions.
class ModernFolderBar extends StatelessWidget {
  const ModernFolderBar({
    super.key,
    required this.path,
    required this.summary,
    required this.onOpen,
    this.onChange,
    this.changing = false,
    this.showChange = false,
  });

  final String path, summary;
  final VoidCallback? onOpen, onChange;
  final bool changing, showChange;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          path,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Cristal.mono(14, color: c.text, tracking: 0),
        ),
        const SizedBox(height: 4),
        Text(
          summary,
          style: Cristal.ui(13, weight: 500, color: c.text2, height: 1.35),
        ),
      ],
    );
    final actions = [
      if (onOpen != null)
        ModernOutlineButton(
          label: 'Abrir carpeta',
          height: 40,
          radius: 20,
          onPressed: onOpen,
        ),
      if (showChange)
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: c.text,
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            textStyle: Cristal.ui(15, weight: 700),
          ),
          onPressed: onChange,
          child: Text(changing ? 'Abriendo selector…' : 'Cambiar carpeta'),
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 11, 11, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final head = Row(
            children: [
              Icon(Icons.folder_outlined, size: 20, color: c.text2),
              const SizedBox(width: 12),
              Expanded(child: text),
              if (box.maxWidth >= _tableWidth)
                for (final action in actions) ...[
                  const SizedBox(width: 12),
                  action,
                ],
            ],
          );
          if (box.maxWidth >= _tableWidth || actions.isEmpty) return head;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              head,
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          );
        },
      ),
    );
  }
}

/// Column headings of the files table. [album] is omitted for videos.
class ModernFilesHeader extends StatelessWidget {
  const ModernFilesHeader({super.key, this.album = true, this.trailing});

  final bool album;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final style = Cristal.ui(13, weight: 600, color: c.text3);
    return LayoutBuilder(
      builder: (context, box) => Container(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: box.maxWidth < _tableWidth
            ? Row(
                children: [
                  Expanded(child: Text('Título', style: style)),
                  ?trailing,
                ],
              )
            : _Columns(
                height: _headerHeight,
                cover: const SizedBox.shrink(),
                title: Text('Título', style: style),
                album: album ? Text('Álbum', style: style) : null,
                format: Text('Formato', style: style),
                size: Text('Tamaño', textAlign: TextAlign.right, style: style),
                action: trailing ?? const SizedBox.shrink(),
              ),
      ),
    );
  }
}

/// One downloaded file.
class ModernFileRow extends StatelessWidget {
  const ModernFileRow({
    super.key,
    required this.cover,
    required this.title,
    required this.format,
    required this.size,
    this.subtitle,
    this.album,
    this.hasAlbum = true,
    this.action,
    this.onTap,
  });

  final Widget cover;
  final String title, format, size;
  final String? subtitle, album;
  final bool hasAlbum;
  final Widget? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final muted = Cristal.ui(13, weight: 500, color: c.text2, height: 1.35);
    Widget line(String text, TextStyle style) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final sizeText = Text(
      size,
      textAlign: TextAlign.right,
      style: Cristal.mono(13, color: c.text2, tracking: 0),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth + 24 < _tableWidth;
            final heading = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(title, Cristal.ui(15, weight: 700, color: c.text)),
                if (subtitle != null || narrow) ...[
                  const SizedBox(height: 3),
                  line(
                    narrow ? [?subtitle, format, size].join(' · ') : subtitle!,
                    muted,
                  ),
                ],
              ],
            );
            if (narrow) {
              return Row(
                children: [
                  cover,
                  const SizedBox(width: 12),
                  Expanded(child: heading),
                  ?action,
                ],
              );
            }
            return _Columns(
              cover: cover,
              title: heading,
              album: hasAlbum ? line(album ?? '—', muted) : null,
              format: Align(
                alignment: Alignment.centerLeft,
                child: _FormatBadge(format),
              ),
              size: sizeText,
              action: action ?? const SizedBox.shrink(),
            );
          },
        ),
      ),
    );
  }
}

class _Columns extends StatelessWidget {
  const _Columns({
    required this.cover,
    required this.title,
    required this.album,
    required this.format,
    required this.size,
    required this.action,
    this.height = _coverColumn,
  });

  final double height;
  final Widget cover, title, format, size, action;
  final Widget? album;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: _coverColumn, child: cover),
      const SizedBox(width: _gap),
      Expanded(flex: 10, child: title),
      if (album != null) ...[
        const SizedBox(width: _gap),
        Expanded(flex: 8, child: album!),
      ],
      const SizedBox(width: _gap),
      SizedBox(width: _formatColumn, child: format),
      const SizedBox(width: _gap),
      SizedBox(width: _sizeColumn, child: size),
      const SizedBox(width: _gap),
      // The action keeps its tap area without making the row taller.
      SizedBox(
        width: _actionColumn,
        height: height,
        child: OverflowBox(
          minHeight: 0,
          maxHeight: _actionColumn,
          child: action,
        ),
      ),
    ],
  );
}

class _FormatBadge extends StatelessWidget {
  const _FormatBadge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.signal),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: Cristal.mono(12, color: c.signal, tracking: 0, height: 1),
      ),
    );
  }
}

/// Empty or informative line of the files column.
class ModernFilesNote extends StatelessWidget {
  const ModernFilesNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => ModernPanel(
    radius: 18,
    padding: const EdgeInsets.all(20),
    child: Text(
      text,
      style: Cristal.ui(14, weight: 500, color: Cristal.of(context).text2),
    ),
  );
}
