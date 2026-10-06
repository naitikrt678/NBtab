import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

import '../model/score.dart';
import 'gpif_parser.dart';

/// Pure Dart decoder for Guitar Pro 7 & 8 (.gp) ZIP container files.
class Gp7Parser {
  /// Maximum allowed decompressed archive size for zip bomb prevention (100 MB).
  static const int maxDecompressedSize = 100 * 1024 * 1024;

  /// Parses in-memory .gp bytes into a [Score].
  static Score parse(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
    } catch (e) {
      throw FormatException('Failed to unpack Guitar Pro zip archive: $e');
    }

    int totalSize = 0;
    Uint8List? gpifBytes;

    for (final file in archive) {
      if (file.isFile) {
        totalSize += file.size;
        if (totalSize > maxDecompressedSize || file.size > maxDecompressedSize) {
          throw const FormatException(
            'Guitar Pro archive exceeds safe memory limit (zip bomb prevention)',
          );
        }

        if (file.name.toLowerCase().endsWith('score.gpif')) {
          final content = file.content;
          if (content is Uint8List) {
            gpifBytes = content;
          } else if (content is List<int>) {
            gpifBytes = Uint8List.fromList(content);
          }
        }
      }
    }

    if (gpifBytes == null) {
      throw const FormatException('No score.gpif found in Guitar Pro zip archive');
    }

    final xmlString = utf8.decode(gpifBytes, allowMalformed: true);
    return GpifParser.parse(xmlString);
  }
}
