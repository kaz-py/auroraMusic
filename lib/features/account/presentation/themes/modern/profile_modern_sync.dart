import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/account/application/snapshot_sync_service.dart';
import 'package:aurora_music/features/account/application/sync_overview.dart';
import 'package:aurora_music/features/account/data/request_budget.dart';
import 'package:aurora_music/features/account/presentation/themes/modern/profile_modern_overview.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';

const _iconBox = 38.0;
const _timeWidth = 104.0;
const _stateWidth = 102.0;
const _badgeHeight = 28.0;

/// Width under which the time column of a row is left out.
const _timeColumnFrom = 460.0;

/// «Sincronización»: one row per synced type with what it holds and what is
/// still to be uploaded.
class ModernSyncList extends StatelessWidget {
  const ModernSyncList({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => ModernSyncOverviewBuilder(
    controller: controller,
    builder: (context, overview) {
      final c = Cristal.of(context);
      final sync = controller.sync;
      final pending = overview?.pending ?? 0;
      return LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          'Sincronización',
                          style: Cristal.ui(19, weight: 800, color: c.text),
                        ),
                        Text(
                          _status(sync),
                          key: const ValueKey('account-status'),
                          style: Cristal.ui(13, weight: 500, color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  if (pending > 0)
                    _Badge(
                      label: pending == 1
                          ? '1 cambio pendiente'
                          : '$pending cambios pendientes',
                      color: c.accentStrong,
                      border: c.accent,
                    ),
                ],
              ),
            ),
            for (final row in overview?.rows ?? const <SyncRow>[])
              _SyncRowTile(
                row: row,
                lastSync: sync?.lastSync,
                showTime: box.maxWidth >= _timeColumnFrom,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
              child: Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 15, color: c.text2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Los cambios se guardan primero en este equipo y suben '
                      'al sincronizar.',
                      style: Cristal.ui(12, weight: 500, color: c.text2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  static String _status(SnapshotSyncService? sync) {
    if (sync == null) return 'Sin sincronizar todavía';
    if (sync.syncing) return 'Sincronizando…';
    if (sync.lastError != null) return sync.lastError!;
    if (sync.paused) return CloudBudgetExceeded.message;
    final last = sync.lastSync;
    return last == null
        ? 'Sin sincronizar todavía'
        : 'Última completa: ${shortAgo(last)}';
  }
}

class _SyncRowTile extends StatelessWidget {
  const _SyncRowTile({
    required this.row,
    required this.lastSync,
    required this.showTime,
  });

  final SyncRow row;
  final DateTime? lastSync;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final pending = row.pending > 0;
    final at = pending ? row.changedAt : lastSync;
    final (label, color, border) = pending
        ? ('${row.pending} por subir', c.accentStrong, c.accent)
        : lastSync == null
        ? ('Sin subir', c.text2, c.border)
        : ('Al día', c.signal, c.signal);
    return Padding(
      key: ValueKey('sync-row-${row.kind.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        children: [
          Container(
            width: _iconBox,
            height: _iconBox,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.border),
            ),
            child: Icon(syncKindIcon(row.kind), size: 18, color: c.text2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  syncKindName(row.kind),
                  style: Cristal.ui(
                    14,
                    weight: 700,
                    color: c.text,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  syncRowDetail(row),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cristal.ui(12, weight: 500, color: c.text2),
                ),
              ],
            ),
          ),
          if (showTime)
            SizedBox(
              width: _timeWidth,
              child: Text(
                at == null ? '' : shortAgo(at),
                textAlign: TextAlign.right,
                style: Cristal.mono(12, color: c.text2, tracking: 0),
              ),
            ),
          const SizedBox(width: 12),
          SizedBox(
            width: _stateWidth,
            child: _Badge(label: label, color: color, border: border),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.color,
    required this.border,
  });

  final String label;
  final Color color, border;

  @override
  Widget build(BuildContext context) => Container(
    height: _badgeHeight,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(_badgeHeight / 2),
      border: Border.all(color: border),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(label, style: Cristal.ui(12, weight: 600, color: color)),
    ),
  );
}
