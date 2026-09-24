import 'dart:typed_data';

import '../model/model.dart';
import 'byte_stream_reader.dart';

/// MIDI channel info structure used during legacy GP parsing.
class _MidiChannelInfo {
  final int program;
  final int volume;
  final int balance;
  _MidiChannelInfo({
    required this.program,
    required this.volume,
    required this.balance,
  });
}

/// Legacy binary decoder for Guitar Pro 3, 4, and 5 (.gp3, .gp4, .gp5) formats.
class Gp3To5Parser {
  static const String versionPrefix = 'FICHIER GUITAR PRO ';
  static const int bassClefTuningThreshold = 35; // B1

  final ByteStreamReader reader;
  int versionNumber = 0;
  late Score score;
  TripletFeel globalTripletFeel = TripletFeel.none;
  int barCount = 0;
  int trackCount = 0;
  final List<List<_MidiChannelInfo>> midiChannelInfo = [];

  Gp3To5Parser(Uint8List bytes) : reader = ByteStreamReader(bytes);

  static Score parse(Uint8List bytes) {
    final parser = Gp3To5Parser(bytes);
    return parser.readScore();
  }

  Score readScore() {
    score = Score();
    readVersion();
    readScoreInformation();

    if (versionNumber < 500) {
      globalTripletFeel = reader.readBool() ? TripletFeel.triplet8th : TripletFeel.none;
    }

    if (versionNumber >= 400) {
      readLyrics();
    }

    if (versionNumber >= 510) {
      reader.skip(19); // Master volume, master effect, master EQ
    }

    if (versionNumber >= 500) {
      readPageSetup();
      score.tempoLabel = reader.readStringIntByte();
    }

    score.tempo = reader.readInt32LE();
    if (versionNumber >= 510) {
      reader.readBool(); // Hide tempo
    }

    reader.readInt32LE(); // Key signature
    if (versionNumber >= 400) {
      reader.readUint8(); // Octave
    }

    readPlaybackInfos();

    if (versionNumber >= 500) {
      // 19 repetition targets / directions
      for (int i = 0; i < 19; i++) {
        reader.readInt16LE();
      }
      reader.skip(4); // Unknown
    }

    barCount = reader.readInt32LE();
    trackCount = reader.readInt32LE();

    if (barCount < 0 || barCount > 5000) {
      throw FormatException('Invalid bar count: $barCount');
    }
    if (trackCount < 0 || trackCount > 128) {
      throw FormatException('Invalid track count: $trackCount');
    }

    readMasterBars();
    readTracks();
    readBars();

    return score;
  }

  void readVersion() {
    final versionStr = reader.readStringByteLength(30);
    if (!versionStr.startsWith(versionPrefix)) {
      throw FormatException('Unsupported Guitar Pro format: "$versionStr"');
    }

    final verPart = versionStr.substring(versionPrefix.length);
    final dot = verPart.indexOf('.');
    if (dot == -1) {
      throw FormatException('Cannot determine version number from: "$verPart"');
    }

    // e.g. "v3.00" -> major 3, minor 0 -> 300
    final majorStr = verPart.substring(0, dot).replaceAll(RegExp(r'[^0-9]'), '');
    final minorStr = verPart.substring(dot + 1).replaceAll(RegExp(r'[^0-9]'), '');
    final major = int.tryParse(majorStr) ?? 3;
    final minor = int.tryParse(minorStr) ?? 0;
    versionNumber = 100 * major + minor;
  }

  void readScoreInformation() {
    score.title = reader.readStringIntUnused();
    score.subTitle = reader.readStringIntUnused();
    score.artist = reader.readStringIntUnused();
    score.album = reader.readStringIntUnused();
    score.words = reader.readStringIntUnused();
    score.music = versionNumber >= 500 ? reader.readStringIntUnused() : score.words;
    score.copyright = reader.readStringIntUnused();
    score.tab = reader.readStringIntUnused();
    score.instructions = reader.readStringIntUnused();

    final noticeLines = reader.readInt32LE();
    if (noticeLines > 0 && noticeLines < 500) {
      final buffer = StringBuffer();
      for (int i = 0; i < noticeLines; i++) {
        if (i > 0) buffer.writeln();
        buffer.write(reader.readStringIntUnused());
      }
      score.notices = buffer.toString();
    }
  }

  void readLyrics() {
    reader.readInt32LE(); // lyricsTrack
    for (int i = 0; i < 5; i++) {
      reader.readInt32LE(); // startBar
      reader.readStringInt(); // text
    }
  }

  void readPageSetup() {
    reader.skip(28); // Page dimensions and paddings
    reader.readInt16LE(); // Flags
    for (int i = 0; i < 9; i++) {
      reader.readStringIntByte(); // Header/footer lines
    }
    reader.readStringIntByte(); // Page number format
  }

  void readPlaybackInfos() {
    midiChannelInfo.clear();
    for (int port = 0; port < 4; port++) {
      final portInfo = <_MidiChannelInfo>[];
      for (int channel = 0; channel < 16; channel++) {
        final program = reader.readInt32LE();
        final volume = reader.readUint8();
        final balance = reader.readUint8();
        reader.skip(4); // chorus, reverb, phase, tremolo
        reader.skip(2); // backward compat blanks
        portInfo.add(_MidiChannelInfo(program: program, volume: volume, balance: balance));
      }
      midiChannelInfo.add(portInfo);
    }
  }

  void readMasterBars() {
    MasterBar? prev;
    for (int i = 0; i < barCount; i++) {
      final mb = MasterBar(score: score, index: i);
      final flags = reader.readUint8();

      if ((flags & 0x01) != 0) {
        mb.timeSignatureNumerator = reader.readUint8();
      } else if (prev != null) {
        mb.timeSignatureNumerator = prev.timeSignatureNumerator;
      }

      if ((flags & 0x02) != 0) {
        mb.timeSignatureDenominator = reader.readUint8();
      } else if (prev != null) {
        mb.timeSignatureDenominator = prev.timeSignatureDenominator;
      }

      mb.isRepeatStart = (flags & 0x04) != 0;
      if ((flags & 0x08) != 0) {
        mb.repeatCount = reader.readUint8() + (versionNumber >= 500 ? 0 : 1);
      }

      if ((flags & 0x10) != 0 && versionNumber < 500) {
        final mask = reader.readUint8();
        mb.alternateEndings = mask;
      }

      if ((flags & 0x20) != 0) {
        mb.marker = reader.readStringIntByte();
        mb.markerColor = reader.readColor(false);
      }

      if ((flags & 0x40) != 0) {
        mb.keySignature = reader.readInt8();
        mb.keySignatureType = reader.readUint8();
      } else if (prev != null) {
        mb.keySignature = prev.keySignature;
        mb.keySignatureType = prev.keySignatureType;
      }

      if (versionNumber >= 500 && (flags & 0x03) != 0) {
        reader.skip(4); // Beam groups
      }

      if (versionNumber >= 500) {
        mb.alternateEndings = reader.readUint8();
      }

      if (versionNumber >= 500) {
        final feel = reader.readUint8();
        if (feel == 1) {
          mb.tripletFeel = TripletFeel.triplet8th;
        } else if (feel == 2) {
          mb.tripletFeel = TripletFeel.triplet16th;
        }
        reader.readUint8(); // Unknown
      } else {
        mb.tripletFeel = globalTripletFeel;
      }

      mb.isDoubleBar = (flags & 0x80) != 0;
      score.addMasterBar(mb);
      prev = mb;
    }
  }

  void readTracks() {
    for (int i = 0; i < trackCount; i++) {
      final track = Track(score: score, index: i);
      final staff = Staff(track: track, index: 0);
      track.addStaff(staff);

      final flags = reader.readUint8();
      track.name = reader.readStringByteLength(40);
      staff.isPercussion = (flags & 0x01) != 0;

      if (versionNumber >= 500) {
        track.isVisibleOnMultiTrack = (flags & 0x08) != 0;
      }

      final stringCount = reader.readInt32LE();
      final tuning = <int>[];
      for (int s = 0; s < 7; s++) {
        final stringTuning = reader.readInt32LE();
        if (s < stringCount) {
          tuning.add(stringTuning);
        }
      }
      staff.stringTuning = Tuning(tuning);

      final port = (reader.readInt32LE() - 1).clamp(0, 3);
      final channel = (reader.readInt32LE() - 1).clamp(0, 15);
      final effectChannel = (reader.readInt32LE() - 1).clamp(0, 15);
      reader.skip(4); // Fret count

      final chanInfo = midiChannelInfo[port][channel];
      track.playbackInfo = PlaybackInformation(
        program: chanInfo.program,
        volume: chanInfo.volume,
        balance: chanInfo.balance,
        port: port,
        primaryChannel: channel,
        secondaryChannel: effectChannel,
        isSolo: (flags & 0x10) != 0,
        isMute: (flags & 0x20) != 0,
      );

      staff.capo = reader.readInt32LE();
      track.color = reader.readColor(false);

      if (versionNumber >= 500) {
        final staffFlags = reader.readUint8();
        staff.showTablature = (staffFlags & 0x01) != 0;
        staff.showStandardNotation = (staffFlags & 0x02) != 0;

        reader.readUint8(); // Auto let ring / brush
        reader.readUint8(); // RSE accentuation
        track.playbackInfo.bank = reader.readUint8();
        reader.readUint8(); // RSE human playing

        final clefMode = reader.readInt32LE();
        final lowestPitch = tuning.isNotEmpty ? tuning.last : 60;
        if (clefMode == 12 || lowestPitch < bassClefTuningThreshold) {
          staff.clef = Clef.f4;
        } else {
          staff.clef = Clef.g2;
        }

        reader.readInt32LE(); // Unknown
        reader.readInt32LE(); // Unknown
        reader.skip(10); // Unknown
        reader.readUint8(); // Unknown
        reader.readUint8(); // Unknown

        reader.skip(16); // RSE Bank

        if (versionNumber >= 510) {
          reader.skip(4); // EQ
          reader.readStringIntByte(); // Effect name
          reader.readStringIntByte(); // Effect category
        }
      } else {
        final lowestPitch = tuning.isNotEmpty ? tuning.last : 60;
        staff.clef = lowestPitch < bassClefTuningThreshold ? Clef.f4 : Clef.g2;
      }

      score.addTrack(track);
    }
  }

  void readBars() {
    for (int m = 0; m < barCount; m++) {
      final masterBar = score.masterBars[m];
      for (int t = 0; t < trackCount; t++) {
        final track = score.tracks[t];
        try {
          readBar(track, masterBar);
        } catch (_) {
          // ponytail: defensive salvage on corrupted individual bar
          _createFallbackBar(track, masterBar);
        }
      }
    }
  }

  void _createFallbackBar(Track track, MasterBar masterBar) {
    final bar = Measure(
      staff: track.mainStaff,
      clef: track.mainStaff.clef,
      keySignature: masterBar.keySignature,
      keySignatureType: masterBar.keySignatureType,
      masterBar: masterBar,
    );
    final voice = Voice(measure: bar);
    voice.addBeat(Beat(voice: voice, isEmpty: true));
    bar.addVoice(voice);
    track.mainStaff.addMeasure(bar);
  }

  void readBar(Track track, MasterBar masterBar) {
    final bar = Measure(
      staff: track.mainStaff,
      clef: track.mainStaff.clef,
      keySignature: masterBar.keySignature,
      keySignatureType: masterBar.keySignatureType,
      masterBar: masterBar,
    );
    track.mainStaff.addMeasure(bar);

    int voiceCount = 1;
    if (versionNumber >= 500) {
      reader.readUint8(); // Voice separator
      voiceCount = 2;
    }

    for (int v = 0; v < voiceCount; v++) {
      readVoice(track, bar);
    }
  }

  void readVoice(Track track, Measure bar) {
    final beatCount = reader.readInt32LE();
    if (beatCount <= 0) {
      if (bar.voices.isEmpty) {
        final emptyVoice = Voice(measure: bar);
        emptyVoice.addBeat(Beat(voice: emptyVoice, isEmpty: true));
        bar.addVoice(emptyVoice);
      }
      return;
    }

    if (beatCount > 256) {
      throw FormatException('Anomalous beat count: $beatCount');
    }

    // GP5 empty 2nd voice optimization
    if (beatCount == 1 && bar.voices.isNotEmpty && _trySkipEmptyVoice()) {
      return;
    }

    final voice = Voice(measure: bar);
    bar.addVoice(voice);

    for (int b = 0; b < beatCount; b++) {
      readBeat(track, bar, voice);
    }
  }

  bool _trySkipEmptyVoice() {
    final startPos = reader.position;
    final flags = reader.readUint8();
    bool isEmpty = false;
    if ((flags & 0x40) != 0) {
      final type = reader.readUint8();
      isEmpty = (type & 0x02) == 0;
    }

    if (!isEmpty) {
      reader.position = startPos;
      return false;
    }

    // Skip remainder of empty beat
    reader.skip(2); // duration + stringFlags
    if (versionNumber >= 500) {
      reader.skip(2); // flags2
    }
    return true;
  }

  void readBeat(Track track, Measure bar, Voice voice) {
    final beat = Beat(voice: voice);
    final flags = reader.readUint8();

    if ((flags & 0x01) != 0) {
      beat.dots = 1;
    }
    if ((flags & 0x40) != 0) {
      final type = reader.readUint8();
      beat.isEmpty = (type & 0x02) == 0;
    }

    voice.addBeat(beat);

    final durByte = reader.readInt8();
    beat.duration = _mapDuration(durByte);

    if ((flags & 0x20) != 0) {
      final tuplet = reader.readInt32LE();
      beat.tupletNumerator = tuplet;
      beat.tupletDenominator = _mapTupletDenominator(tuplet);
    }

    if ((flags & 0x02) != 0) {
      readChord(bar, beat);
    }

    if ((flags & 0x04) != 0) {
      beat.text = reader.readStringIntUnused();
    }

    HarmonicType allHarmonics = HarmonicType.none;
    if ((flags & 0x08) != 0) {
      allHarmonics = readBeatEffects(beat);
    }

    if ((flags & 0x10) != 0) {
      readMixTableChange(beat);
    }

    final stringFlags = reader.readUint8();
    final tuningLen = bar.staff?.tuning.length ?? 6;
    for (int i = 6; i >= 0; i--) {
      if ((stringFlags & (1 << i)) != 0 && (6 - i) < tuningLen) {
        final note = readNote(track, bar, voice, beat, 6 - i);
        if (allHarmonics != HarmonicType.none) {
          note.harmonicType = allHarmonics;
          note.harmonicValue = _deltaFretToHarmonicValue(note.fret);
        }
      }
    }

    if (versionNumber >= 500) {
      final flags2 = reader.readUint16LE();
      if ((flags2 & 0x800) != 0) {
        reader.readUint8(); // Break secondary beams
      }
    }
  }

  void readChord(Measure bar, Beat beat) {
    final chord = Chord();
    final tuningLen = bar.staff?.tuning.length ?? 6;

    if (versionNumber >= 500) {
      reader.skip(17);
      chord.name = reader.readStringByteLength(21);
      reader.skip(4);
      chord.firstFret = reader.readInt32LE();
      for (int i = 0; i < 7; i++) {
        final fret = reader.readInt32LE();
        if (i < tuningLen) chord.strings.add(fret);
      }
      final barres = reader.readUint8();
      for (int i = 0; i < 5; i++) {
        final f = reader.readUint8();
        if (i < barres) chord.barreFrets.add(f);
      }
      reader.skip(26);
    } else {
      final hasHeader = reader.readUint8() != 0;
      if (hasHeader) {
        if (versionNumber >= 400) {
          reader.skip(16);
          chord.name = reader.readStringByteLength(21);
          reader.skip(4);
          chord.firstFret = reader.readInt32LE();
          for (int i = 0; i < 7; i++) {
            final fret = reader.readInt32LE();
            if (i < tuningLen) chord.strings.add(fret);
          }
          final barres = reader.readUint8();
          for (int i = 0; i < 5; i++) {
            final f = reader.readUint8();
            if (i < barres) chord.barreFrets.add(f);
          }
          reader.skip(26);
        } else {
          reader.skip(25);
          chord.name = reader.readStringByteLength(34);
          chord.firstFret = reader.readInt32LE();
          for (int i = 0; i < 6; i++) {
            final fret = reader.readInt32LE();
            if (i < tuningLen) chord.strings.add(fret);
          }
          reader.skip(36);
        }
      } else {
        chord.name = reader.readStringIntByte();
        chord.firstFret = reader.readInt32LE();
        if (chord.firstFret > 0) {
          final count = versionNumber >= 406 ? 7 : 6;
          for (int i = 0; i < count; i++) {
            final fret = reader.readInt32LE();
            if (i < tuningLen) chord.strings.add(fret);
          }
        }
      }
    }
    beat.chord = chord;
  }

  HarmonicType readBeatEffects(Beat beat) {
    final flags = reader.readUint8();
    int flags2 = 0;
    if (versionNumber >= 400) {
      flags2 = reader.readUint8();
    }

    if ((flags & 0x10) != 0) {
      beat.fade = FadeType.fadeIn;
    }
    if ((versionNumber < 400 && (flags & 0x01) != 0) || (flags & 0x02) != 0) {
      beat.vibrato = VibratoType.slight;
    }
    if ((flags & 0x20) != 0) {
      final slapPop = reader.readInt8();
      if (slapPop == 1) beat.tap = true;
      if (slapPop == 2) beat.slap = true;
      if (slapPop == 3) beat.pop = true;
      if (versionNumber < 400) reader.skip(4);
    }
    if ((flags2 & 0x04) != 0) {
      readTremoloBar(beat);
    }
    if ((flags & 0x40) != 0) {
      int strokeUp = 0;
      int strokeDown = 0;
      if (versionNumber < 500) {
        strokeDown = reader.readUint8();
        strokeUp = reader.readUint8();
      } else {
        strokeUp = reader.readUint8();
        strokeDown = reader.readUint8();
      }
      if (strokeUp > 0) {
        beat.brushType = BrushType.brushUp;
        beat.brushDuration = strokeUp * 30;
      } else if (strokeDown > 0) {
        beat.brushType = BrushType.brushDown;
        beat.brushDuration = strokeDown * 30;
      }
    }
    if ((flags2 & 0x02) != 0) {
      final stroke = reader.readInt8();
      if (stroke == 1) beat.pickStroke = PickStroke.up;
      if (stroke == 2) beat.pickStroke = PickStroke.down;
    }

    if (versionNumber < 400) {
      if ((flags & 0x04) != 0) return HarmonicType.natural;
      if ((flags & 0x08) != 0) return HarmonicType.artificial;
    }
    return HarmonicType.none;
  }

  void readTremoloBar(Beat beat) {
    reader.readUint8(); // Type
    reader.readInt32LE(); // Value
    final count = reader.readInt32LE();
    if (count > 0 && count < 100) {
      for (int i = 0; i < count; i++) {
        final offset = reader.readInt32LE();
        final value = (reader.readInt32LE() / 25).round();
        final vibrato = reader.readBool();
        beat.addWhammyBarPoint(BendPoint(offset: offset, value: value, vibrato: vibrato));
      }
    }
  }

  void readMixTableChange(Beat beat) {
    final instrument = reader.readInt8();
    if (versionNumber >= 500) {
      reader.skip(16); // RSE Bank
    }
    final volume = reader.readInt8();
    final balance = reader.readInt8();
    final chorus = reader.readInt8();
    final reverb = reader.readInt8();
    final phaser = reader.readInt8();
    final tremolo = reader.readInt8();

    String tempoName = '';
    if (versionNumber >= 500) {
      tempoName = reader.readStringIntByte();
    }
    final tempo = reader.readInt32LE();

    if (volume >= 0) reader.readUint8();
    if (balance >= 0) reader.readUint8();
    if (chorus >= 0) reader.readUint8();
    if (reverb >= 0) reader.readUint8();
    if (phaser >= 0) reader.readUint8();
    if (tremolo >= 0) reader.readUint8();
    if (tempo >= 0) {
      reader.readInt8(); // Tempo duration
      if (versionNumber >= 510) reader.readUint8(); // Hide tempo
    }

    if (versionNumber >= 400) {
      reader.readUint8(); // Mix table flags
    }
    if (versionNumber >= 500) {
      reader.readInt8(); // Wah type
    }
    if (versionNumber >= 510) {
      reader.readStringIntByte();
      reader.readStringIntByte();
    }

    if (tempo >= 0) {
      beat.automations.add(Automation(
        type: AutomationType.tempo,
        value: tempo.toDouble(),
        text: tempoName,
      ));
    }
    if (volume >= 0) {
      beat.automations.add(Automation(
        type: AutomationType.volume,
        value: volume.toDouble(),
      ));
    }
    if (balance >= 0) {
      beat.automations.add(Automation(
        type: AutomationType.balance,
        value: balance.toDouble(),
      ));
    }
    if (instrument >= 0) {
      beat.automations.add(Automation(
        type: AutomationType.instrument,
        value: instrument.toDouble(),
      ));
    }
  }

  Note readNote(Track track, Measure bar, Voice voice, Beat beat, int stringIndex) {
    final note = Note();
    final tuningLen = bar.staff?.tuning.length ?? 6;
    note.string = tuningLen - stringIndex;

    final flags = reader.readUint8();
    if ((flags & 0x02) != 0) {
      note.accentuated = AccentuationType.heavy;
    } else if ((flags & 0x40) != 0) {
      note.accentuated = AccentuationType.normal;
    }
    note.isGhost = (flags & 0x04) != 0;

    if ((flags & 0x20) != 0) {
      final noteType = reader.readUint8();
      if (noteType == 3) note.isDead = true;
      if (noteType == 2) note.isTieDestination = true;
    }

    if ((flags & 0x01) != 0 && versionNumber < 500) {
      reader.readUint8(); // Duration
      reader.readUint8(); // Tuplet
    }

    if ((flags & 0x10) != 0) {
      note.dynamics = _toDynamicValue(reader.readInt8());
      beat.dynamics = note.dynamics;
    }

    if ((flags & 0x20) != 0) {
      note.fret = reader.readInt8();
    }

    if ((flags & 0x80) != 0) {
      note.leftHandFinger = reader.readInt8();
      note.rightHandFinger = reader.readInt8();
    }

    if (versionNumber >= 500) {
      if ((flags & 0x01) != 0) {
        note.durationPercent = reader.readFloat64BE();
      }
      reader.readUint8(); // Flags 2 (accidental swap)
    }

    beat.addNote(note);

    if ((flags & 0x08) != 0) {
      readNoteEffects(voice, beat, note);
    }

    return note;
  }

  void readNoteEffects(Voice voice, Beat beat, Note note) {
    final flags = reader.readUint8();
    int flags2 = 0;
    if (versionNumber >= 400) {
      flags2 = reader.readUint8();
    }

    if ((flags & 0x01) != 0) {
      readBend(note);
    }
    if ((flags & 0x10) != 0) {
      readGrace(voice, note);
    }
    if ((flags2 & 0x04) != 0) {
      final marks = reader.readUint8();
      beat.tremoloPicking = TremoloPickingEffect(marks: marks);
    }
    if ((flags2 & 0x08) != 0) {
      readSlide(note);
    } else if (versionNumber < 400 && (flags & 0x04) != 0) {
      note.slideOutType = SlideOutType.shift;
    }
    if ((flags2 & 0x10) != 0) {
      readHarmonic(note);
    }
    if ((flags2 & 0x20) != 0) {
      note.trillValue = reader.readUint8();
      final speed = reader.readUint8();
      if (speed == 1) note.trillSpeed = DurationValue.sixteenth;
      if (speed == 2) note.trillSpeed = DurationValue.thirtySecond;
      if (speed == 3) note.trillSpeed = DurationValue.sixtyFourth;
    }

    note.isLetRing = (flags & 0x08) != 0;
    note.isHammerPullOrigin = (flags & 0x02) != 0;
    if ((flags2 & 0x40) != 0) {
      note.vibrato = VibratoType.slight;
    }
    note.isPalmMute = (flags2 & 0x02) != 0;
    note.isStaccato = (flags2 & 0x01) != 0;
  }

  void readBend(Note note) {
    reader.readUint8(); // Type
    reader.readInt32LE(); // Value
    final count = reader.readInt32LE();
    if (count > 0 && count < 100) {
      for (int i = 0; i < count; i++) {
        final offset = reader.readInt32LE();
        final value = (reader.readInt32LE() / 25).round();
        final vibrato = reader.readBool();
        note.addBendPoint(BendPoint(offset: offset, value: value, vibrato: vibrato));
      }
    }
  }

  void readGrace(Voice voice, Note note) {
    final fret = reader.readInt8();
    final dyn = _toDynamicValue(reader.readInt8());
    final trans = reader.readInt8();
    reader.skip(1); // Duration

    final graceBeat = Beat(duration: DurationValue.thirtySecond, dynamics: dyn);
    final graceNote = Note(
      string: note.string,
      fret: fret,
      dynamics: dyn,
    );

    if (trans == 1) {
      graceNote.slideOutType = SlideOutType.legato;
    } else if (trans == 3) {
      graceNote.isHammerPullOrigin = true;
    }

    if (versionNumber < 500) {
      graceBeat.graceType = GraceType.beforeBeat;
    } else {
      final flags = reader.readUint8();
      graceNote.isDead = (flags & 0x01) != 0;
      graceBeat.graceType = (flags & 0x02) != 0 ? GraceType.onBeat : GraceType.beforeBeat;
    }

    graceBeat.addNote(graceNote);
    voice.addGraceBeat(graceBeat);
  }

  void readSlide(Note note) {
    if (versionNumber >= 500) {
      final type = reader.readInt8();
      if ((type & 1) != 0) note.slideOutType = SlideOutType.shift;
      if ((type & 2) != 0) note.slideOutType = SlideOutType.legato;
      if ((type & 4) != 0) note.slideOutType = SlideOutType.outDown;
      if ((type & 8) != 0) note.slideOutType = SlideOutType.outUp;
      if ((type & 16) != 0) note.slideInType = SlideInType.intoFromBelow;
      if ((type & 32) != 0) note.slideInType = SlideInType.intoFromAbove;
    } else {
      final type = reader.readInt8();
      switch (type) {
        case 1:
          note.slideOutType = SlideOutType.shift;
          break;
        case 2:
          note.slideOutType = SlideOutType.legato;
          break;
        case 3:
          note.slideOutType = SlideOutType.outDown;
          break;
        case 4:
          note.slideOutType = SlideOutType.outUp;
          break;
        case -1:
          note.slideInType = SlideInType.intoFromBelow;
          break;
        case -2:
          note.slideInType = SlideInType.intoFromAbove;
          break;
      }
    }
  }

  void readHarmonic(Note note) {
    final type = reader.readUint8();
    if (versionNumber >= 500) {
      switch (type) {
        case 1:
          note.harmonicType = HarmonicType.natural;
          note.harmonicValue = _deltaFretToHarmonicValue(note.fret);
          break;
        case 2:
          reader.readUint8(); // Harmonic tone
          reader.readUint8(); // Harmonic key
          reader.readUint8(); // Harmonic octave offset
          note.harmonicType = HarmonicType.artificial;
          note.harmonicValue = 12.0;
          break;
        case 3:
          note.harmonicType = HarmonicType.tap;
          final f = reader.readUint8();
          note.harmonicValue = _deltaFretToHarmonicValue(f);
          break;
        case 4:
          note.harmonicType = HarmonicType.pinch;
          note.harmonicValue = 12.0;
          break;
        case 5:
          note.harmonicType = HarmonicType.semi;
          note.harmonicValue = 12.0;
          break;
      }
    } else if (versionNumber >= 400) {
      switch (type) {
        case 1:
          note.harmonicType = HarmonicType.natural;
          note.harmonicValue = _deltaFretToHarmonicValue(note.fret);
          break;
        case 3:
          note.harmonicType = HarmonicType.tap;
          note.harmonicValue = 12.0;
          break;
        case 4:
          note.harmonicType = HarmonicType.pinch;
          note.harmonicValue = 12.0;
          break;
        case 5:
          note.harmonicType = HarmonicType.semi;
          note.harmonicValue = 12.0;
          break;
        case 15:
          note.harmonicType = HarmonicType.artificial;
          note.harmonicValue = 5.0;
          break;
        case 17:
          note.harmonicType = HarmonicType.artificial;
          note.harmonicValue = 7.0;
          break;
        case 22:
          note.harmonicType = HarmonicType.artificial;
          note.harmonicValue = 12.0;
          break;
      }
    }
  }

  static DurationValue _mapDuration(int durByte) {
    switch (durByte) {
      case -2:
        return DurationValue.whole;
      case -1:
        return DurationValue.half;
      case 0:
        return DurationValue.quarter;
      case 1:
        return DurationValue.eighth;
      case 2:
        return DurationValue.sixteenth;
      case 3:
        return DurationValue.thirtySecond;
      case 4:
        return DurationValue.sixtyFourth;
      default:
        return DurationValue.quarter;
    }
  }

  static int _mapTupletDenominator(int num) {
    switch (num) {
      case 1:
        return 1;
      case 3:
        return 2;
      case 5:
      case 6:
      case 7:
        return 4;
      case 9:
      case 10:
      case 11:
      case 12:
      case 13:
        return 8;
      default:
        return 1;
    }
  }

  static DynamicValue _toDynamicValue(int val) {
    switch (val) {
      case 1:
        return DynamicValue.ppp;
      case 2:
        return DynamicValue.pp;
      case 3:
        return DynamicValue.p;
      case 4:
        return DynamicValue.mp;
      case 5:
        return DynamicValue.mf;
      case 6:
        return DynamicValue.f;
      case 7:
        return DynamicValue.ff;
      case 8:
        return DynamicValue.fff;
      default:
        return DynamicValue.f;
    }
  }

  static double _deltaFretToHarmonicValue(int delta) {
    switch (delta) {
      case 2:
        return 2.4;
      case 3:
        return 3.2;
      case 4:
      case 5:
      case 7:
      case 9:
      case 12:
      case 16:
      case 17:
      case 19:
      case 24:
        return delta.toDouble();
      case 8:
        return 8.2;
      case 10:
        return 9.6;
      case 14:
      case 15:
        return 14.7;
      case 21:
      case 22:
        return 21.7;
      default:
        return 12.0;
    }
  }
}
