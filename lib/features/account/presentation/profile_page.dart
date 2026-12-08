import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/lastfm/application/lastfm_service.dart';
import 'package:aurora_music/features/lastfm/application/lastfm_stats.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/account/presentation/profile_page_data.dart';
import 'package:aurora_music/features/account/presentation/profile_theme.dart';

/// Profile with Last.fm listening stats. Keeps the range and the stats future;
/// the active theme lays them out (see `profile_theme.dart`).
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.controller});
  final AppController controller;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  StatsRange _range = StatsRange.month;
  Future<ListenStats>? _future;

  LastfmService? get _lb => widget.controller.lastfm;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool force = false}) {
    final lb = _lb;
    _future = lb != null && lb.connected
        ? lb.stats(_range, force: force)
        : null;
  }

  Future<ListenStats>? _statsFuture() {
    final lb = _lb;
    if (lb == null || !lb.connected) {
      _future = null;
      return null;
    }
    return _future ??= lb.stats(_range);
  }

  @override
  Widget build(BuildContext context) =>
      profileThemes[themeKindOf(context)]!.buildPage(
        context,
        ProfilePageData(
          controller: widget.controller,
          lastfm: _lb,
          range: _range,
          statsFuture: _statsFuture,
          onRange: (r) => setState(() {
            _range = r;
            _load();
          }),
          onRefresh: () => setState(() => _load(force: true)),
        ),
      );
}
