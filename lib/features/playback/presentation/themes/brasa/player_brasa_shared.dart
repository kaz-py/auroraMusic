/// Shared painting pieces for the Brasa vinyl player: cover, view switch,
/// mute button, artist line and chips.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/brasa_widgets.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';
import 'package:aurora_music/shared/widgets/follow_widgets.dart';
import 'package:aurora_music/features/playback/presentation/themes/brasa/brasa_player_parts.dart';
import 'package:aurora_music/features/playback/presentation/player/player_theme.dart';

PlayerDiscStyle get brasaPlayerDiscStyle => const PlayerDiscStyle(
  disc: Brasa.void_,
  label: Brasa.graphite,
  ring: Brasa.ember,
  ringWidth: 2,
  shadow: [],
  groove: Brasa.graphite,
  grooveHi: 1,
  grooveLo: .55,
  pivot: Brasa.cream,
  arm: Brasa.cream,
  needle: Brasa.cream,
);

/// 0 cover, 1 vinyl, 2 cassette.
int brasaPlayerView(PlayerScope s) => s.modernPhoto ? 0 : (s.cassette ? 2 : 1);

/// Large cover: radius 24, floating shadow and a 7 % light edge, with an ember
/// glow behind. Vinyl/cassette use the shared disc.
class BrasaPlayerCover extends StatelessWidget {
  const BrasaPlayerCover({
    super.key,
    required this.scope,
    required this.track,
    required this.side,
    required this.radius,
  });
  final PlayerScope scope;
  final Track? track;
  final double side;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final Widget art;
    if (brasaPlayerView(scope) != 0) {
      art = scope.record(
        context,
        scope.controller,
        t,
        side,
        brasaPlayerDiscStyle,
      );
    } else {
      art = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: Brasa.floatShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: const Color(0x12FFFFFF)),
            ),
            child: SizedBox.square(
              dimension: side,
              child: t == null
                  ? const ColoredBox(
                      color: Brasa.graphite,
                      child: Icon(
                        Icons.music_note_rounded,
                        size: 56,
                        color: Brasa.steel,
                      ),
                    )
                  : Artwork(
                      track: t,
                      artworkContext: ArtworkContext.player,
                      size: side,
                      radius: 0,
                    ),
            ),
          ),
        ),
      );
    }
    return BrasaGlow(
      child: RepaintBoundary(
        child: SizedBox.square(dimension: side, child: art),
      ),
    );
  }
}

/// View selector (cover, vinyl, cassette) for desktop.
class BrasaViewSwitch extends StatelessWidget {
  const BrasaViewSwitch({super.key, required this.scope});
  final PlayerScope scope;

  @override
  Widget build(BuildContext context) {
    final view = brasaPlayerView(scope);
    const items = [
      (Icons.crop_square_rounded, 'Ver portada'),
      (Icons.album_outlined, 'Ver vinilo'),
      (Icons.sd_card_outlined, 'Ver casete'),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, item) in items.indexed)
          IconButton(
            tooltip: item.$2,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: () => scope.setModernView(i),
            color: view == i ? Brasa.ember : Brasa.cloud,
            icon: Icon(item.$1, size: 20),
          ),
      ],
    );
  }
}

/// Mute / restore volume.
class BrasaMuteButton extends StatefulWidget {
  const BrasaMuteButton({super.key, required this.controller});
  final AppController controller;

  @override
  State<BrasaMuteButton> createState() => _BrasaMuteButtonState();
}

class _BrasaMuteButtonState extends State<BrasaMuteButton> {
  double _last = .75;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c.audio,
      builder: (context, _) {
        final muted = c.audio.volume <= 0;
        return BrasaIconButton(
          icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          tooltip: muted ? 'Quitar silencio' : 'Silenciar',
          onPressed: () {
            if (muted) {
              c.setVolume(_last);
            } else {
              _last = c.audio.volume;
              c.setVolume(0);
            }
          },
        );
      },
    );
  }
}

Widget brasaArtistLine(
  AppController c,
  PlayerScope scope,
  Track? track,
  double size, {
  Widget? trailing,
}) => Wrap(
  spacing: 12,
  runSpacing: 0,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: [
    MouseRegion(
      cursor: track == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: track == null ? null : () => c.openArtist(track.artist),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Text(
              track?.artist ?? 'Elige una canci\u00f3n de tu biblioteca',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Brasa.sans(size, color: Brasa.cloud),
            ),
          ),
        ),
      ),
    ),
    if (scope.follow != null &&
        track != null &&
        primaryArtist(track.artist).isNotEmpty)
      FollowButton(service: scope.follow!, name: primaryArtist(track.artist)),
    ?trailing,
  ],
);

/// Chips with real data: codec (local file), active EQ, Jam.
List<Widget> brasaChips(
  PlayerScope scope,
  Track? track, {
  bool always = false,
}) {
  final c = scope.controller;
  final codec = brasaCodec(track);
  final eq = brasaEqLabel(c);
  final listeners = brasaJamListeners(scope.jam);
  return [
    if (codec != null) BrasaChip(label: codec, outline: true),
    if (eq != null || always)
      BrasaChip(
        label: eq ?? 'EQ',
        icon: Icons.tune_rounded,
        tooltip: 'Abrir ecualizador',
        onTap: scope.onSection == null ? null : () => scope.onSection!(13),
      ),
    if (always) BrasaSleepChip(controller: c, short: true),
    if (listeners > 0 || always)
      BrasaChip(
        label: listeners > 0 ? 'Jam · $listeners' : 'Jam',
        icon: Icons.group_outlined,
        tooltip: 'Abrir Jam',
        onTap: scope.onSection == null ? null : () => scope.onSection!(9),
      ),
  ];
}
