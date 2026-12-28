/// One deck of the Modern Studio board. Owner: Modern theme.
library;

import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_browse.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/domain/mixer_backend.dart';
import 'package:aurora_music/features/studio/presentation/studio_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_studio_parts.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/widgets/artwork.dart';

const _originLabels = {
  StudioOrigin.library: 'Biblioteca',
  StudioOrigin.downloads: 'Descargas',
  StudioOrigin.youtubeMusic: 'YouTube Music',
};

const _bandLabels = {
  MixerEqBand.high: 'HI',
  MixerEqBand.mid: 'MID',
  MixerEqBand.low: 'LOW',
};

class ModernStudioDeck extends StatelessWidget {
  const ModernStudioDeck({super.key, required this.data, required this.deck});

  final StudioPageData data;
  final MixerDeck deck;

  StudioController get _studio => data.studio;
  String get _letter => deck == MixerDeck.a ? 'A' : 'B';

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    final state = _studio.deckState(deck);
    final track = _studio.trackFor(deck);
    final duration =
        state?.durationSecs ?? track?.duration.inSeconds.toDouble() ?? 0.0;
    final position = state?.positionSecs ?? 0;
    final cue = state?.cueSecs ?? 0;
    return KeyedSubtree(
      key: ValueKey('studio-deck-${_letter.toLowerCase()}'),
      child: ModernStudioCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _heading(c, track),
            const SizedBox(height: 10),
            _track(c, track, duration, state?.bpm),
            const SizedBox(height: 8),
            ModernStudioWaveform(
              points: _studio.waveformFor(deck),
              positionSecs: position,
              durationSecs: duration,
              cueSecs: cue,
              onSeek: (to) => _studio.seek(deck, to),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${modernStudioTime(position)} / '
                    '${modernStudioTime(duration)}',
                    style: Cristal.mono(11, color: c.text2, tracking: 0),
                  ),
                ),
                Text(
                  'CUE ${modernStudioTime(cue)}',
                  style: Cristal.mono(11, color: c.accent, tracking: 0),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _tempo(c),
            const SizedBox(height: 10),
            _transport(c, state),
            const SizedBox(height: 10),
            _gain(c, state?.gainDb ?? 0),
            const SizedBox(height: 8),
            ..._eq(c),
            if (_studio.isLoading(deck))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: c.accent,
                  backgroundColor: c.border,
                ),
              ),
            if (state?.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  state!.error!,
                  style: Cristal.ui(12, color: c.like),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _heading(Cristal c, Track? track) {
    final playing = _studio.isPlaying(deck);
    // Large text wraps the source onto its own line.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: c.border),
              ),
              child: Text(
                _letter,
                style: Cristal.mono(
                  12,
                  color: c.accent,
                  tracking: 0,
                  height: 1,
                ),
              ),
            ),
            Text(
              'Deck $_letter',
              style: Cristal.ui(14, weight: 800, color: c.text),
            ),
            if (track != null)
              ModernStudioBadge(
                label: playing ? 'Sonando' : 'En pausa',
                color: playing ? c.signal : c.text2,
              ),
          ],
        ),
        if (track != null)
          Text(
            'Cargado: ${_originLabels[studioOrigin(track, data.library())]}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Cristal.ui(12, color: c.text2),
          ),
      ],
    );
  }

  Widget _track(Cristal c, Track? track, double duration, double? bpm) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (track != null)
        // A tight box: the cover cannot answer intrinsic size queries.
        SizedBox.square(
          dimension: 72,
          child: Artwork(
            track: track,
            size: 72,
            radius: 12,
            artworkContext: ArtworkContext.thumbnailDetail,
          ),
        )
      else
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Icon(Icons.music_note_rounded, color: c.text3),
        ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              track?.title ?? 'Sin pista cargada',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(19, weight: 800, color: c.text, height: 1.3),
            ),
            Text(
              track?.artist ?? 'Elige una canción abajo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Cristal.ui(13, weight: 500, color: c.text2),
            ),
            if (track != null) ...[
              const SizedBox(height: 6),
              ModernStudioBadge(
                label: modernStudioTime(duration),
                color: c.border,
                textColor: c.text2,
                dot: false,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(width: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            bpm == null ? '—' : bpm.toStringAsFixed(1),
            style: Cristal.mono(24, color: c.text, tracking: 0, height: 1.2),
          ),
          Text('BPM detectado', style: Cristal.ui(11, color: c.text2)),
        ],
      ),
    ],
  );

  Widget _tempo(Cristal c) {
    final tempo = _studio.tempoPercent(deck);
    final display = '${modernStudioSigned(tempo)} %';
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tempo', style: Cristal.ui(11, color: c.text2)),
              Text(
                display,
                maxLines: 1,
                softWrap: false,
                style: Cristal.mono(11, color: c.text, tracking: 0),
              ),
            ],
          ),
        ),
        Expanded(
          child: ModernStudioSlider(
            value: tempo,
            min: -8,
            max: 8,
            divisions: 32,
            semantics: 'Tempo $display',
            onChanged: (v) => _studio.setTempoPercent(deck, v),
          ),
        ),
        Text('±8 %', style: Cristal.mono(11, color: c.text3, tracking: 0)),
        const SizedBox(width: 6),
        ModernStudioButton(
          label: 'SYNC',
          height: 34,
          color: c.accent,
          on: true,
          onTap: () => _studio.sync(deck),
        ),
      ],
    );
  }

  Widget _transport(Cristal c, MixerDeckSnapshot? state) {
    final playing = _studio.isPlaying(deck);
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ModernStudioButton(
                label: 'CUE',
                tooltip: 'Marcar CUE',
                onTap: () => _studio.setCue(deck),
              ),
              ModernStudioButton(
                label: playing ? 'PAUSA' : 'PLAY',
                tooltip: playing ? 'Pausar' : 'Reproducir',
                icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                height: 46,
                minWidth: 54,
                round: true,
                on: playing,
                onTap: () => _studio.togglePlay(deck),
              ),
              ModernStudioButton(
                label: 'IR A CUE',
                onTap: () => _studio.jumpToCue(deck),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text('Salida', style: Cristal.ui(11, color: c.text2)),
        const SizedBox(width: 4),
        ModernStudioMeter(peak: state?.peak ?? 0),
      ],
    );
  }

  Widget _gain(Cristal c, double gain) {
    final display = '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB';
    return Row(
      children: [
        Text('Ganancia', style: Cristal.ui(11, color: c.text2)),
        const SizedBox(width: 8),
        Expanded(
          child: ModernStudioSlider(
            value: gain,
            min: StudioController.minGainDb,
            max: StudioController.maxGainDb,
            divisions: 48,
            semantics: 'Ganancia $display',
            onChanged: (v) => _studio.setGainDb(deck, v),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            display,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.right,
            style: Cristal.mono(11, color: c.text, tracking: 0),
          ),
        ),
      ],
    );
  }

  List<Widget> _eq(Cristal c) => [
    Row(
      children: [
        Expanded(
          child: Text(
            'EQ de 3 bandas',
            style: Cristal.ui(11, weight: 700, color: c.text2),
          ),
        ),
        Text('Kill apaga la banda', style: Cristal.ui(11, color: c.text3)),
      ],
    ),
    for (final band in _bandLabels.keys)
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                _bandLabels[band]!,
                style: Cristal.mono(11, color: c.text2, tracking: 0),
              ),
            ),
            Expanded(
              child: ModernStudioSlider(
                value: _studio.eqGain(deck, band),
                min: StudioController.minGainDb,
                max: StudioController.maxGainDb,
                divisions: 24,
                semantics:
                    '${_bandLabels[band]} '
                    '${_studio.eqGain(deck, band).toStringAsFixed(1)} '
                    'decibelios',
                onChanged: (v) => _studio.setEq(deck, band, v),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(
                modernStudioSigned(_studio.eqGain(deck, band)),
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.right,
                style: Cristal.mono(11, color: c.text, tracking: 0),
              ),
            ),
            const SizedBox(width: 6),
            ModernStudioButton(
              label: 'K',
              tooltip: 'Kill ${_bandLabels[band]}',
              height: 26,
              minWidth: 30,
              color: c.like,
              on: _studio.kill(deck, band),
              onTap: () => _studio.toggleKill(deck, band),
            ),
          ],
        ),
      ),
  ];
}
