import 'package:flutter/material.dart';

import 'package:aurora_music/features/settings/presentation/settings_account_sections.dart';
import 'package:aurora_music/features/settings/presentation/settings_layout.dart';
import 'package:aurora_music/features/settings/presentation/settings_page_data.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_appearance.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_controls.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_groups.dart';
import 'package:aurora_music/features/settings/presentation/themes/modern/settings_modern_nav.dart';
import 'package:aurora_music/shared/theme/modern_back_scope.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

/// Width of the side navigation column on wide layouts.
const _navColumnWidth = 280.0;

/// Gap between the navigation column and the group content.
const _columnGap = 48.0;

/// Gap between the blocks of one group.
const _blockGap = 30.0;

/// Gap between the navigation heading and the group content on narrow layouts.
const _stackedGap = 16.0;

/// Window width from which the shell shows its sidebar.
const _shellRailWidth = 600.0;

/// Top offset of the group content, level with the navigation heading.
const _contentTop = 8.0;

/// Width from which the navigation sits beside the content.
const _sideBySideWidth = 860.0;

/// A navigation group that has content on this build or account.
typedef _VisibleGroup = ({
  int index,
  ModernSettingsGroup group,
  List<SettingsSection> sections,
});

/// Modern settings page: a grouped side navigation and the selected group.
/// Keeps the selected group in its own state; the shell's legacy tab index
/// only picks the group on open (see [modernGroupForLegacyTab]).
class ModernSettingsPage extends StatefulWidget {
  const ModernSettingsPage({super.key, required this.data});

  final SettingsPageData data;

  @override
  State<ModernSettingsPage> createState() => _ModernSettingsPageState();
}

class _ModernSettingsPageState extends State<ModernSettingsPage> {
  late int _group;

  /// The account page replaces the settings while it is open.
  bool _account = false;

  @override
  void initState() {
    super.initState();
    _group = modernGroupForLegacyTab(widget.data.selectedTab);
  }

  @override
  void didUpdateWidget(ModernSettingsPage old) {
    super.didUpdateWidget(old);
    // The profile menu reopens Settings on a category: follow it.
    if (old.data.openSerial != widget.data.openSerial) {
      _group = modernGroupForLegacyTab(widget.data.selectedTab);
      _account = false;
    }
  }

  /// With the sidebar shell the account page stays inside it; on phones it is
  /// a route of its own, so the system back button closes it.
  void _openAccount() {
    if (MediaQuery.sizeOf(context).width >= _shellRailWidth) {
      setState(() => _account = true);
      return;
    }
    final controller = widget.data.controller;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            Scaffold(body: SafeArea(child: accountPage(controller))),
      ),
    );
  }

  List<_VisibleGroup> _visibleGroups(BuildContext context) {
    final ctx = modernSettingsContext(
      context,
      widget.data,
      onOpenAccount: _openAccount,
    );
    final groups = <_VisibleGroup>[];
    for (var i = 0; i < modernSettingsGroups.length; i++) {
      final group = modernSettingsGroups[i];
      final sections = [for (final build in group.sections) ?build(ctx)];
      if (group.appearance || sections.isNotEmpty) {
        groups.add((index: i, group: group, sections: sections));
      }
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    if (_account) {
      return ModernBackScope(
        onBack: () => setState(() => _account = false),
        child: accountPage(widget.data.controller),
      );
    }
    final groups = _visibleGroups(context);
    final current = groups.firstWhere(
      (g) => g.index == _group,
      orElse: () => groups.first,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final padding = modernPagePadding(box.maxWidth);
        final sideBySide = box.maxWidth >= _sideBySideWidth;
        final nav = ModernSettingsNav(
          stacked: sideBySide,
          items: [
            for (final g in groups)
              ModernNavItem(
                label: g.group.label,
                icon: g.group.icon,
                selected: g.index == current.index,
                onTap: () => setState(() => _group = g.index),
              ),
          ],
        );
        final blocks = _groupBlocks(current);
        if (!sideBySide) {
          return ListView(
            padding: padding,
            children: [
              nav,
              const SizedBox(height: _stackedGap),
              ...blocks,
            ],
          );
        }
        // The columns scroll under the floating player, so the clearance
        // belongs to the lists and not to the page.
        return Padding(
          padding: padding.copyWith(bottom: 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _navColumnWidth,
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: padding.bottom),
                  child: nav,
                ),
              ),
              const SizedBox(width: _columnGap),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    top: _contentTop,
                    bottom: padding.bottom,
                  ),
                  children: blocks,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Content of the selected group: the appearance controls first, then its
  /// shared sections, each followed by the block gap.
  List<Widget> _groupBlocks(_VisibleGroup current) => [
    if (current.group.appearance)
      _spaced(ModernAppearanceSettings(controller: widget.data.controller)),
    if (current.group.account) _spaced(_AccountEntry(onTap: _openAccount)),
    for (final section in current.sections)
      _spaced(_SectionBlock(section: section)),
  ];

  Widget _spaced(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: _blockGap),
    child: child,
  );
}

/// One shared settings section, drawn with the Modern heading.
class _SectionBlock extends StatelessWidget {
  const _SectionBlock({required this.section});

  final SettingsSection section;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ModernSettingsHeading(title: section.title, subtitle: section.subtitle),
      const SizedBox(height: 14),
      ...section.builder(),
    ],
  );
}

/// Entry to the account page, first in «Cuenta y servicios».
class _AccountEntry extends StatelessWidget {
  const _AccountEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: ModernOutlineButton(
      key: const ValueKey('settings-open-account'),
      label: 'Cuenta y sincronización',
      icon: Icons.manage_accounts_outlined,
      onPressed: onTap,
    ),
  );
}
