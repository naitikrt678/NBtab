import 'dart:convert';
import 'dart:typed_data';

import '../model/score.dart';
import 'gp3_to_5_parser.dart';
import 'gp7_parser.dart';
import 'gpx_file_system.dart';
import 'gpx_parser.dart';

export 'byte_stream_reader.dart';
export 'gp3_to_5_parser.dart';
export 'gp7_parser.dart';
export 'gpif_parser.dart';
export 'gpx_file_system.dart';
export 'gpx_parser.dart';

/// Supported Guitar Pro file format families.
enum GpFormat {
  gp3To5,
  gpx,
  gp7To8,
}

/// Main entry point for Guitar Pro binary parsing with automatic format detection.
class GpParser {
  /// Detects the format family of a Guitar Pro file based on header bytes.
  static GpFormat detectFormat(Uint8List bytes) {
    if (bytes.length < 4) {
      throw const FormatException('File too small to detect Guitar Pro format');
    }

    // 1. Check for standard ZIP signature ('PK\x03\x04', 'PK\x05\x06', 'PK\x07\x08')
    if (bytes[0] == 0x50 && bytes[1] == 0x4B) {
      if ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
          (bytes[2] == 0x05 && bytes[3] == 0x06) ||
          (bytes[2] == 0x07 && bytes[3] == 0x08)) {
        return GpFormat.gp7To8;
      }
    }

    // 2. Check for GPX BCFZ / BCFS signature
    final header4 = latin1.decode(bytes.sublist(0, 4));
    if (header4 == GpxFileSystem.headerBcFz || header4 == GpxFileSystem.headerBcFs) {
      return GpFormat.gpx;
    }

    // 3. Check for legacy Guitar Pro 3-5 signature
    if (bytes.length >= 31) {
      final len = bytes[0];
      if (len > 0 && len <= 30 && len + 1 <= bytes.length) {
        final versionStr = latin1.decode(bytes.sublist(1, len + 1));
        if (versionStr.startsWith('FICHIER GUITAR PRO') ||
            versionStr.startsWith('FICHIER TAB')) {
          return GpFormat.gp3To5;
        }
      }
    }

    // Secondary scan within initial bytes for legacy signature
    final scanLimit = bytes.length < 64 ? bytes.length : 64;
    final headerStr = latin1.decode(bytes.sublist(0, scanLimit), allowInvalid: true);
    if (headerStr.contains('FICHIER GUITAR PRO') || headerStr.contains('FICHIER TAB')) {
      return GpFormat.gp3To5;
    }

    throw FormatException(
      'Unsupported or unknown Guitar Pro file format header: "${header4.replaceAll(RegExp(r'[^\x20-\x7E]'), '.')}"',
    );
  }

  /// Automatically parses a Guitar Pro file (.gp3, .gp4, .gp5, .gpx, .gp).
  static Score parse(Uint8List bytes) {
    final format = detectFormat(bytes);
    switch (format) {
      case GpFormat.gp7To8:
        return Gp7Parser.parse(bytes);
      case GpFormat.gpx:
        return GpParser._parseGpx(bytes);
      case GpFormat.gp3To5:
        return Gp3To5Parser.parse(bytes);
    }
  }

  static Score _parseGpx(Uint8List bytes) {
    return GpxParser.parse(bytes);
  }
}
