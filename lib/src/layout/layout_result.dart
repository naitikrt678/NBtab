import '../model/beat.dart';
import '../model/enums.dart';
import '../model/measure.dart';
import '../model/note.dart';
import '../model/score.dart';
import '../model/track.dart';
import '../model/voice.dart';
import 'geometry.dart';
import 'layout_config.dart';

/// Whether a laid-out staff renders standard 5-line notation or guitar tablature.
enum StaffKind {
  standard,
  tablature,
}

/// Vertical direction of note stems and beams.
enum BeamDirection {
  up,
  down,
}

/// Resolved accidental glyph required in standard notation.
enum AccidentalKind {
  none,
  natural,
  sharp,
  flat,
  doubleSharp,
  doubleFlat,
}

/// Measure header / barline / annotation element categories.
enum HeaderElementKind {
  clef,
  keySignature,
  timeSignature,
  repeatStart,
  repeatEnd,
  tempo,
  sectionMarker,
  alternateEnding,
  barLine,
}

/// Precomputed layout box for a measure header, barline, or marker symbol.
class HeaderElement {
  final HeaderElementKind kind;
  final NbRect bounds;
  final String? label;
  final int? value;
  final int? secondaryValue;
  final Clef? clef;
  final int? accidentalCount;

  const HeaderElement({
    required this.kind,
    required this.bounds,
    this.label,
    this.value,
    this.secondaryValue,
    this.clef,
    this.accidentalCount,
  });
}

/// Immutable layout geometry for a single [Note].
class NoteLayout {
  final Note note;
  final NbRect bounds;
  final int staffLine;
  final int midiPitch;
  final AccidentalKind accidental;
  final NbRect? accidentalBounds;
  final List<NbRect> ledgerLines;
  final NbRect? bendBounds;
  final NbRect? slideBounds;
  final NbRect? articulationBounds;

  NoteLayout({
    required this.note,
    required this.bounds,
    required this.staffLine,
    required this.midiPitch,
    this.accidental = AccidentalKind.none,
    this.accidentalBounds,
    List<NbRect> ledgerLines = const [],
    this.bendBounds,
    this.slideBounds,
    this.articulationBounds,
  }) : ledgerLines = List.unmodifiable(ledgerLines);

  NbPoint get center => bounds.center;
}

/// Immutable beaming and stem geometry linking consecutive beamed [Beat]s.
class BeamGroup {
  final Voice voice;
  final List<Beat> beats;
  final BeamDirection direction;
  final NbPoint start;
  final NbPoint end;
  final double slope;
  final int beamCount;
  final NbRect bounds;
  final List<NbRect> stemLines;
  final bool hasTuplet;
  final int tupletNumber;
  final NbRect? tupletBounds;

  BeamGroup({
    required this.voice,
    required List<Beat> beats,
    required this.direction,
    required this.start,
    required this.end,
    required this.slope,
    required this.beamCount,
    required this.bounds,
    List<NbRect> stemLines = const [],
    this.hasTuplet = false,
    this.tupletNumber = 1,
    this.tupletBounds,
  })  : beats = List.unmodifiable(beats),
        stemLines = List.unmodifiable(stemLines);

  /// Interpolated beam Y coordinate at an arbitrary X position along the group.
  double beamYAt(double x) {
    if ((end.x - start.x).abs() < 1e-6) return start.y;
    return start.y + slope * (x - start.x);
  }
}

/// Immutable layout geometry for a single [Beat] (including grace beats and notes).
class BeatLayout {
  final Beat beat;
  final int startTick;
  final int durationTicks;
  final double onTimeX;
  final NbRect bounds;
  final NbRect hitBounds;
  final NbRect? stemBounds;
  final NbRect? flagBounds;
  final List<BeatLayout> graceBeats;
  final List<NoteLayout> notes;

  BeatLayout({
    required this.beat,
    required this.startTick,
    required this.durationTicks,
    required this.onTimeX,
    required this.bounds,
    required this.hitBounds,
    this.stemBounds,
    this.flagBounds,
    List<BeatLayout> graceBeats = const [],
    List<NoteLayout> notes = const [],
  })  : graceBeats = List.unmodifiable(graceBeats),
        notes = List.unmodifiable(notes);
}

/// Immutable layout geometry for a polyphonic [Voice] inside a [StaffLayout].
class VoiceLayout {
  final Voice voice;
  final List<BeatLayout> beats;
  final List<BeamGroup> beamGroups;

  VoiceLayout({
    required this.voice,
    List<BeatLayout> beats = const [],
    List<BeamGroup> beamGroups = const [],
  })  : beats = List.unmodifiable(beats),
        beamGroups = List.unmodifiable(beamGroups);
}

/// Immutable layout geometry for a single [Staff] (standard or tab) in a measure.
class StaffLayout {
  final Staff staff;
  final Measure measure;
  final int trackIndex;
  final int staffIndex;
  final StaffKind kind;
  final NbRect bounds;
  final NbRect contentBounds;
  final int lineCount;
  final double lineSpacing;
  final List<double> lineYPositions;
  final List<HeaderElement> headerElements;
  final List<VoiceLayout> voices;
  final List<BeamGroup> beamGroups;

  StaffLayout({
    required this.staff,
    required this.measure,
    required this.trackIndex,
    required this.staffIndex,
    required this.kind,
    required this.bounds,
    required this.contentBounds,
    required this.lineCount,
    required this.lineSpacing,
    required List<double> lineYPositions,
    List<HeaderElement> headerElements = const [],
    List<VoiceLayout> voices = const [],
    List<BeamGroup> beamGroups = const [],
  })  : lineYPositions = List.unmodifiable(lineYPositions),
        headerElements = List.unmodifiable(headerElements),
        voices = List.unmodifiable(voices),
        beamGroups = List.unmodifiable(beamGroups);
}

/// Immutable layout geometry for one [MasterBar] column across all active tracks/staves.
class MeasureLayout {
  final MasterBar masterBar;
  final int masterBarIndex;
  final NbRect bounds;
  final NbRect contentBounds;
  final double beatAreaStartX;
  final int totalTicks;
  final List<StaffLayout> staves;
  final List<HeaderElement> markers;

  MeasureLayout({
    required this.masterBar,
    required this.masterBarIndex,
    required this.bounds,
    required this.contentBounds,
    required this.beatAreaStartX,
    required this.totalTicks,
    List<StaffLayout> staves = const [],
    List<HeaderElement> markers = const [],
  })  : staves = List.unmodifiable(staves),
        markers = List.unmodifiable(markers);
}

/// Immutable layout geometry for one horizontal row (system) of measures.
class SystemLayout {
  final int index;
  final NbRect bounds;
  final double accoladeWidth;
  final List<MeasureLayout> measures;

  SystemLayout({
    required this.index,
    required this.bounds,
    required this.accoladeWidth,
    List<MeasureLayout> measures = const [],
  }) : measures = List.unmodifiable(measures);
}

/// Result of a spatial hit-test query `(x, y)` on a [ScoreLayout].
class LayoutHitResult {
  final MasterBar masterBar;
  final Measure measure;
  final Staff staff;
  final Voice? voice;
  final Beat? beat;
  final Note? note;
  final SystemLayout systemLayout;
  final MeasureLayout measureLayout;
  final StaffLayout staffLayout;
  final BeatLayout? beatLayout;
  final NoteLayout? noteLayout;

  const LayoutHitResult({
    required this.masterBar,
    required this.measure,
    required this.staff,
    this.voice,
    this.beat,
    this.note,
    required this.systemLayout,
    required this.measureLayout,
    required this.staffLayout,
    this.beatLayout,
    this.noteLayout,
  });
}

/// Interpolated playback cursor coordinates for UI highlighting.
class CursorPosition {
  final double x;
  final double topY;
  final double bottomY;
  final int systemIndex;
  final int masterBarIndex;
  final BeatLayout? beat;

  const CursorPosition({
    required this.x,
    required this.topY,
    required this.bottomY,
    required this.systemIndex,
    required this.masterBarIndex,
    this.beat,
  });

  NbRect get rect => NbRect(x - 1.0, topY, 2.0, bottomY - topY);
}

/// Immutable root layout tree for a [Score], with O(log N) spatial hit-testing,
/// viewport culling, and O(1) playback cursor interpolation.
class ScoreLayout {
  final Score score;
  final NbLayoutConfig config;
  final NbSize totalSize;
  final List<SystemLayout> systems;

  final Map<int, ({int systemIndex, int measureIndex})> _masterBarIndex;

  ScoreLayout({
    required this.score,
    required this.config,
    required this.totalSize,
    required List<SystemLayout> systems,
  })  : systems = List.unmodifiable(systems),
        _masterBarIndex = _buildIndex(systems);

  static Map<int, ({int systemIndex, int measureIndex})> _buildIndex(
    List<SystemLayout> systems,
  ) {
    final map = <int, ({int systemIndex, int measureIndex})>{};
    for (var s = 0; s < systems.length; s++) {
      final measures = systems[s].measures;
      for (var m = 0; m < measures.length; m++) {
        map[measures[m].masterBarIndex] = (systemIndex: s, measureIndex: m);
      }
    }
    return Map.unmodifiable(map);
  }

  /// Binary searches for the [SystemLayout] intersecting [y].
  SystemLayout? systemAtY(double y) {
    var lo = 0;
    var hi = systems.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final sys = systems[mid];
      if (y < sys.bounds.top) {
        hi = mid - 1;
      } else if (y > sys.bounds.bottom) {
        lo = mid + 1;
      } else {
        return sys;
      }
    }
    return null;
  }

  /// Binary searches for the [MeasureLayout] intersecting [x] within [system].
  MeasureLayout? measureAtX(SystemLayout system, double x) {
    final measures = system.measures;
    var lo = 0;
    var hi = measures.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final m = measures[mid];
      if (x < m.bounds.left) {
        hi = mid - 1;
      } else if (x > m.bounds.right) {
        lo = mid + 1;
      } else {
        return m;
      }
    }
    return null;
  }

  /// Maps `(x, y)` coordinates back to exact [MasterBar], [Measure], [Beat], and [Note].
  LayoutHitResult? hitTest(double x, double y) {
    final sys = systemAtY(y);
    if (sys == null) return null;

    final measureLayout = measureAtX(sys, x);
    if (measureLayout == null || measureLayout.staves.isEmpty) return null;

    StaffLayout? hitStaff;
    for (final s in measureLayout.staves) {
      if (y >= s.bounds.top && y <= s.bounds.bottom) {
        hitStaff = s;
        break;
      }
    }
    // Fallback to nearest vertical staff within the measure column.
    hitStaff ??= _nearestStaffY(measureLayout.staves, y);

    BeatLayout? hitBeat;
    Voice? hitVoice;
    NoteLayout? hitNote;

    // 1. Exact notehead / fret box hit check across voices of the hit staff.
    for (final v in hitStaff.voices) {
      for (final b in v.beats) {
        for (final g in b.graceBeats) {
          for (final n in g.notes) {
            if (n.bounds.contains(x, y)) {
              return LayoutHitResult(
                masterBar: measureLayout.masterBar,
                measure: hitStaff.measure,
                staff: hitStaff.staff,
                voice: v.voice,
                beat: g.beat,
                note: n.note,
                systemLayout: sys,
                measureLayout: measureLayout,
                staffLayout: hitStaff,
                beatLayout: g,
                noteLayout: n,
              );
            }
          }
          if (g.hitBounds.contains(x, y)) {
            hitBeat = g;
            hitVoice = v.voice;
          }
        }
        for (final n in b.notes) {
          if (n.bounds.contains(x, y)) {
            return LayoutHitResult(
              masterBar: measureLayout.masterBar,
              measure: hitStaff.measure,
              staff: hitStaff.staff,
              voice: v.voice,
              beat: b.beat,
              note: n.note,
              systemLayout: sys,
              measureLayout: measureLayout,
              staffLayout: hitStaff,
              beatLayout: b,
              noteLayout: n,
            );
          }
        }
        if (hitBeat == null && b.hitBounds.contains(x, y)) {
          hitBeat = b;
          hitVoice = v.voice;
        }
      }
    }

    // 2. Fallback: nearest beat in the primary non-empty voice if inside beat area.
    if (hitBeat == null && hitStaff.voices.isNotEmpty) {
      for (final v in hitStaff.voices) {
        if (v.beats.isEmpty) continue;
        var bestDist = double.infinity;
        for (final b in v.beats) {
          final dist = (x - b.onTimeX).abs();
          if (dist < bestDist) {
            bestDist = dist;
            hitBeat = b;
            hitVoice = v.voice;
          }
        }
        if (hitBeat != null) break;
      }
    }

    // 3. Fallback: if clicking on beat column, pick closest note by Y if within bounds.
    if (hitBeat != null && hitBeat.notes.isNotEmpty) {
      for (final n in hitBeat.notes) {
        if (y >= n.bounds.top && y <= n.bounds.bottom) {
          hitNote = n;
          break;
        }
      }
    }

    return LayoutHitResult(
      masterBar: measureLayout.masterBar,
      measure: hitStaff.measure,
      staff: hitStaff.staff,
      voice: hitVoice,
      beat: hitBeat?.beat,
      note: hitNote?.note,
      systemLayout: sys,
      measureLayout: measureLayout,
      staffLayout: hitStaff,
      beatLayout: hitBeat,
      noteLayout: hitNote,
    );
  }

  static StaffLayout _nearestStaffY(List<StaffLayout> staves, double y) {
    var best = staves.first;
    var bestDist = double.infinity;
    for (final s in staves) {
      final dist = y < s.bounds.top
          ? s.bounds.top - y
          : (y > s.bounds.bottom ? y - s.bounds.bottom : 0.0);
      if (dist < bestDist) {
        bestDist = dist;
        best = s;
      }
    }
    return best;
  }

  MasterBar? masterBarAt(double x, double y) => hitTest(x, y)?.masterBar;
  BeatLayout? beatAt(double x, double y) => hitTest(x, y)?.beatLayout;
  NoteLayout? noteAt(double x, double y) => hitTest(x, y)?.noteLayout;

  /// Returns the [MeasureLayout] for [masterBarIndex] in O(1), or null if absent.
  MeasureLayout? findMeasure(int masterBarIndex) {
    final loc = _masterBarIndex[masterBarIndex];
    if (loc == null) return null;
    return systems[loc.systemIndex].measures[loc.measureIndex];
  }

  /// Interpolates playback cursor X/Y along the beat timeline at [tickOffsetInBar]
  /// within [masterBarIndex].
  CursorPosition? cursorAtTick(
    int masterBarIndex,
    double tickOffsetInBar, {
    int trackIndex = 0,
    int voiceIndex = 0,
  }) {
    final loc = _masterBarIndex[masterBarIndex];
    if (loc == null) return null;
    final system = systems[loc.systemIndex];
    final measure = system.measures[loc.measureIndex];

    final staff = measure.staves.firstWhere(
      (s) => s.trackIndex == trackIndex && s.voices.isNotEmpty,
      orElse: () => measure.staves.firstWhere(
        (s) => s.voices.isNotEmpty,
        orElse: () => measure.staves.first,
      ),
    );
    if (staff.voices.isEmpty) {
      return CursorPosition(
        x: measure.beatAreaStartX,
        topY: measure.bounds.top,
        bottomY: measure.bounds.bottom,
        systemIndex: loc.systemIndex,
        masterBarIndex: masterBarIndex,
      );
    }

    final voice = voiceIndex < staff.voices.length
        ? staff.voices[voiceIndex]
        : staff.voices.first;
    final beats = voice.beats;
    if (beats.isEmpty) {
      return CursorPosition(
        x: measure.beatAreaStartX,
        topY: measure.bounds.top,
        bottomY: measure.bounds.bottom,
        systemIndex: loc.systemIndex,
        masterBarIndex: masterBarIndex,
      );
    }

    var idx = 0;
    for (var i = 0; i < beats.length; i++) {
      if (beats[i].startTick <= tickOffsetInBar) {
        idx = i;
      } else {
        break;
      }
    }

    final current = beats[idx];
    final nextX = idx + 1 < beats.length
        ? beats[idx + 1].onTimeX
        : measure.contentBounds.right;
    final spanTicks = idx + 1 < beats.length
        ? (beats[idx + 1].startTick - current.startTick).toDouble()
        : mathMax(current.durationTicks.toDouble(), 1.0);
    final t = ((tickOffsetInBar - current.startTick) / spanTicks).clamp(0.0, 1.0);
    final x = current.onTimeX + (nextX - current.onTimeX) * t;

    return CursorPosition(
      x: x,
      topY: measure.bounds.top,
      bottomY: measure.bounds.bottom,
      systemIndex: loc.systemIndex,
      masterBarIndex: masterBarIndex,
      beat: current,
    );
  }

  /// Interpolates playback cursor X/Y for a specific [beatIndex] and [progress] in `[0, 1]`.
  CursorPosition? cursorAt(
    int masterBarIndex,
    int beatIndex, {
    int trackIndex = 0,
    int voiceIndex = 0,
    double progress = 0.0,
  }) {
    final loc = _masterBarIndex[masterBarIndex];
    if (loc == null) return null;
    final system = systems[loc.systemIndex];
    final measure = system.measures[loc.measureIndex];
    if (measure.staves.isEmpty) return null;

    final staff = measure.staves.firstWhere(
      (s) => s.trackIndex == trackIndex && s.voices.isNotEmpty,
      orElse: () => measure.staves.first,
    );
    if (staff.voices.isEmpty) return null;
    final voice = voiceIndex < staff.voices.length
        ? staff.voices[voiceIndex]
        : staff.voices.first;
    if (voice.beats.isEmpty) return null;

    final clampedIdx = beatIndex.clamp(0, voice.beats.length - 1);
    final current = voice.beats[clampedIdx];
    final nextX = clampedIdx + 1 < voice.beats.length
        ? voice.beats[clampedIdx + 1].onTimeX
        : measure.contentBounds.right;
    final t = progress.clamp(0.0, 1.0);
    final x = current.onTimeX + (nextX - current.onTimeX) * t;

    return CursorPosition(
      x: x,
      topY: measure.bounds.top,
      bottomY: measure.bounds.bottom,
      systemIndex: loc.systemIndex,
      masterBarIndex: masterBarIndex,
      beat: current,
    );
  }

  /// Returns systems intersecting [viewport] using binary search on Y bounds.
  List<SystemLayout> visibleSystems(NbRect viewport) {
    if (systems.isEmpty) return const [];
    // Find first system with bottom >= viewport.top
    var lo = 0;
    var hi = systems.length - 1;
    var first = systems.length;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (systems[mid].bounds.bottom >= viewport.top) {
        first = mid;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    if (first >= systems.length) return const [];
    final out = <SystemLayout>[];
    for (var i = first; i < systems.length; i++) {
      final sys = systems[i];
      if (sys.bounds.top > viewport.bottom) break;
      if (sys.bounds.overlaps(viewport)) out.add(sys);
    }
    return out;
  }

  /// Returns measures intersecting [viewport] across visible systems.
  List<MeasureLayout> visibleMeasures(NbRect viewport) {
    final out = <MeasureLayout>[];
    for (final sys in visibleSystems(viewport)) {
      for (final m in sys.measures) {
        if (m.bounds.left > viewport.right) break;
        if (m.bounds.overlaps(viewport)) out.add(m);
      }
    }
    return out;
  }

  static double mathMax(double a, double b) => a > b ? a : b;
}
