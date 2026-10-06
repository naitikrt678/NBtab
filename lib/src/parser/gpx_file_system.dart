import 'dart:convert';
import 'dart:typed_data';

/// Bitwise reader for GPX decompression streams.
class BitReader {
  final Uint8List bytes;
  int _position = 0;
  int _bitPosition = 8;
  int _currentByte = 0;

  BitReader(this.bytes);

  int get position => _position;
  bool get isEof => _position >= bytes.length && _bitPosition >= 8;

  int readBit() {
    if (_bitPosition >= 8) {
      if (_position >= bytes.length) {
        return 0;
      }
      _currentByte = bytes[_position++];
      _bitPosition = 0;
    }
    final val = (_currentByte >> (7 - _bitPosition)) & 0x01;
    _bitPosition++;
    return val;
  }

  int readBits(int count) {
    int bits = 0;
    for (int i = count - 1; i >= 0; i--) {
      bits |= (readBit() << i);
    }
    return bits;
  }

  int readBitsReversed(int count) {
    int bits = 0;
    for (int i = 0; i < count; i++) {
      bits |= (readBit() << i);
    }
    return bits;
  }

  int readByte() => readBits(8);

  Uint8List readBytes(int count) {
    final result = Uint8List(count);
    for (int i = 0; i < count; i++) {
      result[i] = readByte();
    }
    return result;
  }
}

/// Extractor for Guitar Pro 6 (.gpx) BCFZ and BCFS filesystem containers.
class GpxFileSystem {
  static const String headerBcFz = 'BCFZ';
  static const String headerBcFs = 'BCFS';
  static const int sectorSize = 0x1000;
  static const int maxDecompressedSize = 100 * 1024 * 1024; // 100 MB safe limit

  /// Extracts files from GPX byte payload. Returns a map of fileName -> fileData.
  static Map<String, Uint8List> extract(Uint8List bytes) {
    if (bytes.length < 8) {
      throw const FormatException('File too small to be a GPX container');
    }

    final header = latin1.decode(bytes.sublist(0, 4));
    Uint8List uncompressedData;

    if (header == headerBcFz) {
      final bitReader = BitReader(bytes.sublist(4));
      final decompressed = _decompress(bitReader);
      // Skip the 4-byte BCFS header in decompressed stream
      uncompressedData = decompressed.length >= 4 ? decompressed.sublist(4) : Uint8List(0);
    } else if (header == headerBcFs) {
      // Skip the 4-byte BCFS header in uncompressed stream
      uncompressedData = bytes.sublist(4);
    } else {
      throw FormatException('Unsupported GPX container header: $header');
    }

    return _readFileSystemEntries(uncompressedData);
  }

  static Uint8List _decompress(BitReader src) {
    final headerBytes = src.readBytes(4);
    final expectedLength = headerBytes[0] |
        (headerBytes[1] << 8) |
        (headerBytes[2] << 16) |
        (headerBytes[3] << 24);

    if (expectedLength <= 0 || expectedLength > maxDecompressedSize) {
      throw FormatException('Suspicious uncompressed GPX length: $expectedLength');
    }

    final buffer = Uint8List(expectedLength);
    int pos = 0;

    try {
      while (pos < expectedLength && !src.isEof) {
        final flag = src.readBits(1);
        if (flag == 1) {
          final wordSize = src.readBits(4);
          final offset = src.readBitsReversed(wordSize);
          final size = src.readBitsReversed(wordSize);

          final sourcePosition = pos - offset;
          final toRead = offset < size ? offset : size;

          for (int i = 0; i < toRead; i++) {
            if (pos < expectedLength && sourcePosition + i >= 0) {
              buffer[pos++] = buffer[sourcePosition + i];
            }
          }
        } else {
          final size = src.readBitsReversed(2);
          for (int i = 0; i < size; i++) {
            if (pos < expectedLength) {
              buffer[pos++] = src.readByte();
            }
          }
        }
      }
    } catch (_) {
      // End of bit stream or format error handled defensively
    }

    return buffer;
  }

  static Map<String, Uint8List> _readFileSystemEntries(Uint8List data) {
    final files = <String, Uint8List>{};
    int offset = sectorSize;

    while (offset + 3 < data.length) {
      final entryType = _getInt32LE(data, offset);
      if (entryType == 2) {
        final fileName = _getString(data, offset + 0x04, 127).trim();
        final fileSize = _getInt32LE(data, offset + 0x8C);

        if (fileName.isNotEmpty && fileSize > 0 && fileSize <= maxDecompressedSize) {
          final dataPointerOffset = offset + 0x94;
          int sectorCount = 0;
          final fileBuffer = BytesBuilder(copy: false);

          while (dataPointerOffset + 4 * sectorCount + 3 < data.length) {
            final sector = _getInt32LE(data, dataPointerOffset + 4 * sectorCount++);
            if (sector != 0) {
              final dataOffset = sector * sectorSize;
              if (dataOffset + sectorSize <= data.length) {
                fileBuffer.add(data.sublist(dataOffset, dataOffset + sectorSize));
              } else if (dataOffset < data.length) {
                fileBuffer.add(data.sublist(dataOffset));
              }
            } else {
              break;
            }
          }

          final raw = fileBuffer.toBytes();
          final actualLength = fileSize < raw.length ? fileSize : raw.length;
          files[fileName] = raw.sublist(0, actualLength);
        }
      }
      offset += sectorSize;
    }

    return files;
  }

  static String _getString(Uint8List data, int offset, int maxLength) {
    final buffer = StringBuffer();
    for (int i = 0; i < maxLength; i++) {
      if (offset + i >= data.length) break;
      final code = data[offset + i];
      if (code == 0) break;
      buffer.writeCharCode(code);
    }
    return buffer.toString();
  }

  static int _getInt32LE(Uint8List data, int offset) {
    if (offset + 3 >= data.length) return 0;
    return (data[offset] |
            (data[offset + 1] << 8) |
            (data[offset + 2] << 16) |
            (data[offset + 3] << 24))
        .toSigned(32);
  }
}
