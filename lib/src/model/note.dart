import 'beat.dart';
import 'enums.dart';

/// Articulations, techniques, and performance attributes for a [Note].
class NoteAttribute {
  bool isGhost;
  bool isDead;
  bool isTieDestination;
  bool isTieOrigin;
  bool isLetRing;
  bool isHammerPullOrigin;
  bool isPalmMute;
  bool isStaccato;
  AccentuationType accentuation;
  HarmonicType harmonicType;
  double harmonicValue;
  SlideInType slideIn;
  SlideOutType slideOut;
  VibratoType vibrato;
  List<BendPoint> bendPoints;
  int? trillValue;
  DurationValue? trillSpeed;
  int leftHandFinger;
  int rightHandFinger;

  NoteAttribute({
    this.isGhost = false,
    this.isDead = false,
    this.isTieDestination = false,
    this.isTieOrigin = false,
    this.isLetRing = false,
    this.isHammerPullOrigin = false,
    this.isPalmMute = false,
    this.isStaccato = false,
    this.accentuation = AccentuationType.none,
    this.harmonicType = HarmonicType.none,
    this.harmonicValue = 0.0,
    this.slideIn = SlideInType.none,
    this.slideOut = SlideOutType.none,
    this.vibrato = VibratoType.none,
    List<BendPoint>? bendPoints,
    this.trillValue,
    this.trillSpeed,
    this.leftHandFinger = -1,
    this.rightHandFinger = -1,
  }) : bendPoints = bendPoints ?? [];

  NoteAttribute clone() => NoteAttribute(
        isGhost: isGhost,
        isDead: isDead,
        isTieDestination: isTieDestination,
        isTieOrigin: isTieOrigin,
        isLetRing: isLetRing,
        isHammerPullOrigin: isHammerPullOrigin,
        isPalmMute: isPalmMute,
        isStaccato: isStaccato,
        accentuation: accentuation,
        harmonicType: harmonicType,
        harmonicValue: harmonicValue,
        slideIn: slideIn,
        slideOut: slideOut,
        vibrato: vibrato,
        bendPoints: bendPoints.map((p) => p.clone()).toList(),
        trillValue: trillValue,
        trillSpeed: trillSpeed,
        leftHandFinger: leftHandFinger,
        rightHandFinger: rightHandFinger,
      );
}

/// A musical note within a [Beat].
class Note {
  Beat? beat;
  int string; // 1-based (1 is highest string)
  int fret;
  DynamicValue dynamics;
  double durationPercent;
  NoteAttribute attribute;

  Note({
    this.beat,
    this.string = 1,
    this.fret = 0,
    this.dynamics = DynamicValue.f,
    this.durationPercent = 1.0,
    NoteAttribute? attribute,
  }) : attribute = attribute ?? NoteAttribute();

  Note clone() => Note(
        string: string,
        fret: fret,
        dynamics: dynamics,
        durationPercent: durationPercent,
        attribute: attribute.clone(),
      );

  // Convenience shortcuts delegating to attribute
  bool get isGhost => attribute.isGhost;
  set isGhost(bool v) => attribute.isGhost = v;

  bool get isDead => attribute.isDead;
  set isDead(bool v) => attribute.isDead = v;

  bool get isTieDestination => attribute.isTieDestination;
  set isTieDestination(bool v) => attribute.isTieDestination = v;

  bool get isTieOrigin => attribute.isTieOrigin;
  set isTieOrigin(bool v) => attribute.isTieOrigin = v;

  bool get isLetRing => attribute.isLetRing;
  set isLetRing(bool v) => attribute.isLetRing = v;

  bool get isHammerPullOrigin => attribute.isHammerPullOrigin;
  set isHammerPullOrigin(bool v) => attribute.isHammerPullOrigin = v;

  bool get isPalmMute => attribute.isPalmMute;
  set isPalmMute(bool v) => attribute.isPalmMute = v;

  bool get isStaccato => attribute.isStaccato;
  set isStaccato(bool v) => attribute.isStaccato = v;

  AccentuationType get accentuated => attribute.accentuation;
  set accentuated(AccentuationType v) => attribute.accentuation = v;

  HarmonicType get harmonicType => attribute.harmonicType;
  set harmonicType(HarmonicType v) => attribute.harmonicType = v;

  double get harmonicValue => attribute.harmonicValue;
  set harmonicValue(double v) => attribute.harmonicValue = v;

  SlideInType get slideInType => attribute.slideIn;
  set slideInType(SlideInType v) => attribute.slideIn = v;

  SlideOutType get slideOutType => attribute.slideOut;
  set slideOutType(SlideOutType v) => attribute.slideOut = v;

  VibratoType get vibrato => attribute.vibrato;
  set vibrato(VibratoType v) => attribute.vibrato = v;

  List<BendPoint> get bendPoints => attribute.bendPoints;

  void addBendPoint(BendPoint point) => attribute.bendPoints.add(point);

  int? get trillValue => attribute.trillValue;
  set trillValue(int? v) => attribute.trillValue = v;

  DurationValue? get trillSpeed => attribute.trillSpeed;
  set trillSpeed(DurationValue? v) => attribute.trillSpeed = v;

  int get leftHandFinger => attribute.leftHandFinger;
  set leftHandFinger(int v) => attribute.leftHandFinger = v;

  int get rightHandFinger => attribute.rightHandFinger;
  set rightHandFinger(int v) => attribute.rightHandFinger = v;
}
