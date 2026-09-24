import 'beat.dart';
import 'enums.dart';
import 'measure.dart';
import 'score.dart';

/// String tuning holding MIDI note numbers per string.
class Tuning {
  List<int> tunings;

  Tuning([List<int>? tunings])
      : tunings = tunings ?? [64, 59, 55, 50, 45, 40]; // standard 6-string guitar E4, B3, G3, D3, A2, E2

  int get length => tunings.length;
  int operator [](int index) => tunings[index];
  void operator []=(int index, int value) => tunings[index] = value;
}

/// A staff belonging to a [Track], holding notation/tablature measures.
class Staff {
  Track? track;
  int index;
  bool isPercussion;
  Tuning stringTuning;
  int capo;
  Clef clef;
  bool showTablature;
  bool showStandardNotation;
  int displayTranspositionPitch;
  final List<Measure> measures;
  final Map<String, Chord> chords;

  Staff({
    this.track,
    this.index = 0,
    this.isPercussion = false,
    Tuning? stringTuning,
    this.capo = 0,
    this.clef = Clef.g2,
    this.showTablature = true,
    this.showStandardNotation = true,
    this.displayTranspositionPitch = 0,
    List<Measure>? measures,
    Map<String, Chord>? chords,
  })  : stringTuning = stringTuning ?? Tuning(),

        measures = measures ?? [],
        chords = chords ?? {};

  List<int> get tuning => stringTuning.tunings;

  List<Measure> get bars => measures;

  void addMeasure(Measure measure) {
    measure.staff = this;
    measure.index = measures.length;
    measures.add(measure);
  }

  void addBar(Measure bar) => addMeasure(bar);

  void addChord(String id, Chord chord) {
    chords[id] = chord;
  }
}

/// MIDI playback configuration for a [Track].
class PlaybackInformation {
  int program;
  int volume;
  int balance;
  int port;
  int primaryChannel;
  int secondaryChannel;
  bool isSolo;
  bool isMute;
  int bank;

  PlaybackInformation({
    this.program = 25, // Acoustic Guitar (steel)
    this.volume = 100,
    this.balance = 64,
    this.port = 0,
    this.primaryChannel = 0,
    this.secondaryChannel = 1,
    this.isSolo = false,
    this.isMute = false,
    this.bank = 0,
  });
}

/// An instrument track in a musical score.
class Track {
  Score? score;
  int index;
  String name;
  int color;
  PlaybackInformation playbackInfo;
  bool isVisibleOnMultiTrack;
  final List<Staff> staves;

  Track({
    this.score,
    this.index = 0,
    this.name = '',
    this.color = 0xFF000000,
    PlaybackInformation? playbackInfo,
    this.isVisibleOnMultiTrack = true,
    List<Staff>? staves,
  })  : playbackInfo = playbackInfo ?? PlaybackInformation(),
        staves = staves ?? [];

  Staff get mainStaff {
    if (staves.isEmpty) {
      ensureStaveCount(1);
    }
    return staves.first;
  }

  List<Measure> get measures => mainStaff.measures;
  List<Measure> get bars => mainStaff.measures;

  void ensureStaveCount(int count) {
    while (staves.length < count) {
      final staff = Staff(track: this, index: staves.length);
      staves.add(staff);
    }
  }

  void addStaff(Staff staff) {
    staff.track = this;
    staff.index = staves.length;
    staves.add(staff);
  }
}
