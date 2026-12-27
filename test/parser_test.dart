import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:nbtab/nbtab.dart';
import 'package:test/test.dart';

void main() {
  group('ByteStreamReader', () {
    test('reads integers, booleans, and floats correctly', () {
      final bytes = Uint8List(16);
      final bd = ByteData.sublistView(bytes);
      bd.setUint8(0, 42);
      bd.setInt8(1, -7);
      bd.setInt16(2, 1000, Endian.little);
      bd.setInt32(4, 12345678, Endian.little);
      bd.setFloat64(8, 3.14159, Endian.big);

      final reader = ByteStreamReader(bytes);
      expect(reader.readUint8(), equals(42));
      expect(reader.readInt8(), equals(-7));
      expect(reader.readInt16LE(), equals(1000));
      expect(reader.readInt32LE(), equals(12345678));
      expect(reader.readFloat64BE(), closeTo(3.14159, 0.00001));
      expect(reader.isEof, isTrue);
    });

    test('reads string byte length correctly', () {
      final strBytes = Uint8List.fromList([
        4, // string length
        ...latin1.encode('Test'),
        0, 0, 0, 0, // padding up to field length 8
      ]);
      final reader = ByteStreamReader(strBytes);
      expect(reader.readStringByteLength(8), equals('Test'));
    });
  });

  group('Gp3To5Parser with Synthetic Byte Arrays', () {
    test('throws on unsupported format header', () {
      final badBytes = Uint8List.fromList([
        10,
        ...latin1.encode('INVALID HEADER'),
        0, 0, 0, 0,
      ]);
      expect(() => GpParser.parse(badBytes), throwsFormatException);
    });

    test('parses synthetic minimal GP3 byte stream', () {
      final builder = BytesBuilder();

      // 1. Version: 1 byte length + 30 bytes
      const ver = 'FICHIER GUITAR PRO v3.00';
      builder.addByte(ver.length);
      final verBytes = Uint8List(30);
      verBytes.setRange(0, ver.length, latin1.encode(ver));
      builder.add(verBytes);

      // 2. Score Info: 9 unused strings + noticeLines (0)
      void addStringIntUnused(String s) {
        // 4 unused bytes
        builder.add([0, 0, 0, 0]);
        builder.addByte(s.length);
        builder.add(latin1.encode(s));
      }

      addStringIntUnused('My Song'); // title
      addStringIntUnused('Sub'); // subTitle
      addStringIntUnused('Artist'); // artist
      addStringIntUnused('Album'); // album
      addStringIntUnused('Words'); // words
      addStringIntUnused('Copyright'); // copyright
      addStringIntUnused('Tabber'); // tab
      addStringIntUnused('Notes'); // instructions

      // noticeLines = 0
      final noticeInt = ByteData(4)..setInt32(0, 0, Endian.little);
      builder.add(noticeInt.buffer.asUint8List());

      // 3. Triplet feel (bool)
      builder.addByte(0);

      // 4. Tempo = 120
      final tempoBytes = ByteData(4)..setInt32(0, 120, Endian.little);
      builder.add(tempoBytes.buffer.asUint8List());

      // 5. Key sig (int32)
      final keySigBytes = ByteData(4)..setInt32(0, 0, Endian.little);
      builder.add(keySigBytes.buffer.asUint8List());

      // 6. Playback infos: 4 ports * 16 channels = 64
      // Each channel: 4-byte program + vol(1) + bal(1) + 4 bytes effects + 2 blanks = 12 bytes
      for (int i = 0; i < 64; i++) {
        final prog = ByteData(4)..setInt32(0, 25, Endian.little);
        builder.add(prog.buffer.asUint8List());
        builder.addByte(100); // volume
        builder.addByte(64); // balance
        builder.add([0, 0, 0, 0]); // chorus, reverb, phase, tremolo
        builder.add([0, 0]); // blanks
      }

      // 7. barCount = 1, trackCount = 1
      final counts = ByteData(8)
        ..setInt32(0, 1, Endian.little)
        ..setInt32(4, 1, Endian.little);
      builder.add(counts.buffer.asUint8List());

      // 8. MasterBar 0: flags (0x01 | 0x02 = time sig 4/4)
      builder.addByte(0x01 | 0x02);
      builder.addByte(4); // num
      builder.addByte(4); // den

      // 9. Track 0: flags(0), name(1 len + 40 bytes), stringCount(6), 7 tunings, port(1), chan(1), effectChan(1), frets(24), capo(0), color(4)
      builder.addByte(0); // flags
      builder.addByte(6);
      final trackName = Uint8List(40);
      trackName.setRange(0, 6, latin1.encode('Guitar'));
      builder.add(trackName);

      final trackData = ByteData(4 * 12);
      trackData.setInt32(0, 6, Endian.little); // string count = 6
      trackData.setInt32(4, 64, Endian.little); // E4
      trackData.setInt32(8, 59, Endian.little); // B3
      trackData.setInt32(12, 55, Endian.little); // G3
      trackData.setInt32(16, 50, Endian.little); // D3
      trackData.setInt32(20, 45, Endian.little); // A2
      trackData.setInt32(24, 40, Endian.little); // E2
      trackData.setInt32(28, 0, Endian.little); // 7th unused
      trackData.setInt32(32, 1, Endian.little); // port 1
      trackData.setInt32(36, 1, Endian.little); // channel 1
      trackData.setInt32(40, 2, Endian.little); // effect channel 2
      trackData.setInt32(44, 24, Endian.little); // frets
      builder.add(trackData.buffer.asUint8List());

      final capoBytes = ByteData(4)..setInt32(0, 0, Endian.little);
      builder.add(capoBytes.buffer.asUint8List());
      builder.add([255, 0, 0, 0]); // color: r=255, g=0, b=0, skip 1

      // 10. Bar 0 (Track 0): beatCount = 1
      final beatCountBytes = ByteData(4)..setInt32(0, 1, Endian.little);
      builder.add(beatCountBytes.buffer.asUint8List());

      // Beat 0: flags = 0, duration = 0 (quarter), stringFlags = (1 << 6) -> 1 note on string 1
      builder.addByte(0); // beat flags
      builder.addByte(0); // duration = 0 (quarter)
      builder.addByte(1 << 6); // string 1 flag (highest string)

      // Note 0 on string 1: flags = 0x20 (has fret), noteType = 1 (normal), fret = 5
      builder.addByte(0x20); // note flags (fret present)
      builder.addByte(1); // noteType: 1 = normal note
      builder.addByte(5); // fret 5

      final syntheticBytes = builder.toBytes();
      final score = GpParser.parse(syntheticBytes);

      expect(score.title, equals('My Song'));
      expect(score.artist, equals('Artist'));
      expect(score.tempo, equals(120));
      expect(score.tracks.length, equals(1));
      expect(score.tracks.first.name, equals('Guitar'));
      expect(score.masterBars.length, equals(1));
      expect(score.masterBars.first.timeSignatureNumerator, equals(4));
      expect(score.masterBars.first.timeSignatureDenominator, equals(4));

      final bar = score.tracks.first.measures.first;
      expect(bar.voices.length, equals(1));
      expect(bar.voices.first.beats.length, equals(1));

      final beat = bar.voices.first.beats.first;
      expect(beat.duration, equals(DurationValue.quarter));
      expect(beat.notes.length, equals(1));
      expect(beat.notes.first.fret, equals(5));
      expect(beat.notes.first.string, equals(6));
    });
  });

  group('Gp3To5Parser Real-World Fixtures', () {
    test('parses guitarpro3 bends.gp3 correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro3/bends.gp3');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
      expect(score.tracks.first.measures.isNotEmpty, isTrue);

      // Verify bends are parsed
      bool foundBend = false;
      for (final track in score.tracks) {
        for (final measure in track.measures) {
          for (final voice in measure.voices) {
            for (final beat in voice.beats) {
              for (final note in beat.notes) {
                if (note.bendPoints.isNotEmpty) {
                  foundBend = true;
                  break;
                }
              }
            }
          }
        }
      }
      expect(foundBend, isTrue);
    });

    test('parses guitarpro4 bends.gp4 correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro4/bends.gp4');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
      expect(score.tempo, greaterThan(0));
    });

    test('parses guitarpro5 bends.gp5 correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro5/bends.gp5');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
      expect(score.tracks.first.measures.isNotEmpty, isTrue);
    });

    test('parses guitarpro5 full-song.gp5 correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro5/full-song.gp5');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.length, greaterThan(1));
      expect(score.masterBars.length, greaterThan(10));
    });

    test('batch parses all guitarpro3 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro3');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gp3')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });

    test('batch parses all guitarpro4 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro4');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gp4')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });

    test('batch parses all guitarpro5 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro5');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gp5')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });
  });

  group('Gp6Parser (.gpx) Real-World Fixtures', () {
    test('parses guitarpro6 bends.gpx correctly with bend points', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro6/bends.gpx');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);

      bool foundBend = false;
      for (final track in score.tracks) {
        for (final measure in track.measures) {
          for (final voice in measure.voices) {
            for (final beat in voice.beats) {
              for (final note in beat.notes) {
                if (note.bendPoints.isNotEmpty) {
                  foundBend = true;
                  break;
                }
              }
            }
          }
        }
      }
      expect(foundBend, isTrue);
    });

    test('parses guitarpro6 accentuations.gpx correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro6/accentuations.gpx');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
      expect(score.tempo, greaterThan(0));
    });

    test('parses guitarpro6 chords.gpx correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro6/chords.gpx');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.tracks.first.mainStaff.chords.isNotEmpty, isTrue);
    });

    test('batch parses all guitarpro6 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro6');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gpx')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });
  });

  group('Gp7Parser (.gp) Real-World Fixtures', () {
    test('parses guitarpro7 bends.gp correctly with bend points', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro7/bends.gp');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);

      bool foundBend = false;
      for (final track in score.tracks) {
        for (final measure in track.measures) {
          for (final voice in measure.voices) {
            for (final beat in voice.beats) {
              for (final note in beat.notes) {
                if (note.bendPoints.isNotEmpty) {
                  foundBend = true;
                  break;
                }
              }
            }
          }
        }
      }
      expect(foundBend, isTrue);
    });

    test('parses guitarpro7 serenade.gp (multi-measure song) correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro7/serenade.gp');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.length, greaterThan(10));
    });

    test('batch parses all guitarpro7 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro7');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gp')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });
  });

  group('Gp8Parser (.gp) Real-World Fixtures', () {
    test('parses guitarpro8 bank-change.gp correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro8/bank-change.gp');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
    });

    test('parses guitarpro8 beat-tempo-change.gp correctly', () {
      final file = File('alphaTab-develop/packages/alphatab/test-data/guitarpro8/beat-tempo-change.gp');
      if (!file.existsSync()) return;

      final bytes = file.readAsBytesSync();
      final score = GpParser.parse(bytes);

      expect(score.tracks.isNotEmpty, isTrue);
      expect(score.masterBars.isNotEmpty, isTrue);
    });

    test('batch parses all guitarpro8 test files without errors', () {
      final dir = Directory('alphaTab-develop/packages/alphatab/test-data/guitarpro8');
      if (!dir.existsSync()) return;

      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.gp')) {
          final bytes = entity.readAsBytesSync();
          final score = GpParser.parse(bytes);
          expect(score.masterBars.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
          expect(score.tracks.isNotEmpty, isTrue, reason: 'Failed on ${entity.path}');
        }
      }
    });
  });

  group('Format Detection & Defensive Parsing', () {
    test('detects GpFormat.gp7To8 for PK zip header', () {
      final zipHeader = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0, 0]);
      expect(GpParser.detectFormat(zipHeader), equals(GpFormat.gp7To8));
    });

    test('detects GpFormat.gpx for BCFZ header', () {
      final gpxHeader = Uint8List.fromList([0x42, 0x43, 0x46, 0x5A, 0, 0]);
      expect(GpParser.detectFormat(gpxHeader), equals(GpFormat.gpx));
    });

    test('detects GpFormat.gp3To5 for FICHIER GUITAR PRO header', () {
      const v = 'FICHIER GUITAR PRO v5.00';
      final gpHeader = Uint8List.fromList([v.length, ...latin1.encode(v)]);
      expect(GpParser.detectFormat(gpHeader), equals(GpFormat.gp3To5));
    });

    test('throws FormatException on unknown format header', () {
      final badBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      expect(() => GpParser.parse(badBytes), throwsFormatException);
    });

    test('rejects corrupted/empty zip as invalid GP archive', () {
      final corruptZip = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0, 0, 0, 0]);
      expect(() => GpParser.parse(corruptZip), throwsFormatException);
    });
  });

  group('Architecture & Dependency Constraints', () {
    test('enforces zero package:flutter dependencies in pure Dart core', () {
      final pureDirs = ['model', 'parser', 'layout', 'synth']
          .map((d) => Directory('lib/src/$d'))
          .toList();
      final dartFiles = <File>[
        File('lib/nbtab.dart'),
        for (final dir in pureDirs)
          ...dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
      ];

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          content.contains('package:flutter'),
          isFalse,
          reason: 'File ${file.path} contains forbidden import "package:flutter"',
        );
      }
    });
  });
}
