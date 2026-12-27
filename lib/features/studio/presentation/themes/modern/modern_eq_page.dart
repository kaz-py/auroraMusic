import 'package:flutter/material.dart';

import 'package:aurora_music/features/studio/presentation/equalizer_page_data.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_band.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_chart.dart';
import 'package:aurora_music/features/studio/presentation/themes/modern/modern_eq_header.dart';
import 'package:aurora_music/shared/theme/modern_cristal.dart';
import 'package:aurora_music/shared/theme/modern_panel.dart';

const _chartHeight = 340.0;
const _narrowChartHeight = 260.0;
const _blockGap = 22.0;

/// The Modern equalizer board: header, response chart and band controls.
class ModernEqPage extends StatelessWidget {
  const ModernEqPage({super.key, required this.data});

  final EqualizerPageData data;

  @override
  Widget build(BuildContext context) {
    final eq = data.controller.eq;
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
          listenable: eq,
          builder: (context, _) {
            final selected = data.selected.clamp(0, eq.bands.length - 1);
            final message = data.message;
            return ListView(
              padding: modernPagePadding(box.maxWidth),
              children: [
                ModernEqHeader(data: data),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: Cristal.ui(13, color: Cristal.of(context).text2),
                    ),
                  ),
                ],
                const SizedBox(height: _blockGap),
                ModernEqChart(
                  bands: eq.bands,
                  spectrum: data.controller.audio.spectrum,
                  active: eq.active,
                  selected: selected,
                  height: box.maxWidth < 700
                      ? _narrowChartHeight
                      : _chartHeight,
                  onSelect: data.onSelect,
                  onMove: eq.supported
                      ? (i, frequency, gainDb) {
                          data.onEngage();
                          eq.setBand(
                            i,
                            eq.bands[i].copyWith(
                              frequency: frequency,
                              gainDb: gainDb,
                            ),
                          );
                        }
                      : null,
                  onReset: eq.supported ? eq.resetBand : null,
                ),
                const SizedBox(height: _blockGap),
                ModernEqBandControls(
                  eq: eq,
                  selected: selected,
                  onEngage: data.onEngage,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
