import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart'
    show jamCleanName;
import 'package:aurora_music/features/account/presentation/avatar_image.dart';
import 'package:aurora_music/features/sources/data/innertube_source.dart';
import 'package:aurora_music/features/playback/application/stream_orchestrator.dart'
    show AudioQuality;
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';

/// Settings, theme, profile, accent colors and the sleep timer.
class SettingsCoordinator {
  SettingsCoordinator(this.ctx, {required this.pausePlayback});

  final AppContext ctx;
  final Future<void> Function() pausePlayback;

  AppState get state => ctx.state;

  Track? get currentTrack =>
      state.queueIndex >= 0 && state.queueIndex < state.queue.length
      ? state.queue[state.queueIndex]
      : null;

  Duration? get sleepRemaining {
    if (state.sleepAtTrackEnd) {
      final left = ctx.audio.duration - ctx.audio.position;
      return left.isNegative ? Duration.zero : left;
    }
    final end = state.sleepEnd;
    if (end == null) return null;
    final remaining = end.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void setVolume(double value) {
    ctx.audio.setVolume(value.clamp(0, 1));
    unawaited(ctx.preferences.setDouble('volume', value.clamp(0, 1)));
    ctx.notify();
  }

  void setExperimentalProgressivePlayback(bool value) {
    if (!ctx.source.supportsExperimentalProgressivePlayback ||
        state.experimentalProgressivePlayback == value) {
      return;
    }
    state.experimentalProgressivePlayback = value;
    ctx.source.setExperimentalProgressivePlayback(value);
    unawaited(
      ctx.preferences.setBool('experimentalProgressivePlayback', value),
    );
    ctx.notify();
  }

  Future<void> setProfileName(String value) async {
    var clean = jamCleanName(value, fallback: '');
    if (clean.length > 24) clean = clean.substring(0, 24).trim();
    if (clean == state.profileName) return;
    state.profileName = clean;
    ctx.notify();
    try {
      await ctx.preferences.setString('profileName', clean);
    } catch (_) {}
  }

  Future<void> setProfileAvatar(Uint8List? bytes) async {
    state.profileAvatar = bytes;
    ctx.notify();
    try {
      final file = File(
        p.join(ctx.supportDirectory.path, 'profile_avatar.bin'),
      );
      if (bytes == null) {
        if (await file.exists()) await file.delete();
      } else {
        await file.writeAsBytes(bytes, flush: true);
      }
    } catch (_) {}
  }

  /// Opens the image picker; returns a readable error or null on success.
  Future<String?> pickProfileAvatar() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);
      final path = result.isEmpty ? null : result.first.path;
      if (path == null) return null;
      final file = File(path);
      if (await file.length() > avatarMaxInputBytes) {
        return 'La imagen pesa más de 8 MB.';
      }
      final bytes = await file.readAsBytes();
      await setProfileAvatar(await makeAvatarThumbnail(bytes));
      return null;
    } on AvatarException catch (e) {
      return e.message;
    } catch (_) {
      return 'No se pudo abrir la imagen.';
    }
  }

  void setThemeKind(String value) {
    state.themeKind = const {'modern', 'brasa', 'slush'}.contains(value)
        ? value
        : 'atelier';
    unawaited(ctx.preferences.setString('themeKind', state.themeKind));
    ctx.notify();
  }

  void setAudioQuality(AudioQuality q) {
    state.audioQuality = q;
    unawaited(ctx.preferences.setString('audioQuality', q.name));
    applyAudioQuality();
    ctx.notify();
  }

  void applyAudioQuality() {
    final s = ctx.source;
    if (s is InnerTubeSource) s.audioQuality = state.audioQuality;
  }

  void setThemeMode(ThemeMode value) {
    state.themeMode = value;
    unawaited(ctx.preferences.setString('themeMode', value.name));
    ctx.notify();
  }

  void setAdaptiveColors(bool value) {
    setAccentPalette(value ? 'automatic' : 'terracotta');
  }

  void setAccentPalette(String value) {
    if (value != 'automatic' && !AppPalette.accentColors.containsKey(value)) {
      return;
    }
    state.accentPalette = value;
    state.adaptiveColors = value == 'automatic';
    unawaited(ctx.preferences.setString('accentPalette', value));
    unawaited(ctx.preferences.setBool('adaptiveColors', state.adaptiveColors));
    if (state.adaptiveColors && currentTrack != null) {
      unawaited(updateAccent(currentTrack!));
    } else {
      state.accentColor =
          AppPalette.accentColors[value] ?? AppPalette.defaultAccent;
      ctx.notify();
    }
  }

  void setReducedMotion(bool value) {
    state.reducedMotion = value;
    unawaited(ctx.preferences.setBool('reducedMotion', value));
    ctx.notify();
  }

  /// Stops at the end of the current track; if you skip, it applies to the new
  /// one.
  void setSleepAtTrackEnd() {
    setSleepTimer(null);
    state.sleepAtTrackEnd = true;
    ctx.notify();
  }

  void setSleepTimer(Duration? duration) {
    state.sleepAtTrackEnd = false;
    state.sleepTimer?.cancel();
    state.sleepEnd = duration == null ? null : DateTime.now().add(duration);
    if (duration != null) {
      state.sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (sleepRemaining == Duration.zero) {
          timer.cancel();
          state.sleepEnd = null;
          unawaited(pausePlayback());
        }
        ctx.notify();
      });
    }
    ctx.notify();
  }

  Future<void> updateAccent(Track track) async {
    const fallback = AppPalette.defaultAccent;
    if (!state.adaptiveColors) {
      state.accentColor =
          AppPalette.accentColors[state.accentPalette] ?? fallback;
      ctx.notify();
      return;
    }
    if (track.artworkUrl == null) {
      state.accentColor = fallback;
      ctx.notify();
      return;
    }
    final key = 'palette_${track.id}';
    final cached = ctx.preferences.getInt(key);
    if (cached != null) {
      state.accentColor = Color(cached);
      ctx.notify();
      return;
    }
    ui.Codec? codec;
    ui.Image? image;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = Uri.parse(track.artworkUrl!);
      if (uri.scheme != 'https') return;
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode != 200 ||
          response.contentLength > 2 * 1024 * 1024) {
        return;
      }
      final builder = BytesBuilder(copy: false);
      await for (final bytes in response.timeout(const Duration(seconds: 5))) {
        builder.add(bytes);
        if (builder.length > 2 * 1024 * 1024) return;
      }
      codec = await ui.instantiateImageCodec(
        builder.takeBytes(),
        targetWidth: 32,
        targetHeight: 32,
      );
      image = (await codec.getNextFrame()).image;
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) return;
      final buckets = <int, int>{};
      final bytes = pixels.buffer.asUint8List();
      for (var i = 0; i + 3 < bytes.length; i += 4) {
        final color = HSLColor.fromColor(
          Color.fromARGB(255, bytes[i], bytes[i + 1], bytes[i + 2]),
        );
        if (color.saturation < 0.25 ||
            color.lightness < 0.12 ||
            color.lightness > 0.9) {
          continue;
        }
        final bucket = (color.hue / 15).floor();
        buckets[bucket] = (buckets[bucket] ?? 0) + 1;
      }
      var selected = fallback;
      if (buckets.isNotEmpty) {
        final best = buckets.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;
        selected = HSLColor.fromAHSL(
          1,
          best * 15.0 + 7.5,
          0.65,
          0.65,
        ).toColor();
      }
      if (currentTrack?.id != track.id ||
          !state.adaptiveColors ||
          state.disposed) {
        return;
      }
      await ctx.preferences.setInt(key, selected.toARGB32());
      if (currentTrack?.id == track.id &&
          state.adaptiveColors &&
          !state.disposed) {
        state.accentColor = selected;
        ctx.notify();
      }
    } catch (_) {
      if (currentTrack?.id == track.id &&
          state.adaptiveColors &&
          !state.disposed) {
        state.accentColor = fallback;
        ctx.notify();
      }
    } finally {
      image?.dispose();
      codec?.dispose();
      client.close(force: true);
    }
  }
}
