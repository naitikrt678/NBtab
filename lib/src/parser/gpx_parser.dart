import 'dart:convert';
import 'dart:typed_data';

import '../model/score.dart';
import 'gpif_parser.dart';
import 'gpx_file_system.dart';

/// Pure Dart decoder for Guitar Pro 6 (.gpx) container files.
class GpxParser {
  /// Parses in-memory .gpx bytes into a [Score].
  static Score parse(Uint8List bytes) {
    final files = GpxFileSystem.extract(bytes);

    Uint8List? gpifBytes;
    for (final entry in files.entries) {
      if (entry.key.toLowerCase().endsWith('score.gpif')) {
        gpifBytes = entry.value;
        break;
      }
    }

    if (gpifBytes == null) {
      throw const FormatException('No score.gpif found in GPX container');
    }

    final xmlString = utf8.decode(gpifBytes, allowMalformed: true);
    return GpifParser.parse(xmlString);
  }
}
