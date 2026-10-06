import 'enums.dart';
import 'note.dart';
import 'voice.dart';

/// A bend or whammy bar trajectory point.
class BendPoint {
  int offset; // 0..60 (ratio within beat)
  int value; // pitch offset in quarter tones
  bool vibrato;

  BendPoint({this.offset = 0, this.value = 0, this.vibrato = false});

  BendPoint clone() => BendPoint(offset: offset, value: value, vibrato: vibrato);
}

/// A chord diagram and fingering definition.
class Chord {
  String name;
  int firstFret;
  List<int> strings;
  List<int> barreFrets;

  Chord({
    this.name = '',
    this.firstFret = 0,
    List<int>? strings,
    List<int>? barreFrets,
  })  : strings = strings ?? [],
        barreFrets = barreFrets ?? [];
}

/// Real-time score automation (tempo, volume, pan, instrument change).
class Automation {
  AutomationType type;
  double value;
  bool isLinear;
  String text;
  double ratioPosition;

  Automation({
    this.type = AutomationType.tempo,
    this.value = 120.0,
    this.isLinear = false,
    this.text = '',
    this.ratioPosition = 0.0,
  });

  Automation clone() => Automation(
        type: type,
        value: value,
        isLinear: isLinear,
        text: text,
        ratioPosition: ratioPosition,
      );
}

/// Tremolo picking configuration.
class TremoloPickingEffect {
  int marks; // 1 = 8th, 2 = 16th, 3 = 32nd
  TremoloPickingEffect({this.marks = 0});

  TremoloPickingEffect clone() => TremoloPickingEffect(marks: marks);
}

/// A musical beat holding notes, rhythm, and expressive articulations.
class Beat {
  Voice? voice;
  int index;
  final List<Note> notes;
  DurationValue duration;
  int dots;
  bool isEmpty;
  int tupletNumerator;
  int tupletDenominator;
  Chord? chord;
  String? chordId;
  String? text;
  List<String> lyrics;
  DynamicValue dynamics;
  FadeType fade;
  VibratoType vibrato;
  BrushType brushType;
  int brushDuration;
  PickStroke pickStroke;
  bool tap;
  bool slap;
  bool pop;
  TremoloPickingEffect? tremoloPicking;
  final List<BendPoint> whammyBarPoints;
  final List<Automation> automations;
  GraceType graceType;
  final List<Beat> graceBeats;

  Beat({
    this.voice,
    this.index = 0,
    List<Note>? notes,
    this.duration = DurationValue.quarter,
    this.dots = 0,
    this.isEmpty = false,
    this.tupletNumerator = 1,
    this.tupletDenominator = 1,
    this.chord,
    this.chordId,
    this.text,
    List<String>? lyrics,
    this.dynamics = DynamicValue.f,
    this.fade = FadeType.none,
    this.vibrato = VibratoType.none,
    this.brushType = BrushType.none,
    this.brushDuration = 0,
    this.pickStroke = PickStroke.none,
    this.tap = false,
    this.slap = false,
    this.pop = false,
    this.tremoloPicking,
    List<BendPoint>? whammyBarPoints,
    List<Automation>? automations,
    this.graceType = GraceType.none,
    List<Beat>? graceBeats,
  })  : notes = notes ?? [],
        lyrics = lyrics ?? [],
        whammyBarPoints = whammyBarPoints ?? [],
        automations = automations ?? [],
        graceBeats = graceBeats ?? [];

  bool get isRest => notes.isEmpty || isEmpty;

  void addNote(Note note) {
    note.beat = this;
    notes.add(note);
  }

  void addWhammyBarPoint(BendPoint point) {
    whammyBarPoints.add(point);
  }

  void addGraceBeat(Beat beat) {
    beat.voice = voice;
    graceBeats.add(beat);
  }

  Beat clone() {
    final b = Beat(
      index: index,
      duration: duration,
      dots: dots,
      isEmpty: isEmpty,
      tupletNumerator: tupletNumerator,
      tupletDenominator: tupletDenominator,
      chord: chord,
      chordId: chordId,
      text: text,
      lyrics: List<String>.from(lyrics),
      dynamics: dynamics,
      fade: fade,
      vibrato: vibrato,
      brushType: brushType,
      brushDuration: brushDuration,
      pickStroke: pickStroke,
      tap: tap,
      slap: slap,
      pop: pop,
      tremoloPicking: tremoloPicking?.clone(),
      whammyBarPoints: whammyBarPoints.map((p) => p.clone()).toList(),
      automations: automations.map((a) => a.clone()).toList(),
      graceType: graceType,
      graceBeats: graceBeats.map((g) => g.clone()).toList(),
    );
    for (final n in notes) {
      b.addNote(n.clone());
    }
    return b;
  }
}
