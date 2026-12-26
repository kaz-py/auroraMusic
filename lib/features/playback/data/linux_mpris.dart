part of 'media_controls.dart';

class _LinuxMpris extends DBusObject {
  _LinuxMpris(this.controls) : super(DBusObjectPath('/org/mpris/MediaPlayer2'));

  static const root = 'org.mpris.MediaPlayer2';
  static const player = '$root.Player';
  final MediaControls controls;
  final _bus = DBusClient.session();
  AudioBackend get audio => controls.audio;
  Track? _track;
  int _serial = 0;
  String _lastStatus = 'Stopped';
  double? _lastVolume;
  Duration _lastDuration = Duration.zero;

  Future<void> start() async {
    try {
      await _bus.registerObject(this);
      final reply = await _bus.requestName(
        '$root.AuroraMusic.instance$pid',
        flags: {DBusRequestNameFlag.doNotQueue},
      );
      if (reply != DBusRequestNameReply.primaryOwner) {
        throw StateError('MPRIS name unavailable');
      }
      audio.addListener(_publish);
    } catch (_) {
      await _bus.close();
      rethrow;
    }
  }

  Future<void> close() async {
    audio.removeListener(_publish);
    await _bus.close();
  }

  DBusObjectPath get _trackPath =>
      DBusObjectPath('${path.value}/Track/$_serial');
  Duration get _duration => _track == null
      ? Duration.zero
      : _track!.duration > Duration.zero
      ? _track!.duration
      : audio.duration;
  String get _status => _track == null || audio.lastError != null
      ? 'Stopped'
      : audio.isPlaying
      ? 'Playing'
      : 'Paused';
  bool get _canSeek => _duration > Duration.zero;

  DBusDict get _metadata {
    final track = _track;
    if (track == null) return DBusDict.stringVariant({});
    final art = track.artworkUrl;
    return DBusDict.stringVariant({
      'mpris:trackid': _trackPath,
      if (_canSeek) 'mpris:length': DBusInt64(_duration.inMicroseconds),
      'xesam:title': DBusString(track.title),
      'xesam:artist': DBusArray.string([track.artist]),
      if (track.album != null) 'xesam:album': DBusString(track.album!),
      if (art != null && art.isNotEmpty)
        'mpris:artUrl': DBusString(
          art.startsWith('/') ? Uri.file(art).toString() : art,
        ),
    });
  }

  void updateTrack(Track? track) {
    if (track?.id != _track?.id) _serial++;
    _track = track;
    _publish(metadata: true);
  }

  void _publish({bool metadata = false}) {
    final status = _status;
    final volume = audio.volume;
    final duration = _duration;
    if (!metadata &&
        status == _lastStatus &&
        volume == _lastVolume &&
        duration == _lastDuration) {
      return;
    }
    final changed = <String, DBusValue>{
      if (status != _lastStatus) 'PlaybackStatus': DBusString(status),
      if (volume != _lastVolume) 'Volume': DBusDouble(volume),
      if (metadata || duration != _lastDuration) ...{
        'Metadata': _metadata,
        'CanSeek': DBusBoolean(_canSeek),
      },
    };
    _lastStatus = status;
    _lastVolume = volume;
    _lastDuration = duration;
    unawaited(emitPropertiesChanged(player, changedProperties: changed));
  }

  Map<String, DBusValue> _properties(String interface) => switch (interface) {
    root => {
      'Identity': const DBusString('Aurora Music'),
      'DesktopEntry': const DBusString('com.aurora.aurora_music'),
      'CanQuit': const DBusBoolean(false),
      'CanRaise': const DBusBoolean(false),
      'HasTrackList': const DBusBoolean(false),
      'SupportedUriSchemes': DBusArray.string([]),
      'SupportedMimeTypes': DBusArray.string([]),
    },
    player => {
      'PlaybackStatus': DBusString(_status),
      'Metadata': _metadata,
      'Position': DBusInt64(audio.position.inMicroseconds),
      'Volume': DBusDouble(audio.volume),
      'CanSeek': DBusBoolean(_canSeek),
      for (final key in [
        'CanControl',
        'CanPlay',
        'CanPause',
        'CanGoNext',
        'CanGoPrevious',
      ])
        key: const DBusBoolean(true),
      for (final key in ['Rate', 'MinimumRate', 'MaximumRate'])
        key: const DBusDouble(1),
    },
    _ => {},
  };

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_properties(interface));

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = _properties(interface)[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    if (interface != player || value is! DBusDouble || !value.value.isFinite) {
      return DBusMethodErrorResponse.invalidArgs();
    }
    if (name == 'Volume') {
      audio.setVolume(value.value.clamp(0.0, 1.0));
      _publish();
    } else if (name != 'Rate' || value.value != 1) {
      return DBusMethodErrorResponse.notSupported();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != player) {
      return DBusMethodErrorResponse.unknownMethod();
    }
    final args = call.values;
    try {
      switch ((call.name, call.signature.value)) {
        case ('Play', ''):
          if (!audio.isPlaying) await controls.onPlay();
        case ('Pause', ''):
          if (audio.isPlaying) await controls.onPause();
        case ('PlayPause', ''):
          await (audio.isPlaying ? controls.onPause() : controls.onPlay());
        case ('Stop', ''):
          await controls.onStop();
        case ('Next', ''):
          await controls.onNext();
        case ('Previous', ''):
          await controls.onPrevious();
        case ('Seek', 'x'):
          if (_canSeek) {
            final offset = args.first.asInt64();
            if (offset > (_duration - audio.position).inMicroseconds) {
              await controls.onNext();
            } else {
              final target = audio.position + Duration(microseconds: offset);
              await _seek(target.isNegative ? Duration.zero : target);
            }
          }
        case ('SetPosition', 'ox'):
          final target = Duration(microseconds: args.last.asInt64());
          if (_canSeek &&
              args.first == _trackPath &&
              !target.isNegative &&
              target <= _duration) {
            await _seek(target);
          }
        default:
          return DBusMethodErrorResponse.unknownMethod();
      }
      return DBusMethodSuccessResponse();
    } catch (_) {
      return DBusMethodErrorResponse.failed('Playback command failed');
    }
  }

  Future<void> _seek(Duration target) async {
    await controls.onSeek(target);
    await emitSignal(player, 'Seeked', [DBusInt64(target.inMicroseconds)]);
  }

  @override
  List<DBusIntrospectInterface> introspect() => parseDBusIntrospectXml('''
    <node>
      <interface name="$root">${_propertyXml(root)}</interface>
      <interface name="$player">
        ${_propertyXml(player)}
        <method name="Play"/><method name="Pause"/><method name="PlayPause"/>
        <method name="Stop"/><method name="Next"/><method name="Previous"/>
        <method name="Seek"><arg type="x" direction="in"/></method>
        <method name="SetPosition"><arg type="o" direction="in"/><arg type="x" direction="in"/></method>
        <signal name="Seeked"><arg type="x"/></signal>
      </interface>
    </node>''').interfaces;

  String _propertyXml(String interface) => _properties(interface).entries.map((
    e,
  ) {
    final access = e.key == 'Volume' || e.key == 'Rate' ? 'readwrite' : 'read';
    return '<property name="${e.key}" type="${e.value.signature.value}" access="$access"/>';
  }).join();
}
