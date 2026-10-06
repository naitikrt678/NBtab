import 'package:xml/xml.dart';

import '../model/beat.dart';
import '../model/enums.dart';
import '../model/measure.dart';
import '../model/note.dart';
import '../model/score.dart';
import '../model/track.dart';
import '../model/voice.dart';

/// Represents a rhythm definition within a score.gpif document.
class GpifRhythm {
  final String id;
  DurationValue value;
  int dots;
  int tupletNumerator;
  int tupletDenominator;

  GpifRhythm({
    this.id = '',
    this.value = DurationValue.quarter,
    this.dots = 0,
    this.tupletNumerator = 1,
    this.tupletDenominator = 1,
  });
}

/// Pure Dart XML parser for modern Guitar Pro XML (`score.gpif`) schemas.
class GpifParser {
  static const String invalidId = '-1';

  /// Parses a `score.gpif` XML string into a pure Dart [Score] hierarchy.
  static Score parse(String xmlContent) {
    final parser = GpifParser._();
    return parser._parseXml(xmlContent);
  }

  GpifParser._();

  final List<String> _tracksMapping = [];
  final Map<String, Track> _tracksById = {};
  final List<MasterBar> _masterBars = [];
  final List<List<String>> _barsOfMasterBar = [];
  final Map<String, Bar> _barsById = {};
  final Map<String, List<String>> _voicesOfBar = {};
  final Map<String, Voice> _voiceById = {};
  final Map<String, List<String>> _beatsOfVoice = {};
  final Map<String, Beat> _beatById = {};
  final Map<String, String> _rhythmOfBeat = {};
  final Map<String, GpifRhythm> _rhythmById = {};
  final Map<String, List<String>> _notesOfBeat = {};
  final Map<String, Note> _noteById = {};
  final Set<String> _tappedNotes = {};
  final Map<int, List<Automation>> _masterTrackAutomations = {};
  final Set<MasterBar> _doubleBars = {};
  bool _hasAnacrusis = false;

  Score _parseXml(String xml) {
    final XmlDocument dom;
    try {
      dom = XmlDocument.parse(xml);
    } catch (e) {
      throw FormatException('Could not parse score.gpif XML: $e');
    }

    final root = dom.rootElement;
    if (root.name.local != 'GPIF') {
      throw const FormatException('Root XML element was not <GPIF>');
    }

    final score = Score();

    for (final child in root.childElements) {
      switch (child.name.local) {
        case 'Score':
          _parseScoreNode(score, child);
          break;
        case 'MasterTrack':
          _parseMasterTrackNode(score, child);
          break;
        case 'Tracks':
          _parseTracksNode(child);
          break;
        case 'MasterBars':
          _parseMasterBarsNode(child);
          break;
        case 'Bars':
          _parseBarsNode(child);
          break;
        case 'Voices':
          _parseVoicesNode(child);
          break;
        case 'Beats':
          _parseBeatsNode(child);
          break;
        case 'Notes':
          _parseNotesNode(child);
          break;
        case 'Rhythms':
          _parseRhythmsNode(child);
          break;
      }
    }

    _buildModel(score);
    return score;
  }

  void _parseScoreNode(Score score, XmlElement element) {
    for (final child in element.childElements) {
      final text = child.innerText.trim();
      switch (child.name.local) {
        case 'Title':
          score.title = text;
          break;
        case 'SubTitle':
          score.subTitle = text;
          break;
        case 'Artist':
          score.artist = text;
          break;
        case 'Album':
          score.album = text;
          break;
        case 'Words':
          score.words = text;
          break;
        case 'Music':
          score.music = text;
          break;
        case 'WordsAndMusic':
          if (text.isNotEmpty) {
            if (score.words.isEmpty) score.words = text;
            if (score.music.isEmpty) score.music = text;
          }
          break;
        case 'Copyright':
          score.copyright = text;
          break;
        case 'Tabber':
          score.tab = text;
          break;
        case 'Instructions':
          score.instructions = text;
          break;
        case 'Notices':
          score.notices = text;
          break;
      }
    }
  }

  void _parseMasterTrackNode(Score score, XmlElement element) {
    for (final child in element.childElements) {
      switch (child.name.local) {
        case 'Tracks':
          _tracksMapping.addAll(_splitSafe(child.innerText));
          break;
        case 'Anacrusis':
          _hasAnacrusis = true;
          break;
        case 'Automations':
          _parseAutomations(score, child);
          break;
      }
    }
  }

  void _parseAutomations(Score score, XmlElement element) {
    for (final autoNode in element.childElements) {
      if (autoNode.name.local != 'Automation') continue;

      String type = '';
      bool isLinear = false;
      int barIndex = 0;
      double ratioPosition = 0.0;
      double numberValue = 120.0;
      String text = '';

      for (final prop in autoNode.childElements) {
        switch (prop.name.local) {
          case 'Type':
            type = prop.innerText.trim();
            break;
          case 'Linear':
            isLinear = prop.innerText.trim().toLowerCase() == 'true';
            break;
          case 'Bar':
            barIndex = _parseIntSafe(prop.innerText, 0);
            break;
          case 'Position':
            ratioPosition = _parseDoubleSafe(prop.innerText, 0.0);
            break;
          case 'Value':
            final parts = _splitSafe(prop.innerText);
            if (parts.isNotEmpty) {
              numberValue = _parseDoubleSafe(parts[0], 120.0);
            }
            break;
          case 'Text':
            text = prop.innerText.trim();
            break;
        }
      }

      if (type == 'Tempo') {
        final automation = Automation(
          type: AutomationType.tempo,
          value: numberValue,
          isLinear: isLinear,
          text: text,
          ratioPosition: ratioPosition,
        );

        if (barIndex == 0 && ratioPosition == 0.0) {
          score.tempo = numberValue.round();
        }

        _masterTrackAutomations.putIfAbsent(barIndex, () => []).add(automation);
      }
    }
  }

  void _parseTracksNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Track') {
        _parseTrackNode(child);
      }
    }
  }

  void _parseTrackNode(XmlElement element) {
    final trackId = element.getAttribute('id') ?? '';
    final track = Track();
    track.ensureStaveCount(1);

    for (final child in element.childElements) {
      switch (child.name.local) {
        case 'Name':
          track.name = child.innerText.trim();
          break;
        case 'Color':
          final rgb = _splitSafe(child.innerText);
          if (rgb.length >= 3) {
            final r = _parseIntSafe(rgb[0], 0);
            final g = _parseIntSafe(rgb[1], 0);
            final b = _parseIntSafe(rgb[2], 0);
            track.color = 0xFF000000 | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);
          }
          break;
        case 'PlaybackState':
          final state = child.innerText.trim();
          track.playbackInfo.isSolo = state == 'Solo';
          track.playbackInfo.isMute = state == 'Mute';
          break;
        case 'GeneralMidi':
        case 'MidiConnection':
        case 'MIDISettings':
          _parseGeneralMidi(track, child);
          break;
        case 'Properties':
          _parseTrackProperties(track, child);
          break;
        case 'Staves':
          _parseStaves(track, child);
          break;
      }
    }

    _tracksById[trackId] = track;
  }

  void _parseGeneralMidi(Track track, XmlElement node) {
    if (node.getAttribute('table') == 'Percussion') {
      for (final staff in track.staves) {
        staff.isPercussion = true;
      }
    }

    for (final child in node.childElements) {
      switch (child.name.local) {
        case 'Program':
          track.playbackInfo.program = _parseIntSafe(child.innerText, 25);
          break;
        case 'Port':
          track.playbackInfo.port = _parseIntSafe(child.innerText, 0);
          break;
        case 'PrimaryChannel':
          track.playbackInfo.primaryChannel = _parseIntSafe(child.innerText, 0);
          break;
        case 'SecondaryChannel':
          track.playbackInfo.secondaryChannel = _parseIntSafe(child.innerText, 1);
          break;
      }
    }
  }

  void _parseTrackProperties(Track track, XmlElement node) {
    for (final prop in node.childElements) {
      if (prop.name.local != 'Property') continue;
      final name = prop.getAttribute('name');
      switch (name) {
        case 'Tuning':
          final pitchesNode = prop.findElements('Pitches').firstOrNull;
          if (pitchesNode != null) {
            final tuningList = _parseTuningPitches(pitchesNode.innerText);
            for (final staff in track.staves) {
              staff.stringTuning = Tuning(tuningList);
            }
          }
          break;
        case 'CapoFret':
          final fretNode = prop.findElements('Fret').firstOrNull;
          if (fretNode != null) {
            final capo = _parseIntSafe(fretNode.innerText, 0);
            for (final staff in track.staves) {
              staff.capo = capo;
            }
          }
          break;
        case 'DiagramCollection':
        case 'ChordCollection':
          _parseDiagramCollection(track.mainStaff, prop);
          break;
      }
    }
  }

  void _parseStaves(Track track, XmlElement node) {
    int staffIndex = 0;
    for (final staffNode in node.childElements) {
      if (staffNode.name.local != 'Staff') continue;
      track.ensureStaveCount(staffIndex + 1);
      final staff = track.staves[staffIndex];

      final props = staffNode.findElements('Properties').firstOrNull;
      if (props != null) {
        for (final prop in props.childElements) {
          if (prop.name.local != 'Property') continue;
          final name = prop.getAttribute('name');
          switch (name) {
            case 'Tuning':
              final pitchesNode = prop.findElements('Pitches').firstOrNull;
              if (pitchesNode != null) {
                staff.stringTuning = Tuning(_parseTuningPitches(pitchesNode.innerText));
              }
              break;
            case 'CapoFret':
              final fretNode = prop.findElements('Fret').firstOrNull;
              if (fretNode != null) {
                staff.capo = _parseIntSafe(fretNode.innerText, 0);
              }
              break;
            case 'DiagramCollection':
            case 'ChordCollection':
              _parseDiagramCollection(staff, prop);
              break;
          }
        }
      }
      staffIndex++;
    }
  }

  List<int> _parseTuningPitches(String pitchesText) {
    final parts = _splitSafe(pitchesText);
    return parts.map((p) => _parseIntSafe(p, 0)).toList();
  }

  void _parseDiagramCollection(Staff staff, XmlElement node) {
    final items = node.findElements('Items').firstOrNull;
    if (items == null) return;

    for (final item in items.childElements) {
      if (item.name.local != 'Item') continue;
      final chordId = item.getAttribute('id') ?? '';
      final chordName = item.getAttribute('name') ?? '';
      final diagram = item.findElements('Diagram').firstOrNull;

      final chord = Chord(name: chordName);
      if (diagram != null) {
        final stringCount = _parseIntSafe(diagram.getAttribute('stringCount'), 6);
        final baseFret = _parseIntSafe(diagram.getAttribute('baseFret'), 0);
        chord.firstFret = baseFret + 1;
        chord.strings = List.filled(stringCount, -1);

        for (final fretNode in diagram.findElements('Fret')) {
          final guitarString = _parseIntSafe(fretNode.getAttribute('string'), 0);
          final fretVal = _parseIntSafe(fretNode.getAttribute('fret'), 0);
          final stringIdx = stringCount - guitarString - 1;
          if (stringIdx >= 0 && stringIdx < chord.strings.length) {
            chord.strings[stringIdx] = fretVal >= 0 ? baseFret + fretVal : -1;
          }
        }
      }

      staff.addChord(chordId, chord);
    }
  }

  void _parseMasterBarsNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'MasterBar') {
        _parseMasterBarNode(child);
      }
    }
  }

  void _parseMasterBarNode(XmlElement element) {
    final masterBar = MasterBar();
    if (_masterBars.isEmpty && _hasAnacrusis) {
      // First bar is anacrusis
    }

    for (final child in element.childElements) {
      switch (child.name.local) {
        case 'Time':
          final parts = child.innerText.split('/');
          if (parts.length >= 2) {
            masterBar.timeSignatureNumerator = _parseIntSafe(parts[0], 4);
            masterBar.timeSignatureDenominator = _parseIntSafe(parts[1], 4);
          }
          break;
        case 'DoubleBar':
          masterBar.isDoubleBar = true;
          _doubleBars.add(masterBar);
          break;
        case 'Section':
          final letter = child.findElements('Letter').firstOrNull?.innerText.trim() ?? '';
          final text = child.findElements('Text').firstOrNull?.innerText.trim() ?? '';
          masterBar.marker = letter.isNotEmpty ? letter : text;
          break;
        case 'Repeat':
          if (child.getAttribute('start')?.toLowerCase() == 'true') {
            masterBar.isRepeatStart = true;
          }
          if (child.getAttribute('end')?.toLowerCase() == 'true') {
            masterBar.repeatCount = _parseIntSafe(child.getAttribute('count'), 1);
          }
          break;
        case 'AlternateEndings':
          final altEndings = _splitSafe(child.innerText);
          int mask = 0;
          for (final a in altEndings) {
            final num = _parseIntSafe(a, 0);
            if (num > 0) {
              mask |= (1 << (num - 1));
            }
          }
          masterBar.alternateEndings = mask;
          break;
        case 'TripletFeel':
          switch (child.innerText.trim()) {
            case 'Triplet8th':
              masterBar.tripletFeel = TripletFeel.triplet8th;
              break;
            case 'Triplet16th':
              masterBar.tripletFeel = TripletFeel.triplet16th;
              break;
            case 'Dotted8th':
              masterBar.tripletFeel = TripletFeel.dotted8th;
              break;
            case 'Dotted16th':
              masterBar.tripletFeel = TripletFeel.dotted16th;
              break;
            case 'Scottish8th':
              masterBar.tripletFeel = TripletFeel.scottish8th;
              break;
            case 'Scottish16th':
              masterBar.tripletFeel = TripletFeel.scottish16th;
              break;
            default:
              masterBar.tripletFeel = TripletFeel.none;
              break;
          }
          break;
        case 'Key':
          final accidentalNode = child.findElements('AccidentalCount').firstOrNull;
          masterBar.keySignature = _parseIntSafe(accidentalNode?.innerText, 0);
          final modeNode = child.findElements('Mode').firstOrNull;
          masterBar.keySignatureType = (modeNode?.innerText.trim().toLowerCase() == 'minor') ? 1 : 0;
          break;
        case 'Bars':
          _barsOfMasterBar.add(_splitSafe(child.innerText));
          break;
      }
    }

    _masterBars.add(masterBar);
  }

  void _parseBarsNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Bar') {
        final barId = child.getAttribute('id') ?? '';
        final bar = Bar();

        for (final c in child.childElements) {
          switch (c.name.local) {
            case 'Voices':
              _voicesOfBar[barId] = _splitSafe(c.innerText);
              break;
            case 'Clef':
              switch (c.innerText.trim()) {
                case 'G2':
                  bar.clef = Clef.g2;
                  break;
                case 'F4':
                  bar.clef = Clef.f4;
                  break;
                case 'C3':
                  bar.clef = Clef.c3;
                  break;
                case 'C4':
                  bar.clef = Clef.c4;
                  break;
                case 'Neutral':
                  bar.clef = Clef.neutral;
                  break;
              }
              break;
          }
        }
        _barsById[barId] = bar;
      }
    }
  }

  void _parseVoicesNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Voice') {
        final voiceId = child.getAttribute('id') ?? '';
        final voice = Voice();

        for (final c in child.childElements) {
          if (c.name.local == 'Beats') {
            _beatsOfVoice[voiceId] = _splitSafe(c.innerText);
          }
        }
        _voiceById[voiceId] = voice;
      }
    }
  }

  void _parseBeatsNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Beat') {
        final beatId = child.getAttribute('id') ?? '';
        final beat = Beat();

        for (final c in child.childElements) {
          switch (c.name.local) {
            case 'Notes':
              _notesOfBeat[beatId] = _splitSafe(c.innerText);
              break;
            case 'Rhythm':
              final ref = c.getAttribute('ref');
              if (ref != null) {
                _rhythmOfBeat[beatId] = ref;
              }
              break;
            case 'Dynamic':
              beat.dynamics = _parseDynamic(c.innerText.trim());
              break;
            case 'Fadding':
              switch (c.innerText.trim()) {
                case 'FadeIn':
                  beat.fade = FadeType.fadeIn;
                  break;
                case 'FadeOut':
                  beat.fade = FadeType.fadeOut;
                  break;
                case 'VolumeSwell':
                  beat.fade = FadeType.volumeSwell;
                  break;
              }
              break;
            case 'Tremolo':
              switch (c.innerText.trim()) {
                case '1/2':
                  beat.tremoloPicking = TremoloPickingEffect(marks: 1);
                  break;
                case '1/4':
                  beat.tremoloPicking = TremoloPickingEffect(marks: 2);
                  break;
                case '1/8':
                  beat.tremoloPicking = TremoloPickingEffect(marks: 3);
                  break;
              }
              break;
            case 'Chord':
              beat.chordId = c.innerText.trim();
              break;
            case 'FreeText':
              beat.text = c.innerText.trim();
              break;
            case 'GraceNotes':
              switch (c.innerText.trim()) {
                case 'OnBeat':
                  beat.graceType = GraceType.onBeat;
                  break;
                case 'BeforeBeat':
                  beat.graceType = GraceType.beforeBeat;
                  break;
              }
              break;
            case 'Lyrics':
              for (final lineNode in c.findElements('Line')) {
                beat.lyrics.add(lineNode.innerText.trim());
              }
              break;
            case 'Whammy':
              _parseWhammyNode(beat, c);
              break;
            case 'Properties':
              _parseBeatProperties(beat, c);
              break;
          }
        }

        _beatById[beatId] = beat;
      }
    }
  }

  void _parseWhammyNode(Beat beat, XmlElement node) {
    final origVal = _parseDoubleSafe(node.getAttribute('originValue'), 0.0);
    final origOff = _parseDoubleSafe(node.getAttribute('originOffset'), 0.0);
    final midVal = _parseDoubleSafe(node.getAttribute('middleValue'), 0.0);
    final midOff1 = _parseDoubleSafe(node.getAttribute('middleOffset1'), 0.0);
    final midOff2 = _parseDoubleSafe(node.getAttribute('middleOffset2'), 0.0);
    final destVal = _parseDoubleSafe(node.getAttribute('destinationValue'), 0.0);
    final destOff = _parseDoubleSafe(node.getAttribute('destinationOffset'), 0.0);

    beat.addWhammyBarPoint(BendPoint(offset: _toBendOffset(origOff), value: _toBendValue(origVal)));
    if (midOff1 > 0 || midOff2 > 0) {
      if (midOff1 > 0) {
        beat.addWhammyBarPoint(BendPoint(offset: _toBendOffset(midOff1), value: _toBendValue(midVal)));
      }
      if (midOff2 > 0) {
        beat.addWhammyBarPoint(BendPoint(offset: _toBendOffset(midOff2), value: _toBendValue(midVal)));
      }
    }
    beat.addWhammyBarPoint(BendPoint(offset: _toBendOffset(destOff), value: _toBendValue(destVal)));
  }

  void _parseBeatProperties(Beat beat, XmlElement node) {
    for (final prop in node.childElements) {
      if (prop.name.local != 'Property') continue;
      final name = prop.getAttribute('name');
      switch (name) {
        case 'Brush':
          final dir = prop.findElements('Direction').firstOrNull?.innerText.trim();
          beat.brushType = (dir == 'Up') ? BrushType.brushUp : BrushType.brushDown;
          break;
        case 'PickStroke':
          final dir = prop.findElements('Direction').firstOrNull?.innerText.trim();
          beat.pickStroke = (dir == 'Up') ? PickStroke.up : PickStroke.down;
          break;
        case 'Slapped':
          beat.slap = true;
          break;
        case 'Popped':
          beat.pop = true;
          break;
        case 'VibratoWTremBar':
          final strength = prop.findElements('Strength').firstOrNull?.innerText.trim();
          beat.vibrato = (strength == 'Wide') ? VibratoType.wide : VibratoType.slight;
          break;
      }
    }
  }

  void _parseNotesNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Note') {
        final noteId = child.getAttribute('id') ?? '';
        final note = Note();

        for (final c in child.childElements) {
          switch (c.name.local) {
            case 'Tie':
              if (c.getAttribute('destination')?.toLowerCase() == 'true') {
                note.isTieDestination = true;
              }
              break;
            case 'AntiAccent':
              if (c.innerText.trim().toLowerCase() == 'normal') {
                note.isGhost = true;
              }
              break;
            case 'LetRing':
              note.isLetRing = true;
              break;
            case 'Trill':
              note.trillValue = _parseIntSafe(c.innerText, -1);
              note.trillSpeed = DurationValue.sixteenth;
              break;
            case 'Accent':
              final flags = _parseIntSafe(c.innerText, 0);
              if ((flags & 0x01) != 0) note.isStaccato = true;
              if ((flags & 0x04) != 0) note.accentuated = AccentuationType.heavy;
              if ((flags & 0x08) != 0) note.accentuated = AccentuationType.normal;
              if ((flags & 0x10) != 0) note.accentuated = AccentuationType.tenuto;
              break;
            case 'Vibrato':
              final str = c.innerText.trim();
              note.vibrato = (str == 'Wide') ? VibratoType.wide : VibratoType.slight;
              break;
            case 'LeftFingering':
              note.leftHandFinger = _parseFinger(c.innerText.trim());
              break;
            case 'RightFingering':
              note.rightHandFinger = _parseFinger(c.innerText.trim());
              break;
            case 'Properties':
              _parseNoteProperties(note, noteId, c);
              break;
          }
        }

        _noteById[noteId] = note;
      }
    }
  }

  void _parseNoteProperties(Note note, String noteId, XmlElement node) {
    bool isBended = false;
    BendPoint? bendOrigin;
    int? bendMiddleVal;
    int? bendMiddleOff1;
    int? bendMiddleOff2;
    BendPoint? bendDest;

    for (final prop in node.childElements) {
      if (prop.name.local != 'Property') continue;
      final name = prop.getAttribute('name');
      switch (name) {
        case 'String':
          final strText = prop.findElements('String').firstOrNull?.innerText;
          note.string = _parseIntSafe(strText, 0) + 1;
          break;
        case 'Fret':
          final fretText = prop.findElements('Fret').firstOrNull?.innerText;
          note.fret = _parseIntSafe(fretText, 0);
          break;
        case 'Tapped':
          _tappedNotes.add(noteId);
          break;
        case 'Muted':
          note.isDead = true;
          break;
        case 'PalmMuted':
          note.isPalmMute = true;
          break;
        case 'HopoOrigin':
          note.isHammerPullOrigin = true;
          break;
        case 'HarmonicType':
          final hType = prop.findElements('HType').firstOrNull?.innerText.trim().toLowerCase();
          switch (hType) {
            case 'natural':
              note.harmonicType = HarmonicType.natural;
              break;
            case 'artificial':
              note.harmonicType = HarmonicType.artificial;
              break;
            case 'pinch':
              note.harmonicType = HarmonicType.pinch;
              break;
            case 'tap':
              note.harmonicType = HarmonicType.tap;
              break;
            case 'semi':
              note.harmonicType = HarmonicType.semi;
              break;
            case 'feedback':
              note.harmonicType = HarmonicType.feedback;
              break;
            default:
              note.harmonicType = HarmonicType.none;
              break;
          }
          break;
        case 'HarmonicFret':
          final hFret = prop.findElements('HFret').firstOrNull?.innerText;
          note.harmonicValue = _parseDoubleSafe(hFret, 0.0);
          break;
        case 'Bended':
          isBended = true;
          break;
        case 'BendOriginValue':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendOrigin ??= BendPoint(offset: 0, value: 0);
          bendOrigin.value = _toBendValue(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendOriginOffset':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendOrigin ??= BendPoint(offset: 0, value: 0);
          bendOrigin.offset = _toBendOffset(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendMiddleValue':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendMiddleVal = _toBendValue(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendMiddleOffset1':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendMiddleOff1 = _toBendOffset(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendMiddleOffset2':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendMiddleOff2 = _toBendOffset(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendDestinationValue':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendDest ??= BendPoint(offset: 60, value: 0);
          bendDest.value = _toBendValue(_parseDoubleSafe(f, 0.0));
          break;
        case 'BendDestinationOffset':
          final f = prop.findElements('Float').firstOrNull?.innerText;
          bendDest ??= BendPoint(offset: 60, value: 0);
          bendDest.offset = _toBendOffset(_parseDoubleSafe(f, 0.0));
          break;
        case 'Slide':
          final flagsText = prop.findElements('Flags').firstOrNull?.innerText;
          final slideFlags = _parseIntSafe(flagsText, 0);
          if ((slideFlags & 1) != 0) note.slideOutType = SlideOutType.shift;
          if ((slideFlags & 2) != 0) note.slideOutType = SlideOutType.legato;
          if ((slideFlags & 4) != 0) note.slideOutType = SlideOutType.outDown;
          if ((slideFlags & 8) != 0) note.slideOutType = SlideOutType.outUp;
          if ((slideFlags & 16) != 0) note.slideInType = SlideInType.intoFromBelow;
          if ((slideFlags & 32) != 0) note.slideInType = SlideInType.intoFromAbove;
          break;
      }
    }

    if (isBended) {
      bendOrigin ??= BendPoint(offset: 0, value: 0);
      bendDest ??= BendPoint(offset: 60, value: 0);
      note.addBendPoint(bendOrigin);
      if (bendMiddleOff1 != null && bendMiddleVal != null) {
        note.addBendPoint(BendPoint(offset: bendMiddleOff1, value: bendMiddleVal));
      }
      if (bendMiddleOff2 != null && bendMiddleVal != null) {
        note.addBendPoint(BendPoint(offset: bendMiddleOff2, value: bendMiddleVal));
      }
      if (bendMiddleOff1 == null && bendMiddleOff2 == null && bendMiddleVal != null) {
        note.addBendPoint(BendPoint(offset: 30, value: bendMiddleVal));
      }
      note.addBendPoint(bendDest);
    }
  }

  void _parseRhythmsNode(XmlElement element) {
    for (final child in element.childElements) {
      if (child.name.local == 'Rhythm') {
        final rhythmId = child.getAttribute('id') ?? '';
        final rhythm = GpifRhythm(id: rhythmId);

        for (final c in child.childElements) {
          switch (c.name.local) {
            case 'NoteValue':
              rhythm.value = _parseNoteValue(c.innerText.trim());
              break;
            case 'AugmentationDot':
              rhythm.dots = _parseIntSafe(c.getAttribute('count'), 1);
              break;
            case 'PrimaryTuplet':
              rhythm.tupletNumerator = _parseIntSafe(c.getAttribute('num'), 1);
              rhythm.tupletDenominator = _parseIntSafe(c.getAttribute('den'), 1);
              break;
          }
        }

        _rhythmById[rhythmId] = rhythm;
      }
    }
  }

  void _buildModel(Score score) {
    // 1. Add MasterBars to Score
    for (final masterBar in _masterBars) {
      score.addMasterBar(masterBar);
    }

    if (_masterBars.isNotEmpty) {
      final lastMb = _masterBars.last;
      if (_doubleBars.contains(lastMb)) {
        lastMb.isDoubleBar = false;
        _doubleBars.remove(lastMb);
      }
    }

    // 2. Add Tracks to Score in MasterTrack mapping order
    for (final trackId in _tracksMapping) {
      final track = _tracksById[trackId];
      if (track != null) {
        score.addTrack(track);
      }
    }

    // Add any tracks that were in Tracks node but not in MasterTrack mapping
    for (final entry in _tracksById.entries) {
      if (!score.tracks.contains(entry.value)) {
        score.addTrack(entry.value);
      }
    }

    // 3. Connect MasterBars -> Measures -> Voices -> Beats -> Notes
    for (int mbIdx = 0; mbIdx < _barsOfMasterBar.length && mbIdx < score.masterBars.length; mbIdx++) {
      final masterBar = score.masterBars[mbIdx];
      final barIds = _barsOfMasterBar[mbIdx];

      int trackIdx = 0;
      int staffIdx = 0;

      for (int i = 0; i < barIds.length && trackIdx < score.tracks.length; i++) {
        final barId = barIds[i];
        final track = score.tracks[trackIdx];

        if (barId != invalidId) {
          final staff = track.staves[staffIdx];
          final bar = _barsById[barId] ?? Bar();
          staff.addBar(bar);
          bar.masterBar = masterBar;
          bar.keySignature = masterBar.keySignature;
          bar.keySignatureType = masterBar.keySignatureType;

          if (_doubleBars.contains(masterBar)) {
            bar.barLineRight = BarLineStyle.lightLight;
          }

          final voiceIds = _voicesOfBar[barId] ?? [];
          for (final voiceId in voiceIds) {
            if (voiceId != invalidId) {
              final voice = Voice();
              bar.addVoice(voice);

              final beatIds = _beatsOfVoice[voiceId] ?? [];
              for (final beatId in beatIds) {
                if (beatId != invalidId) {
                  final originalBeat = _beatById[beatId] ?? Beat();
                  final beat = originalBeat.clone();

                  final rhythmId = _rhythmOfBeat[beatId];
                  if (rhythmId != null && _rhythmById.containsKey(rhythmId)) {
                    final rhythm = _rhythmById[rhythmId]!;
                    beat.duration = rhythm.value;
                    beat.dots = rhythm.dots;
                    beat.tupletNumerator = rhythm.tupletNumerator;
                    beat.tupletDenominator = rhythm.tupletDenominator;
                  }

                  voice.addBeat(beat);

                  final noteIds = _notesOfBeat[beatId] ?? [];
                  for (final noteId in noteIds) {
                    if (noteId != invalidId) {
                      final originalNote = _noteById[noteId] ?? Note();
                      final note = originalNote.clone();
                      beat.addNote(note);

                      if (_tappedNotes.contains(noteId)) {
                        beat.tap = true;
                      }
                    }
                  }

                  if (beat.notes.isEmpty) {
                    beat.isEmpty = true;
                  }

                  if (beat.chordId != null && staff.chords.containsKey(beat.chordId)) {
                    beat.chord = staff.chords[beat.chordId];
                  }
                }
              }
            }
          }
        }

        staffIdx++;
        if (staffIdx >= track.staves.length) {
          trackIdx++;
          staffIdx = 0;
        }
      }
    }

    // 4. Attach MasterBar tempo automations
    for (final entry in _masterTrackAutomations.entries) {
      final barIdx = entry.key;
      if (barIdx >= 0 && barIdx < score.masterBars.length) {
        score.masterBars[barIdx].tempoAutomations.addAll(entry.value);
      }
    }
  }

  static DurationValue _parseNoteValue(String text) {
    switch (text) {
      case 'Long':
        return DurationValue.quadrupleWhole;
      case 'DoubleWhole':
        return DurationValue.doubleWhole;
      case 'Whole':
        return DurationValue.whole;
      case 'Half':
        return DurationValue.half;
      case 'Quarter':
        return DurationValue.quarter;
      case 'Eighth':
        return DurationValue.eighth;
      case '16th':
        return DurationValue.sixteenth;
      case '32nd':
        return DurationValue.thirtySecond;
      case '64th':
        return DurationValue.sixtyFourth;
      case '128th':
      case '256th':
        return DurationValue.hundredTwentyEighth;
      default:
        return DurationValue.quarter;
    }
  }

  static DynamicValue _parseDynamic(String text) {
    switch (text.toUpperCase()) {
      case 'PPP':
        return DynamicValue.ppp;
      case 'PP':
        return DynamicValue.pp;
      case 'P':
        return DynamicValue.p;
      case 'MP':
        return DynamicValue.mp;
      case 'MF':
        return DynamicValue.mf;
      case 'F':
        return DynamicValue.f;
      case 'FF':
        return DynamicValue.ff;
      case 'FFF':
        return DynamicValue.fff;
      default:
        return DynamicValue.f;
    }
  }

  static int _parseFinger(String text) {
    switch (text.toUpperCase()) {
      case 'P':
      case 'THUMB':
        return 0;
      case 'I':
      case 'INDEX':
        return 1;
      case 'M':
      case 'MIDDLE':
        return 2;
      case 'A':
      case 'ANNULAR':
        return 3;
      case 'C':
      case 'PINKY':
        return 4;
      default:
        return _parseIntSafe(text, -1);
    }
  }

  static int _toBendOffset(double gpxOffset) {
    return (gpxOffset * (60.0 / 100.0)).round().clamp(0, 60);
  }

  static int _toBendValue(double gpxValue) {
    return (gpxValue / 25.0).round();
  }

  static int _parseIntSafe(String? text, int fallback) {
    if (text == null) return fallback;
    return int.tryParse(text.trim()) ?? fallback;
  }

  static double _parseDoubleSafe(String? text, double fallback) {
    if (text == null) return fallback;
    return double.tryParse(text.trim()) ?? fallback;
  }

  static List<String> _splitSafe(String? text, [String separator = ' ']) {
    if (text == null) return [];
    return text
        .split(separator)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
}
