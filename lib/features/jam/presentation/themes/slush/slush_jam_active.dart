import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/shared/theme/accent_transition.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/theme/slush_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/features/jam/presentation/jam_add_sheet.dart';
import 'package:aurora_music/features/jam/presentation/jam_flows.dart';
import 'package:aurora_music/features/jam/presentation/jam_qr_code.dart';
import 'package:aurora_music/features/jam/presentation/jam_session_panel.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';
import 'package:aurora_music/features/jam/presentation/themes/slush/slush_jam_chrome.dart';

/// Jam with an active session, using the Slush composition.
class SlushJamActive extends StatelessWidget {
  const SlushJamActive({super.key, required this.controller});
  final JamController controller;
  JamController get c => controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) =>
        SlushJamColumns(left: _left(context), right: _right(context)),
  );

  Widget _left(BuildContext context) {
    final s = c.service;
    final invite = s.invite;
    final remote = invite?.isRemote == true;
    final p = context.slush;
    final people = [
      for (final q in s.participants)
        if (q.connected) q,
    ];
    Future<void> copy(String text, String done) async {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(done));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlushJamHero(live: s.connected),
        const SizedBox(height: SlushSpacing.s12),
        Wrap(
          spacing: SlushSpacing.s8,
          runSpacing: SlushSpacing.s8,
          children: [
            SlushPill(
              s.connected
                  ? (s.isRemote
                        ? '● EN VIVO · EN LÍNEA'
                        : '● EN VIVO · RED LOCAL')
                  : 'SIN CONEXIÓN',
              color: s.connected ? Slush.mint : Slush.orange,
            ),
            SlushPill(
              c.listeningTogether ? 'SINCRONIZADA' : 'SOLO AÑADIR',
              color: Slush.lilac,
            ),
            SlushPill('ANFITRIÓN: ${c.hostName}', color: Slush.yellow),
          ],
        ),
        const SizedBox(height: SlushSpacing.s24),
        if (invite != null)
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(SlushSpacing.s16),
                decoration: slushJamDecoration(
                  context,
                  Slush.violet,
                  SlushRadius.r24,
                  shadow: true,
                ),
                child: Wrap(
                  spacing: SlushSpacing.s16,
                  runSpacing: SlushSpacing.s12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    slushQrFrame(
                      context,
                      JamQrCode(data: invite.encode(), size: 160),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ESCANEA PARA UNIRTE',
                            style: TextStyle(
                              fontFamily: 'Bricolage Grotesque',
                              fontWeight: FontWeight.w800,
                              fontVariations: [FontVariation('wght', 800)],
                              fontSize: 22,
                              height: 1.2,
                              color: Slush.onViolet,
                            ),
                          ),
                          const SizedBox(height: SlushSpacing.s4),
                          Text(
                            remote ? 'o ingresá el código' : 'red local',
                            style: const TextStyle(
                              color: Slush.onViolet,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: SlushSpacing.s8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: SelectableText(
                              remote ? invite.code : invite.endpoint,
                              style: jamCodeStyle(
                                remote ? 32 : 24,
                                color: Slush.onViolet,
                                spacing: remote ? 3 : 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: SlushSpacing.s12),
                          OutlinedButton(
                            style: jamOnVioletButton(context),
                            onPressed: () => copy(
                              remote
                                  ? 'Únete a mi Jam en Aurora: ${invite.encode()} (código ${invite.code})'
                                  : invite.encode(),
                              'Enlace copiado. Compártelo solo con quien quieras.',
                            ),
                            child: const Text('COPIAR ENLACE'),
                          ),
                          JamInviteFriendButton(
                            jam: c,
                            style: jamOnVioletButton(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (s.connected)
                Positioned(
                  right: -6,
                  top: -20,
                  child: SlushJamPopIn(
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Slush.mint,
                        shape: BoxShape.circle,
                        border: Border.fromBorderSide(p.border),
                      ),
                      child: const Icon(
                        Icons.check,
                        size: 28,
                        color: Slush.ink,
                        semanticLabel: 'Conectado',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: SlushSpacing.s24),
        Text(
          '${c.peopleCount} ${c.peopleCount == 1 ? 'persona' : 'personas'} en la sala',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: SlushSpacing.s8),
        for (final (i, person) in people.indexed) ...[
          if (i > 0) const Divider(),
          _person(context, person),
        ],
        if (people.isNotEmpty) const Divider(),
        _invitePerson(context),
        if (!s.connected || c.error != null || c.bridge.warning != null) ...[
          const SizedBox(height: SlushSpacing.s12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(SlushSpacing.s12),
            decoration: slushJamDecoration(
              context,
              Slush.yellow,
              SlushRadius.r16,
            ),
            child: Text(
              c.bridge.warning ??
                  c.error ??
                  'Sin conexión con la Jam. Pulsa reconectar.',
              style: const TextStyle(color: Slush.ink, fontSize: 14),
            ),
          ),
          if (!s.connected)
            TextButton(
              onPressed: c.busy ? null : c.reconnect,
              child: const Text('RECONECTAR'),
            ),
        ],
      ],
    );
  }

  /// Participant row: 44 avatar, one-line name and status pill.
  Widget _person(BuildContext context, JamParticipant person) {
    final s = c.service;
    final me = person.id == s.participantId;
    final name = me ? '${person.name} (tú)' : person.name;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: SlushSpacing.s8),
        child: Row(
          children: [
            SlushJamAvatar(person.name, c.avatarOf(person.id)),
            const SizedBox(width: SlushSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tooltip(
                    message: name,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: SlushSpacing.s4),
                  Wrap(
                    spacing: SlushSpacing.s8,
                    runSpacing: SlushSpacing.s4,
                    children: [
                      SlushPill(
                        jamRoleLabel(person.role),
                        color: switch (person.role) {
                          JamRole.host => Slush.yellow,
                          JamRole.coHost => Slush.lilac,
                          JamRole.guest => Slush.mint,
                        },
                      ),
                      if (person.muted)
                        const SlushPill('Silenciado', color: Slush.orange),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _invitePerson(BuildContext context) {
    final s = c.service;
    final p = context.slush;
    return Tooltip(
      message: 'Invitar',
      child: InkWell(
        borderRadius: BorderRadius.circular(SlushRadius.r16),
        onTap: s.connected ? () => showJamInviteSheet(context, c) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              Container(
                width: SlushJamAvatar.size,
                height: SlushJamAvatar.size,
                decoration: BoxDecoration(
                  color: p.paper,
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(
                    s.connected
                        ? p.border
                        : BorderSide(
                            color: p.disabledBorder,
                            width: SlushStroke.base,
                          ),
                  ),
                ),
                child: Icon(
                  Icons.add,
                  size: 22,
                  color: s.connected ? p.ink : p.disabledText,
                ),
              ),
              const SizedBox(width: SlushSpacing.s12),
              Expanded(
                child: Text(
                  'Invitar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: s.connected ? p.ink : p.disabledText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _right(BuildContext context) {
    final s = c.service;
    final p = context.slush;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _queue(context),
        const SizedBox(height: SlushSpacing.s24),
        _permissions(context),
        const SizedBox(height: SlushSpacing.s16),
        Wrap(
          spacing: SlushSpacing.s12,
          runSpacing: SlushSpacing.s8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: () => showJamPanel(context, c),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('AJUSTES DE LA JAM'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: p.ink,
                foregroundColor: p.paper,
              ),
              onPressed: c.busy ? null : () => _leave(context),
              icon: const Icon(Icons.close, size: 18),
              label: Text(s.isHost ? 'TERMINAR JAM' : 'SALIR DE LA JAM'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _leave(BuildContext context) async {
    final host = c.service.isHost;
    final ok =
        !host ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Terminar la Jam'),
                content: const Text(
                  'Se cerrará para todos. Si prefieres que siga, otra persona recibirá el mando.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Terminar'),
                  ),
                ],
              ),
            ) ==
            true;
    if (ok) await c.leave();
  }

  Widget _queue(BuildContext context) {
    final s = c.service;
    final p = context.slush;
    final accent = AccentScope.of(context, c.app.accentColor);
    final tint = HSLColor.fromColor(
      accent,
    ).withSaturation(.7).withLightness(.88).toColor();
    final playingId = s.playback?.entryId;
    final queue = s.visibleQueue;
    return Container(
      padding: const EdgeInsets.all(SlushSpacing.s16),
      decoration: slushJamDecoration(
        context,
        slushJamSurface(context, tint),
        SlushRadius.r24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cola compartida',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: SlushSpacing.s8),
              FilledButton.icon(
                onPressed: c.canAdd ? () => showJamAddSheet(context, c) : null,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('AGREGAR'),
              ),
            ],
          ),
          const SizedBox(height: SlushSpacing.s12),
          if (queue.isEmpty)
            Padding(
              padding: const EdgeInsets.all(SlushSpacing.s8),
              child: Text(
                'La Jam empieza en silencio. Pulsa «Agregar» para buscar '
                'canciones o usar una playlist; solo suena lo que añade la gente.',
                style: TextStyle(color: p.ink2, fontSize: 14, height: 1.45),
              ),
            ),
          for (final (i, e) in queue.indexed)
            _row(context, i, e, e.id == playingId),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int i, JamQueueEntry e, bool playing) {
    final s = c.service;
    final pending = e.status == JamEntryStatus.pending;
    final mine = e.up.contains(s.participantId);
    final who = s.participantName(e.suggestedFor ?? e.addedBy);
    final outer = context.slush;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Over yellow the content uses fixed ink (also in dark mode), with a
    // light theme for icons and buttons.
    final Widget Function(BuildContext, Widget) wrap = playing
        ? slushOnVivid
        : (_, w) => w;
    return Padding(
      padding: const EdgeInsets.only(bottom: SlushSpacing.s8),
      child: Material(
        color: playing ? Slush.yellow : (dark ? outer.raised : outer.paper),
        shape: RoundedRectangleBorder(
          side: playing ? outer.border : outer.borderSoft,
          borderRadius: BorderRadius.circular(SlushRadius.r16),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: s.isHost && !pending && s.connected ? () => c.play(e) : null,
          child: wrap(
            context,
            Builder(
              builder: (context) {
                final p = context.slush;
                final text = Theme.of(context).textTheme;
                return ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SlushSpacing.s12,
                      vertical: SlushSpacing.s8,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${i + 1}',
                              style: jamCodeStyle(12, color: p.ink2),
                            ),
                          ),
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(SlushRadius.r8),
                          child: Artwork(
                            track: jamTrackAsTrack(e.track),
                            artworkContext: ArtworkContext.thumbnailCompact,
                            size: 40,
                            radius: SlushRadius.r8,
                          ),
                        ),
                        const SizedBox(width: SlushSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall,
                              ),
                              Text(
                                pending
                                    ? '${e.track.artist} · espera aprobación'
                                    : e.track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.ink2, fontSize: 12),
                              ),
                              const SizedBox(height: SlushSpacing.s4),
                              Wrap(
                                spacing: SlushSpacing.s8,
                                runSpacing: SlushSpacing.s4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SlushPill(
                                    e.suggestedFor != null
                                        ? 'PARA $who'
                                        : 'AGREGÓ $who',
                                    color: slushJamTone(who),
                                  ),
                                  if (e.track.durationMs > 0)
                                    Text(
                                      _mmss(e.track.durationMs),
                                      style: jamCodeStyle(12, color: p.ink2),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (pending && c.isStaff) ...[
                          IconButton(
                            tooltip: 'Aprobar',
                            constraints: const BoxConstraints.tightFor(
                              width: SlushControl.touch,
                              height: SlushControl.touch,
                            ),
                            onPressed: () => s.approve(e.id, accept: true),
                            icon: const Icon(
                              Icons.check_circle_outline,
                              size: 22,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Rechazar',
                            constraints: const BoxConstraints.tightFor(
                              width: SlushControl.touch,
                              height: SlushControl.touch,
                            ),
                            onPressed: () => s.approve(e.id, accept: false),
                            icon: const Icon(Icons.cancel_outlined, size: 22),
                          ),
                        ] else ...[
                          InkResponse(
                            radius: SlushControl.touch / 2,
                            onTap: s.connected && s.rules.votes && !pending
                                ? () => s.vote(e.id, mine ? 0 : 1)
                                : null,
                            child: SizedBox(
                              width: SlushControl.touch,
                              height: SlushControl.touch,
                              child: Center(
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.fromBorderSide(p.border),
                                  ),
                                  child: Icon(
                                    mine
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    size: 18,
                                    // Orange only on paper/raised: over
                                    // yellow it does not reach 3:1.
                                    color: mine && !playing
                                        ? Slush.orange
                                        : p.ink,
                                    semanticLabel: 'Me gusta (${e.up.length})',
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (c.canRemove || e.addedBy == s.participantId)
                            IconButton(
                              tooltip: 'Quitar de la cola',
                              constraints: const BoxConstraints.tightFor(
                                width: SlushControl.touch,
                                height: SlushControl.touch,
                              ),
                              onPressed: s.connected ? () => c.remove(e) : null,
                              icon: const Icon(Icons.close, size: 20),
                            ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _permissions(BuildContext context) {
    final s = c.service;
    final p = context.slush;
    final guests = s.participants.where((p) => p.role == JamRole.guest);
    bool all(bool Function(JamPermissions) f) => guests.isEmpty
        ? f(const JamPermissions())
        : guests.every((p) => f(p.permissions));
    void setAll(JamPermissions Function(JamPermissions) f) {
      for (final p in guests) {
        c.setPermissions(p.id, f(p.permissions));
      }
    }

    final host = s.isHost;
    Widget row(String label, bool value, ValueChanged<bool>? onChanged) =>
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: SlushControl.touch),
          child: Row(
            children: [
              Switch(value: value, onChanged: host ? onChanged : null),
              const SizedBox(width: SlushSpacing.s12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    height: 1.25,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(SlushSpacing.s16),
      decoration: slushJamDecoration(
        context,
        slushJamSurface(context, Slush.lilac),
        SlushRadius.r24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Permisos', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: SlushSpacing.s8),
          row(
            'Invitados agregan canciones',
            all((p) => p.add),
            (v) => setAll((p) => p.copyWith(add: v)),
          ),
          row(
            'Invitados pueden saltar',
            all((p) => p.skip),
            (v) => setAll((p) => p.copyWith(skip: v)),
          ),
          row(
            'Audio sincronizado en cada equipo',
            c.listeningTogether,
            c.busy
                ? null
                : (v) =>
                      c.setMode(v ? JamMode.synchronized : JamMode.queueOnly),
          ),
          if (!host)
            Padding(
              padding: const EdgeInsets.only(top: SlushSpacing.s8),
              child: Text(
                'Solo el anfitrión cambia los permisos.',
                style: TextStyle(fontSize: 12, color: p.ink2),
              ),
            ),
        ],
      ),
    );
  }
}

String _mmss(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
