import 'dart:typed_data';

import '../model/score.dart';
import 'gp3_to_5_parser.dart';

export 'byte_stream_reader.dart';
export 'gp3_to_5_parser.dart';

/// Main entry point for Guitar Pro binary parsing.
class GpParser {
  /// Automatically parses a binary Guitar Pro byte array (.gp3, .gp4, .gp5).
  static Score parse(Uint8List bytes) {
    return Gp3To5Parser.parse(bytes);
  }
}
