import 'enums.dart';
import 'score.dart';
import 'track.dart';
import 'voice.dart';

/// A measure (or bar) within a [Staff].
class Measure {
  Staff? staff;
  int index;
  Clef clef;
  int keySignature;
  int keySignatureType;
  BarLineStyle barLineRight;
  final List<Voice> voices;
  MasterBar? masterBar;

  Measure({
    this.staff,
    this.index = 0,
    this.clef = Clef.g2,
    this.keySignature = 0,
    this.keySignatureType = 0,
    this.barLineRight = BarLineStyle.regular,
    List<Voice>? voices,
    this.masterBar,
  }) : voices = voices ?? [];

  Measure? get previousMeasure {
    if (staff != null && index > 0 && index - 1 < staff!.measures.length) {
      return staff!.measures[index - 1];
    }
    return null;
  }

  // AlphaTab alias
  Measure? get previousBar => previousMeasure;

  void addVoice(Voice voice) {
    voice.measure = this;
    voice.index = voices.length;
    voices.add(voice);
  }

  // Master bar property delegations
  int get timeSignatureNumerator => masterBar?.timeSignatureNumerator ?? 4;
  int get timeSignatureDenominator => masterBar?.timeSignatureDenominator ?? 4;
  bool get isRepeatStart => masterBar?.isRepeatStart ?? false;
  int get repeatCount => masterBar?.repeatCount ?? 0;
  int get alternateEndings => masterBar?.alternateEndings ?? 0;
  TripletFeel get tripletFeel => masterBar?.tripletFeel ?? TripletFeel.none;
  bool get isDoubleBar => masterBar?.isDoubleBar ?? false;
  String? get marker => masterBar?.marker;
}

/// Compatibility alias matching AlphaTab Bar nomenclature.
typedef Bar = Measure;
