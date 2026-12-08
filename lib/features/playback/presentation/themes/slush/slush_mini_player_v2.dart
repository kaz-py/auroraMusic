/// Slush 2.0 mini player.
///
/// Split by responsibility: look colours, shell, body, seek bar and sticker
/// parts. This library keeps the public API in one place.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/mini_player_model.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_theme.dart';
import 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_shell.dart';

export 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_body.dart';
export 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_look.dart';
export 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_parts.dart';
export 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_seek_bar.dart';
export 'package:aurora_music/features/playback/presentation/themes/slush/slush_mini_player_shell.dart';

/// Slush 2.0 mini player: capsule with a 2 px outline and a hard shadow.
///
/// - Desktop: full-width paper capsule, circular cover, lime Play and 12 px
///   progress (violet fill, 22 px lime knob).
/// - Mobile: lilac capsule with circular cover, 44 lime Play and a thin
///   progress bar.
/// - Dark: `raised` capsule with a cream outline; lime stays on Play.
const MiniPlayerTheme slushMiniPlayerV2 = MiniPlayerTheme(build: _build);

Widget _build(
  BuildContext context,
  MiniPlayerState state,
  MiniPlayerActions actions, {
  required bool wide,
}) => SlushMiniPlayer(state: state, actions: actions, wide: wide);

/// Slush vivid colour closest to the hue of [accent].
Color slushVividFor(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  if (hsl.saturation < .15) return Slush.lilac;
  final h = hsl.hue;
  if (h < 40 || h >= 340) return Slush.orange;
  if (h < 70) return Slush.yellow;
  if (h < 170) return Slush.mint;
  return Slush.lilac;
}
