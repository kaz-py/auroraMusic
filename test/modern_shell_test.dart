import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/domain/signal_label.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/shared/theme/modern_glyph.dart';
import 'package:aurora_music/shared/theme/modern_wave.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const _stream = Track(
  id: 'a',
  title: 'Stream',
  artist: 'Artist',
  pageUrl: 'https://youtu.be/abcdefghijk',
);

void main() {
  group('signalLabel', () {
    test('names the codec of a resolved stream', () {
      expect(
        signalLabel(_stream, streamMimeType: 'audio/webm; codecs="opus"'),
        'Opus, YouTube',
      );
      expect(
        signalLabel(_stream, streamMimeType: 'audio/mp4; codecs="mp4a.40.2"'),
        'AAC, YouTube',
      );
    });

    test('keeps only the source while the codec is unknown', () {
      expect(signalLabel(_stream), 'YouTube');
    });

    test('names the file format of local audio', () {
      const local = Track(
        id: 'b',
        title: 'Local',
        artist: 'Artist',
        localPath: '/music/song.flac',
      );
      expect(signalLabel(local), 'FLAC local');
    });

    test('is empty for a track without any source', () {
      const bare = Track(id: 'c', title: 'Bare', artist: 'Artist');
      expect(signalLabel(bare), isNull);
    });
  });

  group('board icons', () {
    test('absolute and relative commands reach the same bounds', () {
      expect(
        modernSvgPath('M4 6h16v10H9l-5 4z').getBounds(),
        modernSvgPath('M4 6L20 6 20 16 9 16 4 20Z').getBounds(),
      );
    });

    test('reads compact arc flags', () {
      final moon = modernSvgPath(ModernGlyphs.moon.stroke).getBounds();
      expect(moon.width, greaterThan(14));
      expect(moon.height, greaterThan(14));
    });

    test('every wave bar stays inside its height', () {
      final peaks = modernThreadPeaks(90, phase: 1, height: 24);
      expect(peaks, hasLength(90));
      expect(peaks.every((p) => p >= 4 / 24 && p <= 1), isTrue);
    });
  });

  group('player data', () {
    test('repeat cycles through the controller', () async {
      final c = await createTestController(tracks: [_stream]);
      addTearDown(() => closeTestController(c));
      c.queue = [_stream];
      c.queueIndex = 0;
      final actions = MiniPlayerActions.forController(c, openPlayer: () {});
      expect(MiniPlayerState.fromController(c).repeat, RepeatMode.off);
      actions.cycleRepeat();
      expect(MiniPlayerState.fromController(c).repeat, RepeatMode.all);
    });

    test('upcoming tracks carry the DJ reason', () async {
      const next = Track(id: 'n', title: 'Next', artist: 'Artist');
      final c = await createTestController(tracks: [_stream, next]);
      addTearDown(() => closeTestController(c));
      c.queue = [_stream, next];
      c.queueIndex = 0;
      c.personalDjReasons['n'] = 'Radio de YouTube';
      final state = MiniPlayerState.fromController(c);
      expect(state.upcoming.single.reason, 'Radio de YouTube');
      expect(state.signal, 'YouTube');
    });
  });
}
