import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One JSON file found inside a Spotify data export ZIP.
class SpotifyZipJsonEntry {
  const SpotifyZipJsonEntry({
    required this.name,
    required this.bytes,
    required this.isLibrary,
  });

  final String name;
  final List<int> bytes;

  /// `YourLibrary.json`; the rest are `Playlist1.json`-style files.
  final bool isLibrary;
}

const _endOfCentralDirectory = 0x06054b50;
const _centralFileHeader = 0x02014b50;
const _localFileHeader = 0x04034b50;

/// Reads the JSON files Aurora understands from a Spotify export ZIP.
///
/// Only stored and deflated entries are supported, which is what Spotify and
/// every common ZIP writer produce. [maxBytes] bounds the uncompressed size so
/// a malicious or corrupt archive cannot exhaust memory.
List<SpotifyZipJsonEntry> readSpotifyZipJsonEntries(
  List<int> input, {
  required int maxBytes,
}) {
  final bytes = input is Uint8List ? input : Uint8List.fromList(input);
  if (bytes.length < 22) {
    throw const FormatException('El ZIP está dañado o vacío.');
  }
  final data = ByteData.sublistView(bytes);
  final eocd = _findEndOfCentralDirectory(data);
  if (eocd < 0) {
    throw const FormatException('El archivo no es un ZIP válido.');
  }
  final count = data.getUint16(eocd + 10, Endian.little);
  final directoryOffset = data.getUint32(eocd + 16, Endian.little);
  if (directoryOffset >= bytes.length) {
    throw const FormatException('El ZIP está dañado.');
  }
  var offset = directoryOffset;
  var budget = maxBytes;
  final entries = <SpotifyZipJsonEntry>[];
  for (var i = 0; i < count; i++) {
    if (offset + 46 > bytes.length ||
        data.getUint32(offset, Endian.little) != _centralFileHeader) {
      throw const FormatException('El ZIP está dañado.');
    }
    final method = data.getUint16(offset + 10, Endian.little);
    final compressedSize = data.getUint32(offset + 20, Endian.little);
    final uncompressedSize = data.getUint32(offset + 24, Endian.little);
    final nameLength = data.getUint16(offset + 28, Endian.little);
    final extraLength = data.getUint16(offset + 30, Endian.little);
    final commentLength = data.getUint16(offset + 32, Endian.little);
    final localOffset = data.getUint32(offset + 42, Endian.little);
    final nameStart = offset + 46;
    final nameEnd = nameStart + nameLength;
    if (nameEnd > bytes.length) {
      throw const FormatException('El ZIP está dañado.');
    }
    final name = utf8.decode(
      bytes.sublist(nameStart, nameEnd),
      allowMalformed: true,
    );
    offset = nameEnd + extraLength + commentLength;
    final base = _baseName(name).toLowerCase();
    final isLibrary = base == 'yourlibrary.json';
    final isPlaylist = RegExp(r'^playlist\d*\.json$').hasMatch(base);
    if (!isLibrary && !isPlaylist) continue;
    if (uncompressedSize > budget) {
      throw const FormatException(
        'El ZIP contiene datos que superan el límite permitido.',
      );
    }
    final content = _readEntry(
      data,
      bytes,
      method: method,
      localOffset: localOffset,
      compressedSize: compressedSize,
      limit: budget,
    );
    if (content.length > budget) {
      throw const FormatException(
        'El ZIP contiene datos que superan el límite permitido.',
      );
    }
    budget -= content.length;
    entries.add(
      SpotifyZipJsonEntry(name: name, bytes: content, isLibrary: isLibrary),
    );
  }
  // `YourLibrary.json` first so liked songs and favourites are known before
  // playlists reuse their tracks.
  entries.sort(
    (a, b) => a.isLibrary == b.isLibrary ? 0 : (a.isLibrary ? -1 : 1),
  );
  return entries;
}

List<int> _readEntry(
  ByteData data,
  Uint8List bytes, {
  required int method,
  required int localOffset,
  required int compressedSize,
  required int limit,
}) {
  if (localOffset + 30 > bytes.length ||
      data.getUint32(localOffset, Endian.little) != _localFileHeader) {
    throw const FormatException('El ZIP está dañado.');
  }
  final nameLength = data.getUint16(localOffset + 26, Endian.little);
  final extraLength = data.getUint16(localOffset + 28, Endian.little);
  final start = localOffset + 30 + nameLength + extraLength;
  final end = start + compressedSize;
  if (start < 0 || end > bytes.length) {
    throw const FormatException('El ZIP está dañado.');
  }
  final compressed = bytes.sublist(start, end);
  if (method == 0) return compressed;
  if (method == 8) {
    try {
      return _inflateBounded(compressed, limit: limit);
    } on _ZipTooLarge {
      throw const FormatException(
        'El ZIP contiene datos que superan el límite permitido.',
      );
    } on FormatException {
      throw const FormatException('No se pudo descomprimir el ZIP.');
    }
  }
  throw const FormatException('El ZIP usa una compresión no compatible.');
}

int _findEndOfCentralDirectory(ByteData data) {
  final length = data.lengthInBytes;
  final min = length - 22 - 0xffff;
  for (var i = length - 22; i >= 0 && i >= min; i--) {
    if (data.getUint32(i, Endian.little) == _endOfCentralDirectory) return i;
  }
  return -1;
}

String _baseName(String path) =>
    path.replaceAll('\\', '/').split('/').last.trim();

/// Inflates [compressed] and stops as soon as the output passes [limit]. The
/// size declared in the ZIP header cannot be trusted, so the limit is enforced
/// while decompressing instead of after.
List<int> _inflateBounded(List<int> compressed, {required int limit}) {
  final sink = _LimitedSink(limit);
  final conversion = ZLibDecoder(raw: true).startChunkedConversion(sink);
  conversion.add(compressed);
  conversion.close();
  return sink.takeBytes();
}

class _ZipTooLarge implements Exception {
  const _ZipTooLarge();
}

class _LimitedSink extends ByteConversionSinkBase {
  _LimitedSink(this.limit);

  final int limit;
  final _out = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (_out.length + chunk.length > limit) {
      throw const _ZipTooLarge();
    }
    _out.add(chunk);
  }

  @override
  void close() {}

  List<int> takeBytes() => _out.takeBytes();
}
