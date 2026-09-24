import 'beat.dart';
import 'measure.dart';

/// A single polyphonic voice within a [Measure].
class Voice {
  Measure? measure;
  int index;
  final List<Beat> beats;

  Voice({
    this.measure,
    this.index = 0,
    List<Beat>? beats,
  }) : beats = beats ?? [];

  bool get isEmpty => beats.isEmpty || beats.every((b) => b.isEmpty);

  void addBeat(Beat beat) {
    beat.voice = this;
    beat.index = beats.length;
    beats.add(beat);
  }

  void addGraceBeat(Beat beat) {
    beat.voice = this;
    if (beats.isNotEmpty) {
      beats.last.addGraceBeat(beat);
    } else {
      addBeat(beat);
    }
  }
}
