import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/slush_decor.dart';

/// «2 h 04» / «45 min» from the sum of durations; null when there is no data.
String? slushTotalTime(Iterable<Track> tracks) {
  final min = tracks.fold<Duration>(Duration.zero, (a, t) => a + t.duration);
  if (min == Duration.zero) return null;
  final m = min.inMinutes;
  return m >= 60
      ? '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}'
      : '$m min';
}

/// «Buenas noches, Pablo» (without a name: just the greeting).
String slushGreeting(AppController c, [DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  final base = h < 6
      ? 'Buenas noches'
      : h < 12
      ? 'Buenos días'
      : h < 20
      ? 'Buenas tardes'
      : 'Buenas noches';
  final name = c.profileName.trim();
  return name.isEmpty ? base : '$base, $name';
}

/// Home subtitle with the weekday and time of day.
String slushHomeSubtitle([DateTime? now]) {
  final n = now ?? DateTime.now();
  const days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  final when = n.hour < 6
      ? 'de madrugada'
      : n.hour < 12
      ? 'por la mañana'
      : n.hour < 20
      ? 'por la tarde'
      : 'por la noche';
  return '${days[n.weekday - 1]} $when. Retoma donde lo dejaste o deja que el DJ decida.';
}

/// Home moods: label, colour and keywords (genre, title or artist). `null` =
/// paper.
const _moods = <(String, Color?, List<String>)>[
  ('Todo', null, []),
  (
    'Enfoque',
    Slush.pink,
    [
      'focus',
      'study',
      'ambient',
      'instrumental',
      'chill',
      'lofi',
      'lo-fi',
      'classical',
      'clásica',
      'piano',
      'jazz',
    ],
  ),
  (
    'Energía',
    Slush.yellow,
    [
      'rock',
      'pop',
      'dance',
      'electro',
      'edm',
      'house',
      'techno',
      'punk',
      'metal',
    ],
  ),
  (
    'Lluvia',
    Slush.mint,
    ['rain', 'lluvia', 'acoustic', 'acústic', 'folk', 'blues', 'indie', 'soul'],
  ),
  (
    'Nostalgia',
    Slush.lilac,
    ['70s', '80s', '90s', 'retro', 'oldies', 'vintage', 'disco', 'clásic'],
  ),
  (
    'Gimnasio',
    null,
    ['workout', 'gym', 'fitness', 'trap', 'hip hop', 'rap', 'bass', 'metal'],
  ),
  (
    'Viaje',
    null,
    ['road', 'trip', 'travel', 'latin', 'reggae', 'world', 'country', 'folk'],
  ),
];

/// Tracks from [tracks] that match [mood] (0 = all).
List<Track> slushMoodTracks(List<Track> tracks, int mood) {
  if (mood <= 0 || mood >= _moods.length) return tracks;
  final keys = _moods[mood].$3;
  return [
    for (final t in tracks)
      if (keys.any(
        '${t.genres.join(' ')} ${t.title} ${t.artist}'.toLowerCase().contains,
      ))
        t,
  ];
}

/// Row of mood chips, each with its colour; the active one is ink.
class SlushMoodChips extends StatelessWidget {
  const SlushMoodChips({
    super.key,
    required this.selected,
    required this.onSelected,
    this.scroll = false,
  });
  final int selected;
  final ValueChanged<int> onSelected;

  /// true: a single horizontally scrolling row (mobile).
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    final chips = [
      for (final (i, m) in _moods.indexed)
        SlushChip(
          m.$1,
          color: m.$2 ?? p.paper,
          selected: selected == i,
          elevation: SlushElevation.control,
          onTap: () => onSelected(i),
        ),
    ];
    if (scroll) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(right: 6, bottom: 4),
        child: Row(
          children: [
            for (final (i, c) in chips.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              c,
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 3, bottom: 4),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: chips,
      ),
    );
  }
}
