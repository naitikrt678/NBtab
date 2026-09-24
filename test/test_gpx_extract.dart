import 'dart:io';
import 'package:nbtab/src/parser/gpx_file_system.dart';

void main() {
  final bytes = File('alphaTab-develop/packages/alphatab/test-data/guitarpro6/bends.gpx').readAsBytesSync();
  print('Total input bytes: ${bytes.length}');
  final bitReader = BitReader(bytes.sublist(4));
  final headerBytes = bitReader.readBytes(4);
  final expectedLength = headerBytes[0] |
      (headerBytes[1] << 8) |
      (headerBytes[2] << 16) |
      (headerBytes[3] << 24);
  print('Expected uncompressed length: $expectedLength');
}
