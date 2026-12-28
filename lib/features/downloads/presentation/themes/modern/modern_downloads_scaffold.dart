import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Shell sections of the two tabs of the board.
const _localSection = 3;
const _videoSection = 11;

/// Content width from which the "En curso" panel sits beside the files.
const _twoColumns = 860.0;
const _panelWidth = 360.0;
const _columnGap = 36.0;

/// Board page of the downloads: title, tabs, the files and the side panel.
class ModernDownloadsScaffold extends StatefulWidget {
  const ModernDownloadsScaffold({
    super.key,
    required this.videoTab,
    required this.files,
    required this.panel,
    required this.onSection,
  });

  /// Switches between the two tabs.
  final ValueChanged<int>? onSection;

  final bool videoTab;
  final Widget files;

  /// Builds the side panel; [hide] is null when the panel cannot be hidden.
  final Widget Function(VoidCallback? hide) panel;

  @override
  State<ModernDownloadsScaffold> createState() =>
      _ModernDownloadsScaffoldState();
}

class _ModernDownloadsScaffoldState extends State<ModernDownloadsScaffold> {
  bool _panelOpen = true;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, box) {
        final padding = modernPagePadding(box.maxWidth);
        final columns = box.maxWidth - padding.horizontal >= _twoColumns;
        return ListView(
          padding: padding,
          children: [
            _header(context, columns),
            const SizedBox(height: 22),
            if (!columns) ...[
              widget.panel(null),
              const SizedBox(height: 22),
              widget.files,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: widget.files),
                  if (_panelOpen) ...[
                    const SizedBox(width: _columnGap),
                    SizedBox(
                      width: _panelWidth,
                      child: widget.panel(
                        () => setState(() => _panelOpen = false),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        );
      },
    ),
  );

  Widget _header(BuildContext context, bool columns) {
    final c = Cristal.of(context);
    final title = Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Semantics(
        header: true,
        child: Text(
          'Descargas',
          style: Cristal.ui(
            44,
            weight: 800,
            color: c.text,
            tracking: -.03,
            height: 1,
          ),
        ),
      ),
    );
    final tabs = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: c.border),
      ),
      child: Wrap(
        spacing: 4,
        children: [
          _Tab(
            label: 'Descargas locales',
            selected: !widget.videoTab,
            section: _localSection,
            compact: !columns,
            onSection: widget.onSection,
          ),
          _Tab(
            label: 'Descargar vídeos',
            selected: widget.videoTab,
            section: _videoSection,
            compact: !columns,
            onSection: widget.onSection,
          ),
        ],
      ),
    );
    final reveal = columns && !_panelOpen
        ? ModernOutlineButton(
            label: 'Mostrar panel',
            icon: Icons.view_sidebar_outlined,
            radius: 22,
            onPressed: () => setState(() => _panelOpen = true),
          )
        : null;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [title, tabs],
          ),
        ),
        ?reveal,
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.section,
    required this.compact,
    required this.onSection,
  });

  final ValueChanged<int>? onSection;

  /// Tighter text and padding so both tabs share a phone row.
  final bool compact;

  final String label;
  final bool selected;
  final int section;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: selected || onSection == null ? null : () => onSection!(section),
        child: Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? c.accent : Colors.transparent),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: Cristal.ui(
                compact ? 14 : 15,
                weight: 700,
                color: selected ? c.accentStrong : c.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
