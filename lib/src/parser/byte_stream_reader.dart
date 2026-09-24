import 'dart:convert';
import 'dart:typed_data';

/// High-performance sequential binary reader wrapping [ByteData].
class ByteStreamReader {
  final Uint8List bytes;
  final ByteData data;
  int position = 0;

  ByteStreamReader(this.bytes) : data = ByteData.sublistView(bytes);

  factory ByteStreamReader.fromList(List<int> list) {
    final uint8 = list is Uint8List ? list : Uint8List.fromList(list);
    return ByteStreamReader(uint8);
  }

  int get length => bytes.length;
  int get remaining => length - position;
  bool get isEof => position >= length;

  void ensureRemaining(int count) {
    if (position + count > length) {
      throw FormatException(
        'Unexpected end of stream at position $position, requested $count bytes, total length $length',
      );
    }
  }

  void skip(int count) {
    ensureRemaining(count);
    position += count;
  }

  int readUint8() {
    ensureRemaining(1);
    final val = data.getUint8(position);
    position += 1;
    return val;
  }

  int readInt8() {
    ensureRemaining(1);
    final val = data.getInt8(position);
    position += 1;
    return val;
  }

  int readInt16LE() {
    ensureRemaining(2);
    final val = data.getInt16(position, Endian.little);
    position += 2;
    return val;
  }

  int readUint16LE() {
    ensureRemaining(2);
    final val = data.getUint16(position, Endian.little);
    position += 2;
    return val;
  }

  int readInt32LE() {
    ensureRemaining(4);
    final val = data.getInt32(position, Endian.little);
    position += 4;
    return val;
  }

  int readUint32LE() {
    ensureRemaining(4);
    final val = data.getUint32(position, Endian.little);
    position += 4;
    return val;
  }

  double readFloat64BE() {
    ensureRemaining(8);
    final val = data.getFloat64(position, Endian.big);
    position += 8;
    return val;
  }

  bool readBool() => readUint8() != 0;

  Uint8List readBytes(int count) {
    ensureRemaining(count);
    final sub = bytes.sublist(position, position + count);
    position += count;
    return sub;
  }

  /// Fixed-width string field: 1 length byte + [fieldLength] data bytes.
  String readStringByteLength(int fieldLength) {
    ensureRemaining(1 + fieldLength);
    final stringLength = readUint8();
    final fieldBytes = readBytes(fieldLength);
    final effectiveLength = stringLength < fieldLength ? stringLength : fieldLength;
    if (effectiveLength <= 0) return '';
    return _decodeString(fieldBytes.sublist(0, effectiveLength));
  }

  /// Skips 4 unused bytes, reads 1 byte length, then string content.
  String readStringIntUnused() {
    skip(4);
    if (remaining < 1) return '';
    final len = readUint8();
    if (len <= 0) return '';
    final strBytes = readBytes(len);
    return _decodeString(strBytes);
  }

  /// Reads int32 length, skips 1 byte, then reads (length - 1) bytes.
  String readStringIntByte() {
    final len = readInt32LE() - 1;
    skip(1);
    if (len <= 0) return '';
    final strBytes = readBytes(len);
    return _decodeString(strBytes);
  }

  /// Reads int32 length, then reads length bytes.
  String readStringInt() {
    final len = readInt32LE();
    if (len <= 0) return '';
    final strBytes = readBytes(len);
    return _decodeString(strBytes);
  }

  /// Reads RGBA / RGB color and returns 0xAARRGGBB.
  int readColor([bool readAlpha = false]) {
    final r = readUint8();
    final g = readUint8();
    final b = readUint8();
    int a = 255;
    if (readAlpha) {
      a = readUint8();
    } else {
      skip(1);
    }
    return (a << 24) | (r << 16) | (g << 8) | b;
  }

  static String _decodeString(Uint8List rawBytes) {
    try {
      return latin1.decode(rawBytes);
    } catch (_) {
      return utf8.decode(rawBytes, allowMalformed: true);
    }
  }
}
