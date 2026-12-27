/// Modern 72 px icon rail of the boards: 48 px items with an accent outline
/// when active and a hover label with the shortcut to their right. It is the
/// whole sidebar of the theme. Owner: Modern theme.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:aurora_music/core/feature_flags.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/features/shell/presentation/modern_rail_menu.dart';
import 'package:aurora_music/features/shell/presentation/shell_sections.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_glyph.dart';
import 'package:aurora_music/shared/widgets/studio_symbols.dart';

/// Width of the rail.
const double kModernRailWidth = 72;

const _itemGap = 4.0;

/// Window height below which the items shrink so every one stays on screen.
const _compactHeight = 820.0;
const _itemSize = 48.0;
const _compactItemSize = 40.0;

/// «Ctrl+3» -> «Ctrl 3» (the boards' mono format).
String modernShortcutText(ShortcutService? s, ShortcutId id) =>
    s == null ? '' : s.labelOf(id).replaceAll('+', ' ');

/// One rail destination.
typedef _Entry = ({int id, ModernGlyphData glyph, ShortcutId? shortcut});

const _primary = <_Entry>[
  (id: 0, glyph: ModernGlyphs.home, shortcut: ShortcutId.home),
  (id: 1, glyph: ModernGlyphs.search, shortcut: ShortcutId.search),
  (id: 2, glyph: ModernGlyphs.library, shortcut: ShortcutId.library),
  (id: 8, glyph: ModernGlyphs.dj, shortcut: null),
  (id: 3, glyph: ModernGlyphs.download, shortcut: ShortcutId.downloads),
];

const _secondary = <_Entry>[
  (id: 9, glyph: ModernGlyphs.jam, shortcut: ShortcutId.jam),
  (id: 14, glyph: ModernGlyphs.friends, shortcut: null),
  (id: 12, glyph: ModernGlyphs.artists, shortcut: null),
  (id: 13, glyph: ModernGlyphs.equalizerKnobs, shortcut: ShortcutId.equalizer),
  (id: 5, glyph: ModernGlyphs.queue, shortcut: null),
  (id: 4, glyph: ModernGlyphs.vinyl, shortcut: null),
];

/// Rail names that differ from the page titles.
const _labels = {3: 'Descargas', 5: 'Cola'};

class ModernRail extends StatelessWidget {
  const ModernRail({
    super.key,
    required this.selected,
    required this.onNavigate,
    this.shortcuts,
    this.friendsBadge = 0,
    this.avatar,
    this.profileName = '',
    this.onProfile,
  });

  final int selected;
  final ValueChanged<int> onNavigate;
  final ShortcutService? shortcuts;
  final int friendsBadge;
  final Uint8List? avatar;
  final String profileName;
  final void Function(BuildContext anchor)? onProfile;

  Widget _item(_Entry e, bool compact) => _RailItem(
    size: compact ? _compactItemSize : _itemSize,
    label: _labels[e.id] ?? shellSectionTitles[e.id]!,
    shortcut: e.shortcut == null
        ? ''
        : modernShortcutText(shortcuts, e.shortcut!),
    glyph: e.glyph,
    // The video downloads view is a tab of Downloads.
    active: (selected == 11 ? 3 : selected) == e.id,
    badge: e.id == 14 ? friendsBadge : 0,
    onTap: () => onNavigate(e.id),
  );

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Container(
      width: kModernRailWidth,
      decoration: BoxDecoration(
        color: c.glass,
        border: Border(right: BorderSide(color: c.border)),
      ),
      // Short windows scroll instead of overflowing.
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 14, 0, 16),
                child: _column(context, c, box.maxHeight < _compactHeight),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _column(BuildContext context, Cristal c, bool compact) {
    final gap = SizedBox(height: compact ? 2 : _itemGap);
    return Column(
      children: [
        _brand(c),
        SizedBox(height: compact ? 8 : 18),
        for (final e in _primary) ...[gap, _item(e, compact)],
        gap,
        Container(
          width: 28,
          height: 1,
          margin: EdgeInsets.symmetric(vertical: compact ? 6 : 10),
          color: c.border,
        ),
        for (final e in _secondary)
          if (e.id != 14 || cloudServicesEnabled) ...[gap, _item(e, compact)],
        const Spacer(),
        _RailItem(
          size: compact ? _compactItemSize : _itemSize,
          label: 'Ajustes',
          shortcut: '',
          glyph: ModernGlyphs.settings,
          active: selected == 7,
          onTap: () => onNavigate(7),
        ),
        SizedBox(height: compact ? 4 : 8),
        _profile(c),
      ],
    );
  }

  Widget _brand(Cristal c) => Semantics(
    button: true,
    label: 'Aurora, ir a Inicio',
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onNavigate(0),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.accent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: ModernGlyph(ModernGlyphs.logo, color: c.onAccent),
      ),
    ),
  );

  Widget _profile(Cristal c) {
    final name = profileName.trim();
    final fallback = name.isEmpty
        ? Icon(StudioSymbols.person, size: 20, color: c.accent)
        : Text(
            name.characters.first.toUpperCase(),
            style: Cristal.ui(15, weight: 800, color: c.accent, height: 1),
          );
    return Builder(
      builder: (anchor) => _RailTip(
        label: 'Perfil y cuenta',
        child: Semantics(
          button: true,
          label: 'Perfil y cuenta',
          excludeSemantics: true,
          child: InkResponse(
            key: const ValueKey('modern-rail-profile'),
            radius: 24,
            onTap: () => showModernRailMenu(
              anchor,
              onNavigate: onNavigate,
              onAccount: () =>
                  onProfile == null ? onNavigate(7) : onProfile!(anchor),
            ),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.accentSoft,
              ),
              child: avatar == null
                  ? fallback
                  : ClipOval(
                      child: Image.memory(
                        avatar!,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => fallback,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.label,
    required this.shortcut,
    required this.glyph,
    required this.active,
    required this.onTap,
    required this.size,
    this.badge = 0,
  });

  final String label, shortcut;
  final ModernGlyphData glyph;
  final bool active;
  final VoidCallback onTap;
  final int badge;

  /// Height of the item; the width stays the board's.
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return _RailTip(
      label: label,
      shortcut: shortcut,
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            width: _itemSize,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: active ? Border.all(color: c.accent) : null,
            ),
            child: Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              child: ModernGlyph(
                glyph,
                size: 22,
                color: active ? c.accent : c.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hover or keyboard-focus label to the right of a rail control.
class _RailTip extends StatefulWidget {
  const _RailTip({
    required this.label,
    required this.child,
    this.shortcut = '',
  });

  final String label, shortcut;
  final Widget child;

  @override
  State<_RailTip> createState() => _RailTipState();
}

class _RailTipState extends State<_RailTip> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  bool _hover = false, _focus = false;

  void _update({bool? hover, bool? focus}) {
    _hover = hover ?? _hover;
    _focus = focus ?? _focus;
    _hover || _focus ? _portal.show() : _portal.hide();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: _link,
    child: OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _label,
      child: MouseRegion(
        onEnter: (_) => _update(hover: true),
        onExit: (_) => _update(hover: false),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (v) => _update(focus: v),
          child: widget.child,
        ),
      ),
    ),
  );

  Widget _label(BuildContext context) {
    final c = Cristal.of(context);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        targetAnchor: Alignment.centerRight,
        followerAnchor: Alignment.centerLeft,
        offset: const Offset(10, 0),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  c.dark ? const Color(0xf5151925) : const Color(0xf0ffffff),
                  c.canvas,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.label,
                    style: Cristal.ui(13, color: c.text, height: 1),
                  ),
                  if (widget.shortcut.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Text(
                      widget.shortcut,
                      style: Cristal.mono(
                        12,
                        color: c.text3,
                        tracking: 0,
                        height: 1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
