import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';

const _palette = <Color>[
  Color(0xFFC8553D),
  Color(0xFF2E7D8C),
  Color(0xFFD99A2B),
  Color(0xFF5B7DB1),
  Color(0xFF8E5BA3),
  Color(0xFF4F8A5B),
  Color(0xFFD1647E),
  Color(0xFF3F4B8C),
  Color(0xFFB5651D),
  Color(0xFF2A9D8F),
];

/// Color estable por playlist, de una paleta cuidada (extraerlo de la imagen
/// sería asíncrono y caro; no hay helper de color dominante en el proyecto).
Color playlistColor(MusicPlaylist p, {double lightness = .45}) {
  var h = 0;
  for (final u in p.id.codeUnits) {
    h = (h * 31 + u) & 0xffff;
  }
  final c = HSLColor.fromColor(_palette[h % _palette.length]);
  return c.withLightness((c.lightness + lightness - .45).clamp(0, 1)).toColor();
}
