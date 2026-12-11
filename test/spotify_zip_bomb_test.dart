import 'dart:io';
import 'dart:typed_data';

import 'package:aurora_music/features/import/application/spotify_zip.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a one-entry ZIP whose header claims [declaredSize] bytes.
Uint8List _zip(String name, List<int> content, {required int declaredSize}) {
  final compressed = ZLibEncoder(raw: true).convert(content);
  final nameBytes = name.codeUnits;
  final local = ByteData(30)
    ..setUint32(0, 0x04034b50, Endian.little)
    ..setUint16(8, 8, Endian.little)
    ..setUint32(18, compressed.length, Endian.little)
    ..setUint32(22, declaredSize, Endian.little)
    ..setUint16(26, nameBytes.length, Endian.little);
  final central = ByteData(46)
    ..setUint32(0, 0x02014b50, Endian.little)
    ..setUint16(10, 8, Endian.little)
    ..setUint32(20, compressed.length, Endian.little)
    ..setUint32(24, declaredSize, Endian.little)
    ..setUint16(28, nameBytes.length, Endian.little);
  final directoryOffset = 30 + nameBytes.length + compressed.length;
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(10, 1, Endian.little)
    ..setUint32(16, directoryOffset, Endian.little);
  return Uint8List.fromList([
    ...local.buffer.asUint8List(),
    ...nameBytes,
    ...compressed,
    ...central.buffer.asUint8List(),
    ...nameBytes,
    ...end.buffer.asUint8List(),
  ]);
}

void main() {
  test('reads a normal entry', () {
    final entries = readSpotifyZipJsonEntries(
      _zip('Playlist1.json', '{"a":1}'.codeUnits, declaredSize: 7),
      maxBytes: 1000,
    );
    expect(String.fromCharCodes(entries.single.bytes), '{"a":1}');
  });

  test('stops inflating an entry that lies about its size', () {
    final bomb = _zip(
      'Playlist1.json',
      Uint8List(20 * 1024 * 1024),
      declaredSize: 10,
    );
    expect(
      () => readSpotifyZipJsonEntries(bomb, maxBytes: 1000),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('superan el límite'),
        ),
      ),
    );
  });
}
