/// Musical duration values.
enum DurationValue {
  whole,
  half,
  quarter,
  eighth,
  sixteenth,
  thirtySecond,
  sixtyFourth,
  hundredTwentyEighth,
  doubleWhole,
  quadrupleWhole;

  /// Duration in quarter-note ticks (quarter = 960).
  int get ticks {
    switch (this) {
      case DurationValue.quadrupleWhole:
        return 15360;
      case DurationValue.doubleWhole:
        return 7680;
      case DurationValue.whole:
        return 3840;
      case DurationValue.half:
        return 1920;
      case DurationValue.quarter:
        return 960;
      case DurationValue.eighth:
        return 480;
      case DurationValue.sixteenth:
        return 240;
      case DurationValue.thirtySecond:
        return 120;
      case DurationValue.sixtyFourth:
        return 60;
      case DurationValue.hundredTwentyEighth:
        return 30;
    }
  }
}

/// Dynamic velocity levels.
enum DynamicValue {
  ppp,
  pp,
  p,
  mp,
  mf,
  f,
  ff,
  fff;

  int get midiVelocity {
    switch (this) {
      case DynamicValue.ppp:
        return 16;
      case DynamicValue.pp:
        return 33;
      case DynamicValue.p:
        return 49;
      case DynamicValue.mp:
        return 64;
      case DynamicValue.mf:
        return 80;
      case DynamicValue.f:
        return 96;
      case DynamicValue.ff:
        return 112;
      case DynamicValue.fff:
        return 127;
    }
  }
}

/// Clef types.
enum Clef {
  neutral,
  g2, // Treble
  f4, // Bass
  c3, // Alto
  c4, // Tenor
}

/// Note accentuation.
enum AccentuationType {
  none,
  normal,
  heavy,
  tenuto,
}

/// Harmonic effect types.
enum HarmonicType {
  none,
  natural,
  artificial,
  tap,
  pinch,
  semi,
  feedback,
}

/// Slide-in techniques.
enum SlideInType {
  none,
  intoFromBelow,
  intoFromAbove,
}

/// Slide-out techniques.
enum SlideOutType {
  none,
  shift,
  legato,
  outDown,
  outUp,
}

/// Vibrato variations.
enum VibratoType {
  none,
  slight,
  wide,
}

/// Brush stroke directions.
enum BrushType {
  none,
  brushUp,
  brushDown,
}

/// Pick stroke directions.
enum PickStroke {
  none,
  up,
  down,
}

/// Fade variations.
enum FadeType {
  none,
  fadeIn,
  fadeOut,
  volumeSwell,
}

/// Grace note timing.
enum GraceType {
  none,
  beforeBeat,
  onBeat,
}

/// Triplet feel configurations.
enum TripletFeel {
  none,
  triplet8th,
  triplet16th,
  dotted8th,
  dotted16th,
  scottish8th,
  scottish16th,
}

/// Automation parameter targets.
enum AutomationType {
  tempo,
  volume,
  balance,
  instrument,
}

/// Barline rendering styles.
enum BarLineStyle {
  regular,
  doubleBar,
  lightLight,
}
