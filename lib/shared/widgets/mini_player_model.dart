import 'dart:async';

import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/playback/domain/signal_label.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BuildContext, Offset;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_service.dart';
import 'package:aurora_music/features/studio/presentation/equalizer_panel.dart'
    show showEqualizerSheet;
import 'package:aurora_music/features/studio/presentation/studio_transport.dart'
    show transportJamAudio;

/// Number of upcoming queue entries exposed to themes (see
/// [MiniPlayerState.upcoming]).
const miniPlayerUpcomingCount = 3;

/// One upcoming queue entry: what a theme needs to draw an "up next" row.
@immutable
class MiniPlayerQueueEntry {
  const MiniPlayerQueueEntry({required this.track, this.reason});

  final Track track;

  /// Why the DJ queued it, when it did.
  final String? reason;

  String get title => track.title;
  String get artist => track.artist;

  /// Cover image URL, if the track has one.
  String? get artworkUrl => track.artworkUrl;
}

/// Lo que un mini reproductor necesita pintar, derivado de [AppController]
/// (y de la Jam si la hay). Sin widgets ni plataforma: los temas solo leen.
///
/// Con audio de Jam ([jamActive]) la pista es la de la sesión, los permisos
/// salen de la Jam y no hay «anterior» (igual que `TransportNextButton` /
/// `TransportPreviousButton`).
@immutable
class MiniPlayerState {
  const MiniPlayerState({
    required this.track,
    this.cornerRadius,
    required this.isPlaying,
    required this.progress,
    required this.buffering,
    required this.hasError,
    required this.liked,
    this.download = MiniDownload.unavailable,
    required this.hasNext,
    required this.hasPrevious,
    required this.jamActive,
    this.jamAudio = false,
    required this.canTogglePlay,
    this.jamHostName,
    this.canSeek = false,
    this.volume = 0.75,
    this.canSetVolume = true,
    this.queueLength = 0,
    this.equalizerAvailable = false,
    this.equalizerActive = false,
    this.lyricsAvailable = false,
    this.shuffle = false,
    this.canShuffle = false,
    this.jamSkipHost,
    this.jamVoteSkip = false,
    this.equalizerUnavailableReason,
    this.duration = Duration.zero,
    this.upcoming = const [],
    this.repeat = RepeatMode.off,
    this.canRepeat = false,
    this.signal,
  });

  /// Repeat mode of the personal queue and whether it can be changed.
  final RepeatMode repeat;
  final bool canRepeat;

  /// Origin of the audio (`Opus, YouTube`, `FLAC local`); `null` if unknown.
  final String? signal;

  final double? cornerRadius;

  /// Pista que suena (en Jam, la de la sesión). `null`: nada cargado.
  final Track? track;
  final bool isPlaying;

  /// 0..1; 0 mientras no se conoce la duración.
  final double progress;

  /// Duración conocida (motor o pista); cero si aún no se sabe.
  final Duration duration;

  /// Posición actual derivada de [progress].
  Duration get elapsed => duration * progress;

  /// Resolviendo la pista o con el motor en búfer.
  final bool buffering;

  /// El motor de audio informa de un fallo en la pista actual.
  final bool hasError;
  final bool liked;
  final MiniDownload download;
  final bool hasNext, hasPrevious;
  final bool jamActive;

  /// Suena audio de Jam con controlador activo (`transportJamAudio`): la pista
  /// es la de la sesión. Distinto de [jamActive], que ya vale mientras la Jam
  /// es dueña del audio aunque aún no haya controlador.
  final bool jamAudio;

  /// Pausar/reanudar permitido (en Jam depende del rol).
  final bool canTogglePlay;

  /// Con Jam y sin permiso, quién controla («Lo controla X»).
  final String? jamHostName;

  /// Se puede mover la posición: hay pista con duración conocida y, con Jam,
  /// solo el anfitrión.
  final bool canSeek;

  /// Volumen del motor, 0..1 (local: cada oyente el suyo, también en Jam).
  final double volume;

  /// El volumen siempre se puede cambiar (lo hace el motor local).
  final bool canSetVolume;

  /// Elementos de la cola personal.
  final int queueLength;

  /// Lo que decide `TransportEqualizerButton`: el motor actual admite EQ.
  final bool equalizerAvailable;

  /// El EQ está activo (el botón se tiñe).
  final bool equalizerActive;

  /// Hay pista de la que mostrar letra (el transporte siempre ofrece Letras).
  final bool lyricsAvailable;

  /// Aleatorio activo y si se puede cambiar (no con audio de Jam ni sin pista).
  final bool shuffle, canShuffle;

  /// Con audio de Jam y sin permiso para saltar: quién controla («Lo controla
  /// X» si tampoco se puede votar). `null`: se salta con normalidad.
  final String? jamSkipHost;

  /// Sin permiso para saltar, pero la Jam deja votar: «siguiente» vota.
  final bool jamVoteSkip;

  /// Por qué no hay ecualizador (motor web o dispositivo); `null` si lo hay.
  final String? equalizerUnavailableReason;

  /// Next tracks of the personal queue, at most [miniPlayerUpcomingCount], in
  /// play order. Empty with shuffle (the order is not known), with Jam audio
  /// or when nothing follows.
  final List<MiniPlayerQueueEntry> upcoming;

  bool get muted => volume <= 0;
  bool get hasQueue => queueLength > 0;

  bool get hasTrack => track != null;

  /// Tooltip y semántica de «siguiente»; [normal] lo pone cada tema.
  String nextLabel([String normal = 'Siguiente']) => jamSkipHost == null
      ? normal
      : jamVoteSkip
      ? 'Votar para saltar'
      : 'Lo controla $jamSkipHost';

  /// Con la Jam «anterior» no existe; el motivo va en su tooltip.
  String previousLabel([String normal = 'Anterior']) =>
      jamActive ? 'No disponible en una Jam' : normal;

  factory MiniPlayerState.fromController(
    AppController c, {
    JamController? jam,
  }) {
    final jamAudio = transportJamAudio(c, jam);
    // La Jam es dueña del audio aunque aún no haya controlador de Jam: el
    // controlador personal no salta ni pausa en ese estado.
    final jamOwns = c.jamPlaybackActive;
    final track = c.nowTrack;
    final duration = c.audio.duration > Duration.zero
        ? c.audio.duration
        : track?.duration ?? Duration.zero;
    final progress = duration > Duration.zero
        ? (c.audio.position.inMilliseconds / duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final hasNext = jamAudio
        ? jam!.canSkip || jam.service.rules.votes
        : track != null &&
              !jamOwns &&
              c.queue.isNotEmpty &&
              (c.shuffle
                  ? c.queue.length > 1
                  : c.repeat == RepeatMode.all ||
                        c.queueIndex < c.queue.length - 1);
    return MiniPlayerState(
      track: track,
      cornerRadius: c.miniPlayerRadius,
      isPlaying: c.audio.isPlaying,
      progress: progress,
      buffering: (c.busy && !jamAudio) || c.audio.isBuffering,
      hasError: c.audio.lastError != null,
      liked: track != null && c.favoriteIds.contains(track.id),
      download: MiniDownload.of(c, track),
      hasNext: hasNext,
      hasPrevious: track != null && !jamOwns,
      jamActive: jamOwns,
      jamAudio: jamAudio,
      canTogglePlay: jamAudio ? jam!.canPause : track != null && !jamOwns,
      jamHostName: jamAudio && !jam!.canPause ? jam.hostName : null,
      jamSkipHost: jamAudio && !jam!.canSkip ? jam.hostName : null,
      jamVoteSkip: jamAudio && !jam!.canSkip && jam.service.rules.votes,
      canSeek:
          track != null &&
          duration > Duration.zero &&
          (jamOwns ? jamAudio && jam!.isHost : true),
      shuffle: c.shuffle,
      canShuffle: track != null && !jamAudio,
      volume: c.audio.volume.clamp(0.0, 1.0),
      queueLength: c.queue.length,
      equalizerAvailable: c.eq.supported,
      equalizerActive: c.eq.active,
      duration: duration,
      equalizerUnavailableReason: c.eq.supported
          ? null
          : 'este dispositivo no lo admite',
      lyricsAvailable: track != null,
      repeat: c.repeat,
      canRepeat: track != null && !jamOwns,
      signal: track == null ? null : _signalOf(c, track),
      upcoming: jamAudio || jamOwns || c.shuffle || c.queueIndex < 0
          ? const []
          : [
              for (final next
                  in c.queue
                      .skip(c.queueIndex + 1)
                      .take(miniPlayerUpcomingCount))
                MiniPlayerQueueEntry(
                  track: next,
                  reason: c.personalDjReasons[next.id],
                ),
            ],
    );
  }
}

enum MiniDownload {
  available,
  downloading,
  downloaded,
  unavailable;

  static MiniDownload of(AppController c, Track? track) {
    if (track == null) return unavailable;
    if (track.isLocal) return downloaded;
    for (final job in c.downloads) {
      if (job.track.id != track.id) continue;
      if (job.isActive) return downloading;
      if (job.status == DownloadStatus.completed) return downloaded;
    }
    return c.canDownloadTrack(track) ? available : unavailable;
  }
}

String? _signalOf(AppController c, Track track) {
  final source = c.source;
  return signalLabel(
    track,
    streamMimeType: source is StreamSignalSource
        ? (source as StreamSignalSource).streamMimeType(track)
        : null,
  );
}

/// Hora `m:ss` (`h:mm:ss` desde la hora).
String miniClock(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = s % 3600 ~/ 60, sec = s % 60;
  final tail = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$tail' : '$m:$tail';
}

const miniErrorNotice = 'No se pudo reproducir';

/// El subtítulo es un fallo del motor (los temas le ponen su icono/color).
bool miniSubtitleIsError(MiniPlayerState s) => s.hasError && !s.jamAudio;

/// Línea secundaria única de los cuatro temas. Prioridad: Jam, fallo, artista.
String miniSubtitle(MiniPlayerState s) {
  final artist = s.track!.artist;
  if (s.jamAudio) return '$artist · Jam';
  if (s.hasError) return miniErrorNotice;
  return artist;
}

/// Acciones del mini reproductor. Los temas las invocan; no contienen lógica.
///
/// [MiniPlayerHost] ya envuelve a cada tema en `MiniPlayerGestures`: tocar la
/// barra abre el reproductor, arrastrar hacia arriba lo abre y deslizar a los
/// lados salta de pista. Los temas **no** deben repetir esos gestos; solo
/// cablear sus botones (play, favorito, siguiente).
class MiniPlayerActions {
  const MiniPlayerActions({
    required this.openPlayer,
    required this.togglePlay,
    required this.next,
    required this.previous,
    required this.toggleLike,
    this.download,
    this.openArtist,
    this.seek = _ignoreSeek,
    this.setVolume = _ignoreSeek,
    this.toggleMute = _ignoreVoid,
    this.openQueue = _ignoreVoid,
    this.openEqualizer = _ignoreVoid,
    this.openLyrics = _ignoreVoid,
    this.toggleShuffle = _ignoreVoid,
    this.openMenu,
    this.openMini,
    this.cycleRepeat = _ignoreVoid,
    this.openJam,
  });

  /// Cycles repeat off, all and one (no effect with Jam audio).
  final VoidCallback cycleRepeat;

  /// Jam page; `null` when the host has none.
  final VoidCallback? openJam;

  final VoidCallback openPlayer, togglePlay, next, previous, toggleLike;
  final VoidCallback? download;
  final ValueChanged<String>? openArtist;

  /// Fracción 0..1 de la pista; solo tiene efecto si `MiniPlayerState.canSeek`.
  final ValueChanged<double> seek;

  /// Volumen 0..1 (ver `MiniPlayerState.canSetVolume`).
  final ValueChanged<double> setVolume;

  /// Silencia o restaura el volumen anterior ([MuteMemory]).
  final VoidCallback toggleMute;

  /// Sección de cola (5), como el transporte.
  final VoidCallback openQueue;

  /// Hoja del ecualizador (`showEqualizerSheet`); solo si
  /// `MiniPlayerState.equalizerAvailable`.
  final VoidCallback openEqualizer;

  /// Letras (modo artista a pantalla completa).
  final VoidCallback openLyrics;

  /// Activa o desactiva el aleatorio (sin efecto con audio de Jam).
  final VoidCallback toggleShuffle;

  /// Modo mini (ventana compacta, solo Windows): botón de los controles de
  /// escritorio. `null`: no hay ventana que reducir y el botón no existe.
  final VoidCallback? openMini;

  /// Menú de la canción (compartir, añadir a una lista…) anclado en un punto
  /// de la pantalla; solo con carril. Los temas lo cablean a su portada y
  /// título con `MiniPlayerInfoTap`. `null`: esa zona no hace nada.
  final ValueChanged<Offset>? openMenu;

  static void _ignoreSeek(double _) {}
  static void _ignoreVoid() {}

  /// Acciones sobre los métodos existentes del controlador y la Jam.
  /// [togglePlay] permite al shell conservar su manejo de errores de Jam.
  factory MiniPlayerActions.forController(
    AppController c, {
    JamController? jam,
    required VoidCallback openPlayer,
    VoidCallback? togglePlay,
    MuteMemory? mute,
    VoidCallback? openQueue,
    VoidCallback? openLyrics,
    ValueChanged<Offset>? openMenu,
    VoidCallback? openMini,
    VoidCallback? openEqualizer,
    VoidCallback? openJam,
  }) {
    final jamAudio = transportJamAudio(c, jam);
    return MiniPlayerActions(
      openPlayer: openPlayer,
      togglePlay:
          togglePlay ??
          () =>
              unawaited(jamAudio ? jam!.togglePlayback() : c.togglePlayback()),
      next: () {
        if (!jamAudio) return unawaited(c.next());
        if (jam!.canSkip) return unawaited(jam.next());
        if (jam.service.rules.votes) jam.service.voteSkip();
      },
      previous: () {
        if (!jamAudio) unawaited(c.previous());
      },
      toggleLike: () {
        final track = c.nowTrack;
        if (track != null) unawaited(c.toggleFavorite(track));
      },
      openArtist: c.openArtist,
      download: () {
        final track = c.nowTrack;
        if (track != null) unawaited(c.downloadTrack(track));
      },
      setVolume: c.setVolume,
      toggleMute: () => (mute ?? MuteMemory()).toggle(c),
      openQueue: openQueue ?? _ignoreVoid,
      openLyrics: openLyrics ?? _ignoreVoid,
      openMenu: openMenu,
      openMini: openMini,
      openEqualizer: openEqualizer ?? _ignoreVoid,
      openJam: openJam,
      cycleRepeat: () {
        if (!jamAudio) c.cycleRepeat();
      },
      toggleShuffle: () {
        if (!jamAudio) c.setShuffle(!c.shuffle);
      },
      seek: (fraction) {
        final duration = c.audio.duration > Duration.zero
            ? c.audio.duration
            : c.nowTrack?.duration ?? Duration.zero;
        if (duration <= Duration.zero) return;
        final position = Duration(
          milliseconds: (duration.inMilliseconds * fraction.clamp(0.0, 1.0))
              .round(),
        );
        unawaited(jamAudio ? jam!.seek(position) : c.seek(position));
      },
    );
  }
}

/// Recuerda el volumen previo al silenciar. Una sola instancia por shell, para
/// que el atajo de silencio y el botón del mini reproductor se restauren igual.
class MuteMemory {
  double _before = 0.7;

  /// Silencia (guardando el volumen) o restaura el último volumen no nulo.
  void toggle(AppController c) {
    if (c.audio.volume > 0) {
      _before = c.audio.volume;
      c.setVolume(0);
    } else {
      c.setVolume(_before);
    }
  }
}

/// Abre la hoja del ecualizador desde [context] (cada oyente tiene el suyo).
VoidCallback equalizerOpener(BuildContext context, AppController c) =>
    () => showEqualizerSheet(context, c);
