import 'dart:io';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/playback/data/media_controls.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

// Run on a private bus: dbus-run-session -- flutter test test/linux_mpris_test.dart
// --dart-define=TEST_MPRIS=true
void main() {
  test(
    'Linux publishes metadata and handles desktop transport commands',
    () async {
      final audio = FakeAudio();
      final skips = <String>[];
      final controls = MediaControls(
        audio: audio,
        onPlay: audio.play,
        onPause: audio.pause,
        onStop: audio.stop,
        onSeek: audio.seek,
        onNext: () async => skips.add('next'),
        onPrevious: () async => skips.add('previous'),
      );
      await controls.initialize();
      addTearDown(controls.dispose);
      controls.updateTrack(
        Track(
          id: 'test-track',
          title: 'Northern Lights',
          artist: 'Test Artist',
          pageUrl: 'https://example.org/track',
          duration: audio.duration,
        ),
      );

      Future<String> command(String action, [String? argument]) async {
        final result = await Process.run('playerctl', [
          '--player=AuroraMusic.instance$pid',
          action,
          ?argument,
        ]);
        expect(result.exitCode, 0, reason: result.stderr.toString());
        return result.stdout.toString().trim();
      }

      expect(await command('metadata', 'title'), 'Northern Lights');
      expect(await command('metadata', 'artist'), 'Test Artist');
      await command('volume', '0.35');
      expect(audio.volume, closeTo(.35, .001));
      await command('play');
      expect(await command('status'), 'Playing');
      expect(audio.isPlaying, isTrue);
      await command('pause');
      expect(await command('status'), 'Paused');
      expect(audio.isPlaying, isFalse);
      await command('position', '12');
      expect(audio.position, const Duration(seconds: 12));
      await command('position', '3+');
      await command('next');
      await command('previous');
      expect(audio.position, const Duration(seconds: 15));
      expect(skips, ['next', 'previous']);
      await command('play-pause');
      expect(audio.isPlaying, isTrue);
      await command('stop');
      expect(audio.position, Duration.zero);
    },
    skip: !Platform.isLinux || !const bool.fromEnvironment('TEST_MPRIS'),
  );
}
