import 'dart:math' as math;

import '../model/beat.dart';
import '../model/enums.dart';
import '../model/measure.dart';
import '../model/note.dart';
import '../model/score.dart';
import '../model/track.dart';
import '../model/voice.dart';
import 'bar_layouting_info.dart';
import 'geometry.dart';
import 'layout_config.dart';
import 'layout_result.dart';

/// Pure Dart score layout engine computing immutable 2D coordinates, spacing,
/// wrapping, beaming, staff stacking, and hit-test trees for [Score].
class ScoreLayoutEngine {
  static const double _noteHeadWidth = 10.5;
  static const double _accidentalWidth = 8.0;
  static const double _accidentalGap = 2.0;
  static const double _dotWidth = 5.0;
  static const double _graceScale = 0.72;
  static const double _stemThickness = 1.5;
  static const double _beamThickness = 4.5;
  static const double _beamSpacing = 2.5;
  static const double _clefWidth = 22.0;
  static const double _tabClefWidth = 18.0;
  static const double _timeSigWidth = 18.0;
  static const double _keyAccidentalWidth = 8.5;
  static const double _repeatSignWidth = 10.0;
  static const double _barLineWidth = 3.0;
  static const double _preBeatPadding = 6.0;
  static const double _postBeatPadding = 6.0;
  static const double _staffGap = 14.0;
  static const double _trackGap = 20.0;
  static const double _systemGap = 22.0;
  static const double _bendWidth = 14.0;
  static const double _slideWidth = 10.0;
  static const double _articulationHeight = 10.0;

  static const List<int> _degreeSemitones = [0, 2, 4, 5, 7, 9, 11];
  static const List<int> _sharpKsOrder = [3, 0, 4, 1, 5, 2, 6]; // F C G D A E B
  static const List<int> _flatKsOrder = [6, 2, 5, 1, 4, 0, 3]; // B E A D G C F

  static const List<({int degree, int offset})> _sharpPreferred = [
    (degree: 0, offset: 0), // C
    (degree: 0, offset: 1), // C#
    (degree: 1, offset: 0), // D
    (degree: 1, offset: 1), // D#
    (degree: 2, offset: 0), // E
    (degree: 3, offset: 0), // F
    (degree: 3, offset: 1), // F#
    (degree: 4, offset: 0), // G
    (degree: 4, offset: 1), // G#
    (degree: 5, offset: 0), // A
    (degree: 5, offset: 1), // A#
    (degree: 6, offset: 0), // B
  ];

  static const List<({int degree, int offset})> _flatPreferred = [
    (degree: 0, offset: 0), // C
    (degree: 1, offset: -1), // Db
    (degree: 1, offset: 0), // D
    (degree: 2, offset: -1), // Eb
    (degree: 2, offset: 0), // E
    (degree: 3, offset: 0), // F
    (degree: 4, offset: -1), // Gb
    (degree: 4, offset: 0), // G
    (degree: 5, offset: -1), // Ab
    (degree: 5, offset: 0), // A
    (degree: 6, offset: -1), // Bb
    (degree: 6, offset: 0), // B
  ];

  /// Computes a full immutable [ScoreLayout] for [score] using [config].
  static ScoreLayout compute(
    Score score, [
    NbLayoutConfig config = const NbLayoutConfig(),
  ]) {
    final activeTracks = _resolveTracks(score, config);
    final masterBars = score.masterBars;
    if (activeTracks.isEmpty || masterBars.isEmpty) {
      final scale = config.scale;
      return ScoreLayout(
        score: score,
        config: config,
        totalSize: NbSize(
          config.padding.horizontal * scale,
          config.padding.vertical * scale,
        ),
        systems: const [],
      );
    }

    final staffSpecs = _resolveStaffSpecs(activeTracks, config);
    if (staffSpecs.isEmpty) {
      final scale = config.scale;
      return ScoreLayout(
        score: score,
        config: config,
        totalSize: NbSize(
          config.padding.horizontal * scale,
          config.padding.vertical * scale,
        ),
        systems: const [],
      );
    }

    // 1. Pre-pass: inspect every MasterBar across all active staves/voices.
    final barPlans = <_MasterBarPlan>[];
    for (var mbIdx = 0; mbIdx < masterBars.length; mbIdx++) {
      barPlans.add(
        _buildMasterBarPlan(
          score: score,
          masterBar: masterBars[mbIdx],
          mbIndex: mbIdx,
          staffSpecs: staffSpecs,
          config: config,
        ),
      );
    }

    // 2. Partition MasterBars into systems (Page wrapping vs Horizontal single-row).
    final accoladeWidth = activeTracks.length > 1 ? 14.0 : 0.0;
    final systemBuckets = _wrapSystems(
      barPlans: barPlans,
      config: config,
      accoladeWidth: accoladeWidth,
    );

    // 3. Reconcile system-wide minDuration, justify widths, and emit geometry.
    final scale = config.scale;
    final systems = <SystemLayout>[];
    var currentY = config.padding.top;
    var maxRight = config.padding.horizontal;

    for (var sysIdx = 0; sysIdx < systemBuckets.length; sysIdx++) {
      final bucket = systemBuckets[sysIdx];
      final isLastSystem = sysIdx == systemBuckets.length - 1;

      final builtSystem = _finalizeSystem(
        sysIndex: sysIdx,
        plans: bucket.plans,
        isFull: bucket.isFull,
        isLastSystem: isLastSystem,
        staffSpecs: staffSpecs,
        config: config,
        accoladeWidth: accoladeWidth,
        startX: config.padding.left,
        startY: currentY,
      );

      systems.add(builtSystem);
      currentY = (builtSystem.bounds.bottom / scale) + _systemGap;
      maxRight = math.max(maxRight, builtSystem.bounds.right / scale + config.padding.right);
    }

    final totalHeightLogical = systems.isEmpty
        ? config.padding.vertical
        : (systems.last.bounds.bottom / scale) + config.padding.bottom;
    final totalWidthLogical = config.mode == LayoutMode.page
        ? math.max(config.viewportWidth / scale, maxRight)
        : maxRight;

    return ScoreLayout(
      score: score,
      config: config,
      totalSize: NbSize(totalWidthLogical * scale, totalHeightLogical * scale),
      systems: systems,
    );
  }

  static List<Track> _resolveTracks(Score score, NbLayoutConfig config) {
    final indices = config.activeTrackIndices;
    if (indices == null) {
      return score.tracks;
    }
    final out = <Track>[];
    for (final idx in indices) {
      if (idx >= 0 && idx < score.tracks.length) {
        out.add(score.tracks[idx]);
      }
    }
    return out;
  }

  static List<_StaffSpec> _resolveStaffSpecs(
    List<Track> tracks,
    NbLayoutConfig config,
  ) {
    final specs = <_StaffSpec>[];
    for (final track in tracks) {
      for (final staff in track.staves) {
        final showScore = switch (config.staveDisplayMode) {
          StaveDisplayMode.scoreOnly => true,
          StaveDisplayMode.scoreAndTab => true,
          StaveDisplayMode.tabOnly => false,
        };
        final showTab = switch (config.staveDisplayMode) {
          StaveDisplayMode.tabOnly => true,
          StaveDisplayMode.scoreAndTab => !staff.isPercussion,
          StaveDisplayMode.scoreOnly => false,
        };
        if (showScore) {
          specs.add(_StaffSpec(
            track: track,
            staff: staff,
            kind: StaffKind.standard,
            lineCount: 5,
            lineSpacing: config.oneStaffSpace,
          ));
        }
        if (showTab) {
          final strings = staff.stringTuning.length > 0
              ? staff.stringTuning.length
              : 6;
          specs.add(_StaffSpec(
            track: track,
            staff: staff,
            kind: StaffKind.tablature,
            lineCount: strings,
            lineSpacing: config.tabLineSpacing,
          ));
        }
      }
    }
    return specs;
  }

  static _MasterBarPlan _buildMasterBarPlan({
    required Score score,
    required MasterBar masterBar,
    required int mbIndex,
    required List<_StaffSpec> staffSpecs,
    required NbLayoutConfig config,
  }) {
    final barInfo = BarLayoutingInfo(spacingRatio: config.spacingRatio);
    final staffPlans = <_StaffMeasurePlan>[];
    var maxPreOverhead = 0.0;
    var maxPostOverhead = 0.0;
    var totalTicks = _masterBarExpectedTicks(masterBar);

    for (final spec in staffSpecs) {
      final measure = mbIndex < spec.staff.measures.length
          ? spec.staff.measures[mbIndex]
          : Measure(
              staff: spec.staff,
              index: mbIndex,
              clef: spec.staff.clef,
              keySignature: masterBar.keySignature,
              keySignatureType: masterBar.keySignatureType,
              masterBar: masterBar,
            );
      final prevMeasure = mbIndex > 0 && mbIndex - 1 < spec.staff.measures.length
          ? spec.staff.measures[mbIndex - 1]
          : null;
      final prevMasterBar = mbIndex > 0 ? score.masterBars[mbIndex - 1] : null;

      final voicePlans = <_VoicePlan>[];
      final activeAccidentals = <int, int>{};

      for (final voice in measure.voices) {
        if (voice.isEmpty && measure.voices.length > 1) continue;
        var currentTick = 0;
        final beatPlans = <_BeatPlan>[];

        for (final beat in voice.beats) {
          final durationTicks = BarLayoutingInfo.computeBeatDisplayTicks(beat);
          final roundedDur = durationTicks.round().clamp(1, 1 << 20);

          final gracePlans = <_GracePlan>[];
          var totalGraceWidth = 0.0;
          for (final g in beat.graceBeats) {
            final gPlan = _planBeatNotes(
              staff: spec.staff,
              measure: measure,
              beat: g,
              kind: spec.kind,
              lineCount: spec.lineCount,
              activeAccidentals: activeAccidentals,
              isGrace: true,
              config: config,
            );
            final gPre = gPlan.preWidth;
            final gPost = gPlan.postWidth;
            gracePlans.add(_GracePlan(
              beat: g,
              notePlan: gPlan,
              preWidth: gPre,
              postWidth: gPost,
            ));
            totalGraceWidth += gPre + gPost;
          }

          final notePlan = _planBeatNotes(
            staff: spec.staff,
            measure: measure,
            beat: beat,
            kind: spec.kind,
            lineCount: spec.lineCount,
            activeAccidentals: activeAccidentals,
            isGrace: false,
            config: config,
          );

          barInfo.addSpring(
            currentTick,
            durationTicks,
            totalGraceWidth,
            notePlan.preWidth,
            notePlan.postWidth,
          );

          beatPlans.add(_BeatPlan(
            beat: beat,
            startTick: currentTick,
            durationTicks: roundedDur,
            gracePlans: gracePlans,
            notePlan: notePlan,
          ));

          currentTick += roundedDur;
        }

        if (currentTick > totalTicks) {
          totalTicks = currentTick;
        }
        voicePlans.add(_VoicePlan(voice: voice, beats: beatPlans));
      }

      // Header widths (clef/key/time computed conditionally later for system-start clef too).
      final baseHeader = _measureHeaderWidths(
        masterBar: masterBar,
        prevMasterBar: prevMasterBar,
        measure: measure,
        prevMeasure: prevMeasure,
        kind: spec.kind,
        isFirstOfSystem: false,
      );
      if (baseHeader.preOverhead > maxPreOverhead) {
        maxPreOverhead = baseHeader.preOverhead;
      }
      if (baseHeader.postOverhead > maxPostOverhead) {
        maxPostOverhead = baseHeader.postOverhead;
      }

      staffPlans.add(_StaffMeasurePlan(
        spec: spec,
        measure: measure,
        prevMeasure: prevMeasure,
        voices: voicePlans,
      ));
    }

    barInfo.finish();
    final naturalForce = math.max(config.stretchForce, barInfo.minStretchForce);
    final naturalVoiceWidth = barInfo.springs.isEmpty
        ? 48.0
        : barInfo.calculateVoiceWidth(naturalForce);

    return _MasterBarPlan(
      masterBar: masterBar,
      index: mbIndex,
      prevMasterBar: mbIndex > 0 ? score.masterBars[mbIndex - 1] : null,
      barInfo: barInfo,
      staffPlans: staffPlans,
      naturalVoiceWidth: naturalVoiceWidth,
      fixedOverhead: maxPreOverhead + maxPostOverhead,
      totalTicks: totalTicks,
    );
  }

  static int _masterBarExpectedTicks(MasterBar mb) {
    final den = mb.timeSignatureDenominator <= 0 ? 4 : mb.timeSignatureDenominator;
    final num = mb.timeSignatureNumerator <= 0 ? 4 : mb.timeSignatureNumerator;
    return ((3840 * num) / den).round();
  }

  static _BeatNotesPlan _planBeatNotes({
    required Staff staff,
    required Measure measure,
    required Beat beat,
    required StaffKind kind,
    required int lineCount,
    required Map<int, int> activeAccidentals,
    required bool isGrace,
    required NbLayoutConfig config,
  }) {
    final scale = isGrace ? _graceScale : 1.0;
    final plannedNotes = <_PlannedNote>[];
    var preWidth = 2.0 * scale;
    var postWidth = (_noteHeadWidth + 4.0) * scale;
    var minStep = 1000;
    var maxStep = -1000;

    if (beat.dots > 0) {
      postWidth += beat.dots * _dotWidth * scale;
    }

    if (kind == StaffKind.standard) {
      // Compute MIDI pitch, diatonic step, accidental, and ledger lines.
      final accidentalNotes = <({int index, int step})>[];

      for (var i = 0; i < beat.notes.length; i++) {
        final note = beat.notes[i];
        final midi = _noteMidiPitch(staff, note);
        final spelling = _resolveSpelling(measure.keySignature, midi);
        final step = _calculateNoteSteps(measure.clef, spelling);
        final acc = _resolveAccidental(
          keySignature: measure.keySignature,
          step: step,
          spelling: spelling,
          note: note,
          beatIndex: beat.index,
          activeAccidentals: activeAccidentals,
        );
        if (step < minStep) minStep = step;
        if (step > maxStep) maxStep = step;

        final headW = _noteHeadWidth * scale;
        if (headW + 4.0 * scale > postWidth) {
          postWidth = headW + 4.0 * scale;
        }
        if (note.bendPoints.isNotEmpty) {
          postWidth = math.max(postWidth, headW + _bendWidth * scale);
        }
        if (note.slideOutType != SlideOutType.none) {
          postWidth = math.max(postWidth, headW + _slideWidth * scale);
        }
        if (note.slideInType != SlideInType.none) {
          preWidth = math.max(preWidth, _slideWidth * scale);
        }

        final idx = plannedNotes.length;
        plannedNotes.add(_PlannedNote(
          note: note,
          midiPitch: midi,
          staffLine: step,
          accidental: acc,
          accidentalColumn: 0,
          glyphWidth: headW,
          glyphHeight: config.oneStaffSpace * scale,
        ));
        if (acc != AccidentalKind.none) {
          accidentalNotes.add((index: idx, step: step));
        }
      }

      // Resolve accidental collision columns (rightmost column 0 closest to notehead).
      if (accidentalNotes.isNotEmpty) {
        accidentalNotes.sort((a, b) => a.step.compareTo(b.step));
        final colLastStep = <int>[];
        var maxCols = 0;
        for (final item in accidentalNotes) {
          var assignedCol = -1;
          for (var c = 0; c < colLastStep.length; c++) {
            if ((item.step - colLastStep[c]).abs() >= 5) {
              assignedCol = c;
              colLastStep[c] = item.step;
              break;
            }
          }
          if (assignedCol == -1) {
            assignedCol = colLastStep.length;
            colLastStep.add(item.step);
          }
          if (assignedCol + 1 > maxCols) maxCols = assignedCol + 1;
          final old = plannedNotes[item.index];
          plannedNotes[item.index] = old.withAccidentalColumn(assignedCol);
        }
        preWidth = math.max(
          preWidth,
          maxCols * (_accidentalWidth + _accidentalGap) * scale + 3.0 * scale,
        );
      }
    } else {
      // Tablature: fret number widths + slide/bend/articulation spacing.
      for (final note in beat.notes) {
        final line = (lineCount - note.string).clamp(0, lineCount - 1);
        final midi = _noteMidiPitch(staff, note);
        final text = note.isDead
            ? 'X'
            : (note.isGhost ? '(${note.fret})' : '${note.fret}');
        final glyphW = math.max(8.0, text.length * 6.5) * scale;
        var notePost = glyphW * 0.5 + 5.0 * scale;
        var notePre = glyphW * 0.5 + 2.0 * scale;

        if (note.bendPoints.isNotEmpty) {
          notePost += _bendWidth * scale;
        }
        if (note.slideOutType != SlideOutType.none) {
          notePost += _slideWidth * scale;
        }
        if (note.slideInType != SlideInType.none) {
          notePre += _slideWidth * scale;
        }

        if (notePre > preWidth) preWidth = notePre;
        if (notePost > postWidth) postWidth = notePost;
        if (line < minStep) minStep = line;
        if (line > maxStep) maxStep = line;

        plannedNotes.add(_PlannedNote(
          note: note,
          midiPitch: midi,
          staffLine: line,
          accidental: AccidentalKind.none,
          accidentalColumn: 0,
          glyphWidth: glyphW,
          glyphHeight: (config.tabLineSpacing - 2.0) * scale,
        ));
      }
    }

    return _BeatNotesPlan(
      notes: plannedNotes,
      preWidth: preWidth,
      postWidth: postWidth,
      minStep: minStep,
      maxStep: maxStep,
    );
  }

  static int _noteMidiPitch(Staff staff, Note note) {
    if (staff.isPercussion) return 60 + note.fret;
    final tunings = staff.stringTuning.tunings;
    if (tunings.isEmpty) return 40 + note.fret;
    final s = note.string.clamp(1, tunings.length);
    final openMidi = tunings.first >= tunings.last
        ? tunings[tunings.length - s]
        : tunings[s - 1];
    return openMidi + staff.capo + note.fret + staff.displayTranspositionPitch;
  }

  static ({int degree, int offset, int octave}) _resolveSpelling(
    int keySignature,
    int midiPitch,
  ) {
    final chroma = ((midiPitch % 12) + 12) % 12;
    final ks = keySignature.clamp(-7, 7);
    final preferred = ks < 0 ? _flatPreferred[chroma] : _sharpPreferred[chroma];

    // Check if key signature naturally alters this chroma's diatonic degree.
    var chosen = preferred;
    if (ks > 0) {
      for (var i = 0; i < ks; i++) {
        final deg = _sharpKsOrder[i];
        if ((_degreeSemitones[deg] + 1) % 12 == chroma) {
          chosen = (degree: deg, offset: 1);
          break;
        }
      }
    } else if (ks < 0) {
      for (var i = 0; i < -ks; i++) {
        final deg = _flatKsOrder[i];
        if ((_degreeSemitones[deg] + 11) % 12 == chroma) {
          chosen = (degree: deg, offset: -1);
          break;
        }
      }
    }

    final baseSemi = _degreeSemitones[chosen.degree] + chosen.offset;
    final octave = ((midiPitch - baseSemi) / 12.0).floor() - 1;
    return (degree: chosen.degree, offset: chosen.offset, octave: octave);
  }

  static int _calculateNoteSteps(
    Clef clef,
    ({int degree, int offset, int octave}) spelling,
  ) {
    final baseSteps = switch (clef) {
      Clef.neutral => 38,
      Clef.g2 => 38,
      Clef.f4 => 26,
      Clef.c3 => 32,
      Clef.c4 => 30,
    };
    return baseSteps - spelling.octave * 7 - spelling.degree;
  }

  static AccidentalKind _resolveAccidental({
    required int keySignature,
    required int step,
    required ({int degree, int offset, int octave}) spelling,
    required Note note,
    required int beatIndex,
    required Map<int, int> activeAccidentals,
  }) {
    if (note.isTieDestination && beatIndex == 0) {
      return AccidentalKind.none;
    }

    final ks = keySignature.clamp(-7, 7);
    var ksOffset = 0;
    if (ks > 0) {
      for (var i = 0; i < ks; i++) {
        if (_sharpKsOrder[i] == spelling.degree) {
          ksOffset = 1;
          break;
        }
      }
    } else if (ks < 0) {
      for (var i = 0; i < -ks; i++) {
        if (_flatKsOrder[i] == spelling.degree) {
          ksOffset = -1;
          break;
        }
      }
    }

    final current = activeAccidentals[step];
    if (current == spelling.offset) {
      return AccidentalKind.none;
    }
    if (current == null && spelling.offset == ksOffset) {
      return AccidentalKind.none;
    }

    activeAccidentals[step] = spelling.offset;
    return switch (spelling.offset) {
      -2 => AccidentalKind.doubleFlat,
      -1 => AccidentalKind.flat,
      0 => AccidentalKind.natural,
      1 => AccidentalKind.sharp,
      2 => AccidentalKind.doubleSharp,
      _ => AccidentalKind.none,
    };
  }

  static _HeaderWidths _measureHeaderWidths({
    required MasterBar masterBar,
    required MasterBar? prevMasterBar,
    required Measure measure,
    required Measure? prevMeasure,
    required StaffKind kind,
    required bool isFirstOfSystem,
  }) {
    var pre = _preBeatPadding;
    var post = _postBeatPadding + _barLineWidth;

    if (masterBar.isRepeatStart) {
      pre += _repeatSignWidth;
    }
    if (masterBar.repeatCount > 0) {
      post += _repeatSignWidth;
    }

    final hasClef = isFirstOfSystem ||
        prevMeasure == null ||
        (kind == StaffKind.standard && measure.clef != prevMeasure.clef);
    if (hasClef) {
      pre += (kind == StaffKind.standard ? _clefWidth : _tabClefWidth) + 4.0;
    }

    final hasKeySig = kind == StaffKind.standard &&
        ((isFirstOfSystem && measure.keySignature != 0) ||
            (prevMeasure != null &&
                measure.keySignature != prevMeasure.keySignature) ||
            (prevMeasure == null && measure.keySignature != 0));
    if (hasKeySig) {
      final count = measure.keySignature == 0
          ? (prevMeasure?.keySignature.abs() ?? 0)
          : measure.keySignature.abs();
      if (count > 0) {
        pre += count * _keyAccidentalWidth + 6.0;
      }
    }

    final hasTimeSig = prevMasterBar == null ||
        masterBar.timeSignatureNumerator !=
            prevMasterBar.timeSignatureNumerator ||
        masterBar.timeSignatureDenominator !=
            prevMasterBar.timeSignatureDenominator;
    if (hasTimeSig) {
      pre += _timeSigWidth + 4.0;
    }

    return _HeaderWidths(
      preOverhead: pre,
      postOverhead: post,
      hasClef: hasClef,
      hasKeySig: hasKeySig,
      hasTimeSig: hasTimeSig,
    );
  }

  static List<_SystemBucket> _wrapSystems({
    required List<_MasterBarPlan> barPlans,
    required NbLayoutConfig config,
    required double accoladeWidth,
  }) {
    if (config.mode == LayoutMode.horizontal) {
      return [
        _SystemBucket(plans: barPlans, isFull: false),
      ];
    }

    final maxSystemWidth = math.max(
      120.0,
      (config.viewportWidth / config.scale) - config.padding.horizontal,
    );
    final availableStaffWidth = math.max(80.0, maxSystemWidth - accoladeWidth);
    final fixedBarsPerRow = config.barsPerRow > 0 ? config.barsPerRow : -1;

    final buckets = <_SystemBucket>[];
    var currentPlans = <_MasterBarPlan>[];
    var currentWidth = 0.0;

    for (var i = 0; i < barPlans.length; i++) {
      final plan = barPlans[i];
      final isFirstInSystem = currentPlans.isEmpty;
      final firstSystemOverhead = isFirstInSystem
          ? _systemStartOverhead(plan)
          : plan.fixedOverhead;
      final barWidth = firstSystemOverhead + plan.naturalVoiceWidth;

      final exceedsWidth = !isFirstInSystem &&
          fixedBarsPerRow == -1 &&
          (currentWidth + barWidth > availableStaffWidth);
      final exceedsBarCount = !isFirstInSystem &&
          fixedBarsPerRow > 0 &&
          currentPlans.length >= fixedBarsPerRow;

      if (exceedsWidth || exceedsBarCount) {
        buckets.add(_SystemBucket(plans: currentPlans, isFull: true));
        currentPlans = [];
        currentWidth = 0.0;
        // Recompute width as first bar in new system (clef/key sig included).
        final newFirstWidth =
            _systemStartOverhead(plan) + plan.naturalVoiceWidth;
        currentPlans.add(plan);
        currentWidth += newFirstWidth;
      } else {
        currentPlans.add(plan);
        currentWidth += barWidth;
      }
    }

    if (currentPlans.isNotEmpty) {
      buckets.add(_SystemBucket(plans: currentPlans, isFull: false));
    }
    return buckets;
  }

  static double _systemStartOverhead(_MasterBarPlan plan) {
    var maxPre = 0.0;
    var maxPost = 0.0;
    for (final s in plan.staffPlans) {
      final h = _measureHeaderWidths(
        masterBar: plan.masterBar,
        prevMasterBar: plan.prevMasterBar,
        measure: s.measure,
        prevMeasure: s.prevMeasure,
        kind: s.spec.kind,
        isFirstOfSystem: true,
      );
      if (h.preOverhead > maxPre) maxPre = h.preOverhead;
      if (h.postOverhead > maxPost) maxPost = h.postOverhead;
    }
    return maxPre + maxPost;
  }

  static SystemLayout _finalizeSystem({
    required int sysIndex,
    required List<_MasterBarPlan> plans,
    required bool isFull,
    required bool isLastSystem,
    required List<_StaffSpec> staffSpecs,
    required NbLayoutConfig config,
    required double accoladeWidth,
    required double startX,
    required double startY,
  }) {
    final scale = config.scale;

    // 1. Reconcile system-wide minDuration across all bars in this system.
    var systemMinDuration = double.infinity;
    for (final p in plans) {
      if (p.barInfo.localMinDuration < systemMinDuration) {
        systemMinDuration = p.barInfo.localMinDuration;
      }
    }
    if (systemMinDuration.isFinite) {
      for (final p in plans) {
        if (p.barInfo.computedWithMinDuration > systemMinDuration) {
          p.barInfo.recomputeSpringConstants(systemMinDuration);
        }
      }
    }

    // 2. Compute per-bar headers (marking index 0 as firstOfSystem), fixed overhead, and natural content width.
    final perBarHeaders = <List<_HeaderWidths>>[];
    final perBarPreOverhead = <double>[];
    final perBarPostOverhead = <double>[];
    final perBarNaturalContent = <double>[];
    var totalFixedOverhead = 0.0;
    var totalNaturalContent = 0.0;

    for (var m = 0; m < plans.length; m++) {
      final plan = plans[m];
      final isFirst = m == 0;
      var maxPre = 0.0;
      var maxPost = 0.0;
      final staffHeaders = <_HeaderWidths>[];

      for (final sp in plan.staffPlans) {
        final h = _measureHeaderWidths(
          masterBar: plan.masterBar,
          prevMasterBar: plan.prevMasterBar,
          measure: sp.measure,
          prevMeasure: sp.prevMeasure,
          kind: sp.spec.kind,
          isFirstOfSystem: isFirst,
        );
        staffHeaders.add(h);
        if (h.preOverhead > maxPre) maxPre = h.preOverhead;
        if (h.postOverhead > maxPost) maxPost = h.postOverhead;
      }

      perBarHeaders.add(staffHeaders);
      perBarPreOverhead.add(maxPre);
      perBarPostOverhead.add(maxPost);
      totalFixedOverhead += maxPre + maxPost;

      final minForce = math.max(config.stretchForce, plan.barInfo.minStretchForce);
      final naturalVoiceW = plan.barInfo.springs.isEmpty
          ? 48.0
          : plan.barInfo.calculateVoiceWidth(minForce);
      perBarNaturalContent.add(naturalVoiceW);
      totalNaturalContent += naturalVoiceW;
    }

    // 3. Justify/fit bars horizontally in Page mode; keep natural width in Horizontal mode.
    final maxSystemWidth = (config.viewportWidth / scale) - config.padding.horizontal;
    final availableStaffWidth = math.max(80.0, maxSystemWidth - accoladeWidth);
    final naturalSystemStaffWidth = totalFixedOverhead + totalNaturalContent;

    var shouldJustify = false;
    if (config.mode == LayoutMode.page) {
      final overflows = naturalSystemStaffWidth > availableStaffWidth;
      final fillRatio = naturalSystemStaffWidth / availableStaffWidth;
      shouldJustify = isFull ||
          overflows ||
          (isLastSystem && fillRatio >= config.lastSystemFillThreshold);
    }

    final targetStaffWidth =
        shouldJustify ? availableStaffWidth : naturalSystemStaffWidth;
    final distributable = math.max(0.0, targetStaffWidth - totalFixedOverhead);

    final measureVoiceWidths = <double>[];
    final measureOnTimePositions = <Map<int, double>>[];
    for (var m = 0; m < plans.length; m++) {
      final plan = plans[m];
      final targetVoiceW = totalNaturalContent > 0
          ? distributable * (perBarNaturalContent[m] / totalNaturalContent)
          : distributable / plans.length;
      measureVoiceWidths.add(targetVoiceW);

      if (plan.barInfo.springs.isEmpty) {
        measureOnTimePositions.add(const {});
      } else {
        final force = math.max(
          plan.barInfo.spaceToForce(targetVoiceW),
          0.05,
        );
        measureOnTimePositions.add(plan.barInfo.buildOnTimePositions(force));
      }
    }

    // 4. First vertical pass: compute beam groups, stems, and per-staff vertical overflows across the system.
    final staffTopOverflows = List<double>.filled(staffSpecs.length, 0.0);
    final staffBottomOverflows = List<double>.filled(staffSpecs.length, 0.0);

    // Reserve space above the top staff for tempo & section markers if present in any bar.
    var hasTopMarker = false;
    for (final p in plans) {
      if ((p.index == 0 && p.masterBar.tempoAutomations.isEmpty) ||
          p.masterBar.tempoAutomations.isNotEmpty ||
          (p.masterBar.marker != null && p.masterBar.marker!.isNotEmpty) ||
          p.masterBar.alternateEndings != 0) {
        hasTopMarker = true;
        break;
      }
    }
    if (hasTopMarker) {
      staffTopOverflows[0] = math.max(staffTopOverflows[0], 18.0);
    }

    final staffMeasureGeometry = List.generate(
      plans.length,
      (_) => <_BeamAndStemResult>[],
    );

    for (var m = 0; m < plans.length; m++) {
      final plan = plans[m];
      final positions = measureOnTimePositions[m];
      final preOverhead = perBarPreOverhead[m];

      for (var s = 0; s < staffSpecs.length; s++) {
        final spec = staffSpecs[s];
        final sp = plan.staffPlans[s];
        final contentHeight = (spec.lineCount - 1) * spec.lineSpacing;

        final beamResult = _computeStaffBeamsAndOverflows(
          spec: spec,
          measure: sp.measure,
          voices: sp.voices,
          onTimePositions: positions,
          preOverhead: preOverhead,
          contentHeight: contentHeight,
          config: config,
        );
        staffMeasureGeometry[m].add(beamResult);
        if (beamResult.topOverflow > staffTopOverflows[s]) {
          staffTopOverflows[s] = beamResult.topOverflow;
        }
        if (beamResult.bottomOverflow > staffBottomOverflows[s]) {
          staffBottomOverflows[s] = beamResult.bottomOverflow;
        }
      }
    }

    // 5. Stack visible staves vertically (shared Y across all measures in the system).
    final staffTopY = List<double>.filled(staffSpecs.length, 0.0);
    final staffContentTopY = List<double>.filled(staffSpecs.length, 0.0);
    final staffBottomY = List<double>.filled(staffSpecs.length, 0.0);
    var yCursor = startY;

    for (var s = 0; s < staffSpecs.length; s++) {
      if (s > 0) {
        final sameTrack =
            staffSpecs[s].track.index == staffSpecs[s - 1].track.index;
        yCursor += sameTrack ? _staffGap : _trackGap;
      }
      final spec = staffSpecs[s];
      final contentHeight = (spec.lineCount - 1) * spec.lineSpacing;
      staffTopY[s] = yCursor;
      staffContentTopY[s] = yCursor + staffTopOverflows[s];
      yCursor = staffContentTopY[s] + contentHeight + staffBottomOverflows[s];
      staffBottomY[s] = yCursor;
    }

    final systemBottomY = yCursor;
    final systemHeight = systemBottomY - startY;

    // 6. Emit final scaled MeasureLayouts, StaffLayouts, VoiceLayouts, BeatLayouts, NoteLayouts, BeamGroups.
    final measures = <MeasureLayout>[];
    var barX = startX + accoladeWidth;

    for (var m = 0; m < plans.length; m++) {
      final plan = plans[m];
      final preOverhead = perBarPreOverhead[m];
      final postOverhead = perBarPostOverhead[m];
      final voiceWidth = measureVoiceWidths[m];
      final barWidth = preOverhead + voiceWidth + postOverhead;
      final beatAreaStartX = barX + preOverhead;
      final contentEndX = beatAreaStartX + voiceWidth;
      final positions = measureOnTimePositions[m];

      final builtStaves = <StaffLayout>[];
      for (var s = 0; s < staffSpecs.length; s++) {
        final spec = staffSpecs[s];
        final sp = plan.staffPlans[s];
        final headerFlags = perBarHeaders[m][s];
        final geom = staffMeasureGeometry[m][s];

        final contentTop = staffContentTopY[s];
        final contentHeight = (spec.lineCount - 1) * spec.lineSpacing;
        final lineYs = List<double>.generate(
          spec.lineCount,
          (line) => (contentTop + line * spec.lineSpacing) * scale,
        );

        final headerElements = _buildHeaderElements(
          masterBar: plan.masterBar,
          prevMasterBar: plan.prevMasterBar,
          measure: sp.measure,
          prevMeasure: sp.prevMeasure,
          kind: spec.kind,
          flags: headerFlags,
          barX: barX,
          barWidth: barWidth,
          contentTop: contentTop,
          contentHeight: contentHeight,
          lineSpacing: spec.lineSpacing,
          isLastMeasureOfScore: plan.index == staffSpecs.first.track.score!.masterBars.length - 1,
          scale: scale,
        );

        final builtVoices = _buildVoiceLayouts(
          spec: spec,
          sp: sp,
          positions: positions,
          beamResult: geom,
          barX: barX,
          beatAreaStartX: beatAreaStartX,
          contentEndX: contentEndX,
          contentTop: contentTop,
          staffTop: staffTopY[s],
          staffBottom: staffBottomY[s],
          config: config,
        );

        final allBeams = <BeamGroup>[
          for (final v in builtVoices) ...v.beamGroups,
        ];

        builtStaves.add(StaffLayout(
          staff: spec.staff,
          measure: sp.measure,
          trackIndex: spec.track.index,
          staffIndex: spec.staff.index,
          kind: spec.kind,
          bounds: NbRect(
            barX,
            staffTopY[s],
            barWidth,
            staffBottomY[s] - staffTopY[s],
          ).scale(scale),
          contentBounds: NbRect(
            beatAreaStartX,
            contentTop,
            voiceWidth,
            contentHeight,
          ).scale(scale),
          lineCount: spec.lineCount,
          lineSpacing: spec.lineSpacing * scale,
          lineYPositions: lineYs,
          headerElements: headerElements,
          voices: builtVoices,
          beamGroups: allBeams,
        ));
      }

      final markers = _buildMeasureMarkers(
        masterBar: plan.masterBar,
        mbIndex: plan.index,
        scoreTempo: staffSpecs.first.track.score?.tempo ?? 120,
        barX: barX,
        barWidth: barWidth,
        topY: startY,
        scale: scale,
      );

      measures.add(MeasureLayout(
        masterBar: plan.masterBar,
        masterBarIndex: plan.index,
        bounds: NbRect(barX, startY, barWidth, systemHeight).scale(scale),
        contentBounds:
            NbRect(beatAreaStartX, startY, voiceWidth, systemHeight).scale(scale),
        beatAreaStartX: beatAreaStartX * scale,
        totalTicks: plan.totalTicks,
        staves: builtStaves,
        markers: markers,
      ));

      barX += barWidth;
    }

    final totalSystemWidth = (barX - startX);
    return SystemLayout(
      index: sysIndex,
      bounds: NbRect(startX, startY, totalSystemWidth, systemHeight).scale(scale),
      accoladeWidth: accoladeWidth * scale,
      measures: measures,
    );
  }

  static _BeamAndStemResult _computeStaffBeamsAndOverflows({
    required _StaffSpec spec,
    required Measure measure,
    required List<_VoicePlan> voices,
    required Map<int, double> onTimePositions,
    required double preOverhead,
    required double contentHeight,
    required NbLayoutConfig config,
  }) {
    var topOverflow = 8.0;
    var bottomOverflow = 8.0;
    final voiceBeamPlans = <int, List<_BeamPlan>>{};
    final beatToStemInfo = <Beat, _StemPlan>{};

    final isMultiVoice = voices.length > 1;
    final stemLen = config.oneStaffSpace * 3.0;
    final isCompound = measure.timeSignatureDenominator == 8 &&
        measure.timeSignatureNumerator % 3 == 0 &&
        measure.timeSignatureNumerator >= 6;
    final beatGroupSize = isCompound ? 1440 : 960;

    for (var vIdx = 0; vIdx < voices.length; vIdx++) {
      final vp = voices[vIdx];
      final beamPlans = <_BeamPlan>[];

      if (spec.kind == StaffKind.standard) {
        // Compute min/max steps for overflow (ledger lines).
        for (final bp in vp.beats) {
          if (bp.notePlan.notes.isNotEmpty) {
            final minS = bp.notePlan.minStep;
            final maxS = bp.notePlan.maxStep;
            if (minS < 0) {
              topOverflow = math.max(
                topOverflow,
                (-minS * 0.5) * spec.lineSpacing + 6.0,
              );
            }
            if (maxS > 8) {
              bottomOverflow = math.max(
                bottomOverflow,
                ((maxS - 8) * 0.5) * spec.lineSpacing + 6.0,
              );
            }
          }
        }

        // Group consecutive beamable beats.
        var i = 0;
        while (i < vp.beats.length) {
          final first = vp.beats[i];
          if (first.beat.isRest || !_hasStem(first.beat.duration)) {
            i++;
            continue;
          }
          if (!_canBeamDuration(first.beat.duration)) {
            final dir = _computeStemDirection(
              beats: [first],
              voiceIndex: vIdx,
              isMultiVoice: isMultiVoice,
            );
            final stem = _computeSingleStem(
              bp: first,
              dir: dir,
              lineSpacing: spec.lineSpacing,
              stemLen: stemLen,
              contentHeight: contentHeight,
            );
            beatToStemInfo[first.beat] = stem;
            if (stem.topY < 0) {
              topOverflow = math.max(topOverflow, -stem.topY + 4.0);
            }
            if (stem.bottomY > contentHeight) {
              bottomOverflow =
                  math.max(bottomOverflow, stem.bottomY - contentHeight + 4.0);
            }
            i++;
            continue;
          }

          final group = <_BeatPlan>[first];
          final firstBucket = first.startTick ~/ beatGroupSize;
          var j = i + 1;
          while (j < vp.beats.length) {
            final next = vp.beats[j];
            if (next.beat.isRest ||
                !_canBeamDuration(next.beat.duration) ||
                next.beat.tupletNumerator != first.beat.tupletNumerator ||
                next.beat.tupletDenominator != first.beat.tupletDenominator) {
              break;
            }
            final nextBucket = next.startTick ~/ beatGroupSize;
            if (nextBucket != firstBucket && first.beat.tupletNumerator == 1) {
              break;
            }
            group.add(next);
            j++;
          }

          final dir = _computeStemDirection(
            beats: group,
            voiceIndex: vIdx,
            isMultiVoice: isMultiVoice,
          );

          if (group.length == 1) {
            final flagExtra = _beamCountForDuration(first.beat.duration) * 3.0;
            final stem = _computeSingleStem(
              bp: first,
              dir: dir,
              lineSpacing: spec.lineSpacing,
              stemLen: stemLen + flagExtra,
              contentHeight: contentHeight,
              hasFlag: true,
            );
            beatToStemInfo[first.beat] = stem;
            if (stem.topY < 0) {
              topOverflow = math.max(topOverflow, -stem.topY + 4.0);
            }
            if (stem.bottomY > contentHeight) {
              bottomOverflow =
                  math.max(bottomOverflow, stem.bottomY - contentHeight + 4.0);
            }
          } else {
            var maxBeams = 1;
            for (final b in group) {
              final c = _beamCountForDuration(b.beat.duration);
              if (c > maxBeams) maxBeams = c;
            }
            final extraHeight = (maxBeams - 1) * (_beamThickness + _beamSpacing);
            final effectiveStemLen = stemLen + extraHeight;

            final firstX =
                preOverhead + (onTimePositions[group.first.startTick] ?? 0.0);
            final lastX =
                preOverhead + (onTimePositions[group.last.startTick] ?? 0.0);

            // Compute ideal endpoint stem Ys and clamp slope gently.
            var startTipY = _idealBeamTipY(
              bp: group.first,
              dir: dir,
              lineSpacing: spec.lineSpacing,
              stemLen: effectiveStemLen,
            );
            var endTipY = _idealBeamTipY(
              bp: group.last,
              dir: dir,
              lineSpacing: spec.lineSpacing,
              stemLen: effectiveStemLen,
            );

            final maxTilt = spec.lineSpacing;
            if ((endTipY - startTipY).abs() > maxTilt) {
              if (dir == BeamDirection.up) {
                if (startTipY < endTipY) {
                  endTipY = startTipY + maxTilt;
                } else {
                  startTipY = endTipY + maxTilt;
                }
              } else {
                if (startTipY > endTipY) {
                  endTipY = startTipY - maxTilt;
                } else {
                  startTipY = endTipY - maxTilt;
                }
              }
            }

            // Ensure no inner note head protrudes past the beam line.
            final dx = lastX - firstX;
            final slope = dx.abs() < 1e-6 ? 0.0 : (endTipY - startTipY) / dx;
            for (final b in group) {
              final bx =
                  preOverhead + (onTimePositions[b.startTick] ?? 0.0);
              final beamY = startTipY + slope * (bx - firstX);
              if (dir == BeamDirection.up) {
                final minHeadTop = (b.notePlan.minStep * 0.5) * spec.lineSpacing;
                final requiredTip = minHeadTop - effectiveStemLen;
                if (requiredTip < beamY) {
                  final delta = beamY - requiredTip;
                  startTipY -= delta;
                  endTipY -= delta;
                }
              } else {
                final maxHeadBot = (b.notePlan.maxStep * 0.5) * spec.lineSpacing;
                final requiredTip = maxHeadBot + effectiveStemLen;
                if (requiredTip > beamY) {
                  final delta = requiredTip - beamY;
                  startTipY += delta;
                  endTipY += delta;
                }
              }
            }

            final finalSlope =
                dx.abs() < 1e-6 ? 0.0 : (endTipY - startTipY) / dx;
            for (final b in group) {
              final bx =
                  preOverhead + (onTimePositions[b.startTick] ?? 0.0);
              final beamY = startTipY + finalSlope * (bx - firstX);
              final headTop = (b.notePlan.minStep * 0.5) * spec.lineSpacing;
              final headBot = (b.notePlan.maxStep * 0.5) * spec.lineSpacing;
              final stemX = dir == BeamDirection.up
                  ? bx + _noteHeadWidth * 0.5 - _stemThickness
                  : bx - _noteHeadWidth * 0.5;
              beatToStemInfo[b.beat] = _StemPlan(
                relX: stemX,
                topY: dir == BeamDirection.up ? beamY : headTop,
                bottomY: dir == BeamDirection.up ? headBot : beamY,
                direction: dir,
                hasFlag: false,
              );
            }

            final hasTuplet = group.first.beat.tupletNumerator != 1;
            final tupletPad = hasTuplet ? 12.0 : 0.0;
            final minBeamY = math.min(startTipY, endTipY);
            final maxBeamY = math.max(startTipY, endTipY);
            if (minBeamY - tupletPad < 0) {
              topOverflow = math.max(topOverflow, -(minBeamY - tupletPad) + 4.0);
            }
            if (maxBeamY + tupletPad > contentHeight) {
              bottomOverflow = math.max(
                bottomOverflow,
                (maxBeamY + tupletPad) - contentHeight + 4.0,
              );
            }

            beamPlans.add(_BeamPlan(
              voice: vp.voice,
              beats: group,
              direction: dir,
              startRelX: firstX +
                  (dir == BeamDirection.up
                      ? _noteHeadWidth * 0.5 - _stemThickness
                      : -_noteHeadWidth * 0.5),
              startRelY: startTipY,
              endRelX: lastX +
                  (dir == BeamDirection.up
                      ? _noteHeadWidth * 0.5 - _stemThickness
                      : -_noteHeadWidth * 0.5),
              endRelY: endTipY,
              slope: finalSlope,
              beamCount: maxBeams,
              hasTuplet: hasTuplet,
              tupletNumber: group.first.beat.tupletNumerator,
            ));
          }

          i = j;
        }
      } else {
        // Tablature: reserve top/bottom overflow for bends & articulations.
        for (final bp in vp.beats) {
          for (final n in bp.notePlan.notes) {
            if (n.note.bendPoints.isNotEmpty) {
              topOverflow = math.max(topOverflow, 18.0);
            }
            if (n.note.isPalmMute ||
                n.note.vibrato != VibratoType.none ||
                n.note.harmonicType != HarmonicType.none) {
              topOverflow = math.max(topOverflow, 14.0);
            }
          }
          if (bp.beat.tupletNumerator != 1) {
            bottomOverflow = math.max(bottomOverflow, 14.0);
          }
        }
      }

      voiceBeamPlans[vIdx] = beamPlans;
    }

    return _BeamAndStemResult(
      topOverflow: topOverflow,
      bottomOverflow: bottomOverflow,
      voiceBeamPlans: voiceBeamPlans,
      beatToStemInfo: beatToStemInfo,
    );
  }

  static bool _hasStem(DurationValue d) =>
      d != DurationValue.whole &&
      d != DurationValue.doubleWhole &&
      d != DurationValue.quadrupleWhole;

  static bool _canBeamDuration(DurationValue d) => switch (d) {
        DurationValue.eighth ||
        DurationValue.sixteenth ||
        DurationValue.thirtySecond ||
        DurationValue.sixtyFourth ||
        DurationValue.hundredTwentyEighth =>
          true,
        _ => false,
      };

  static int _beamCountForDuration(DurationValue d) => switch (d) {
        DurationValue.eighth => 1,
        DurationValue.sixteenth => 2,
        DurationValue.thirtySecond => 3,
        DurationValue.sixtyFourth => 4,
        DurationValue.hundredTwentyEighth => 5,
        _ => 0,
      };

  static BeamDirection _computeStemDirection({
    required List<_BeatPlan> beats,
    required int voiceIndex,
    required bool isMultiVoice,
  }) {
    if (isMultiVoice) {
      return voiceIndex == 0 ? BeamDirection.up : BeamDirection.down;
    }
    var minStep = 1000;
    var maxStep = -1000;
    for (final b in beats) {
      if (b.notePlan.notes.isEmpty) continue;
      if (b.notePlan.minStep < minStep) minStep = b.notePlan.minStep;
      if (b.notePlan.maxStep > maxStep) maxStep = b.notePlan.maxStep;
    }
    if (minStep > maxStep) return BeamDirection.up;
    final avgStep = (minStep + maxStep) * 0.5;
    // Middle line of 5-line staff is step 4; below/on middle line -> stem up.
    return avgStep >= 4.0 ? BeamDirection.up : BeamDirection.down;
  }

  static double _idealBeamTipY({
    required _BeatPlan bp,
    required BeamDirection dir,
    required double lineSpacing,
    required double stemLen,
  }) {
    if (dir == BeamDirection.up) {
      final topHeadY = (bp.notePlan.minStep * 0.5) * lineSpacing;
      return math.min(topHeadY - stemLen, 2.0 * lineSpacing);
    } else {
      final botHeadY = (bp.notePlan.maxStep * 0.5) * lineSpacing;
      return math.max(botHeadY + stemLen, 2.0 * lineSpacing);
    }
  }

  static _StemPlan _computeSingleStem({
    required _BeatPlan bp,
    required BeamDirection dir,
    required double lineSpacing,
    required double stemLen,
    required double contentHeight,
    bool hasFlag = false,
  }) {
    final headTop = (bp.notePlan.minStep * 0.5) * lineSpacing;
    final headBot = (bp.notePlan.maxStep * 0.5) * lineSpacing;
    final tipY = _idealBeamTipY(
      bp: bp,
      dir: dir,
      lineSpacing: lineSpacing,
      stemLen: stemLen,
    );
    return _StemPlan(
      relX: dir == BeamDirection.up
          ? _noteHeadWidth * 0.5 - _stemThickness
          : -_noteHeadWidth * 0.5,
      topY: dir == BeamDirection.up ? tipY : headTop,
      bottomY: dir == BeamDirection.up ? headBot : tipY,
      direction: dir,
      hasFlag: hasFlag,
    );
  }

  static List<HeaderElement> _buildHeaderElements({
    required MasterBar masterBar,
    required MasterBar? prevMasterBar,
    required Measure measure,
    required Measure? prevMeasure,
    required StaffKind kind,
    required _HeaderWidths flags,
    required double barX,
    required double barWidth,
    required double contentTop,
    required double contentHeight,
    required double lineSpacing,
    required bool isLastMeasureOfScore,
    required double scale,
  }) {
    final elements = <HeaderElement>[];
    var cursorX = barX + _preBeatPadding;

    if (masterBar.isRepeatStart) {
      elements.add(HeaderElement(
        kind: HeaderElementKind.repeatStart,
        bounds: NbRect(cursorX, contentTop, _repeatSignWidth, contentHeight)
            .scale(scale),
      ));
      cursorX += _repeatSignWidth;
    }

    if (flags.hasClef) {
      final w = kind == StaffKind.standard ? _clefWidth : _tabClefWidth;
      elements.add(HeaderElement(
        kind: HeaderElementKind.clef,
        bounds: NbRect(
          cursorX,
          contentTop - (kind == StaffKind.standard ? lineSpacing : 0.0),
          w,
          contentHeight + (kind == StaffKind.standard ? lineSpacing * 2.0 : 0.0),
        ).scale(scale),
        clef: measure.clef,
        label: kind == StaffKind.tablature ? 'TAB' : null,
      ));
      cursorX += w + 4.0;
    }

    if (flags.hasKeySig) {
      final count = measure.keySignature == 0
          ? (prevMeasure?.keySignature.abs() ?? 0)
          : measure.keySignature.abs();
      if (count > 0) {
        final w = count * _keyAccidentalWidth;
        elements.add(HeaderElement(
          kind: HeaderElementKind.keySignature,
          bounds: NbRect(
            cursorX,
            contentTop - lineSpacing,
            w,
            contentHeight + lineSpacing * 2.0,
          ).scale(scale),
          value: measure.keySignature,
          accidentalCount: count,
        ));
        cursorX += w + 6.0;
      }
    }

    if (flags.hasTimeSig) {
      elements.add(HeaderElement(
        kind: HeaderElementKind.timeSignature,
        bounds: NbRect(cursorX, contentTop, _timeSigWidth, contentHeight)
            .scale(scale),
        value: masterBar.timeSignatureNumerator,
        secondaryValue: masterBar.timeSignatureDenominator,
      ));
    }

    // Right barline / repeat end.
    final rightX = barX + barWidth - _barLineWidth;
    if (masterBar.repeatCount > 0) {
      elements.add(HeaderElement(
        kind: HeaderElementKind.repeatEnd,
        bounds: NbRect(
          rightX - _repeatSignWidth,
          contentTop,
          _repeatSignWidth,
          contentHeight,
        ).scale(scale),
        value: masterBar.repeatCount,
      ));
    } else {
      elements.add(HeaderElement(
        kind: HeaderElementKind.barLine,
        bounds: NbRect(rightX, contentTop, _barLineWidth, contentHeight)
            .scale(scale),
        value: isLastMeasureOfScore || masterBar.isDoubleBar ? 2 : 1,
      ));
    }

    return elements;
  }

  static List<HeaderElement> _buildMeasureMarkers({
    required MasterBar masterBar,
    required int mbIndex,
    required int scoreTempo,
    required double barX,
    required double barWidth,
    required double topY,
    required double scale,
  }) {
    final markers = <HeaderElement>[];
    var markerX = barX + _preBeatPadding;

    if (masterBar.marker != null && masterBar.marker!.isNotEmpty) {
      final w = math.max(24.0, masterBar.marker!.length * 7.0);
      markers.add(HeaderElement(
        kind: HeaderElementKind.sectionMarker,
        bounds: NbRect(markerX, topY, w, 14.0).scale(scale),
        label: masterBar.marker,
      ));
      markerX += w + 8.0;
    }

    if (mbIndex == 0 || masterBar.tempoAutomations.isNotEmpty) {
      final tempoVal = masterBar.tempoAutomations.isNotEmpty
          ? masterBar.tempoAutomations.first.value.round()
          : scoreTempo;
      markers.add(HeaderElement(
        kind: HeaderElementKind.tempo,
        bounds: NbRect(markerX, topY, 44.0, 14.0).scale(scale),
        value: tempoVal,
        label: '♩=$tempoVal',
      ));
    }

    if (masterBar.alternateEndings != 0) {
      markers.add(HeaderElement(
        kind: HeaderElementKind.alternateEnding,
        bounds: NbRect(barX, topY, barWidth, 14.0).scale(scale),
        value: masterBar.alternateEndings,
      ));
    }

    return markers;
  }

  static List<VoiceLayout> _buildVoiceLayouts({
    required _StaffSpec spec,
    required _StaffMeasurePlan sp,
    required Map<int, double> positions,
    required _BeamAndStemResult beamResult,
    required double barX,
    required double beatAreaStartX,
    required double contentEndX,
    required double contentTop,
    required double staffTop,
    required double staffBottom,
    required NbLayoutConfig config,
  }) {
    final scale = config.scale;
    final staffHeight = staffBottom - staffTop;
    final voicesOut = <VoiceLayout>[];

    for (var vIdx = 0; vIdx < sp.voices.length; vIdx++) {
      final vp = sp.voices[vIdx];
      final beatsOut = <BeatLayout>[];

      for (var bIdx = 0; bIdx < vp.beats.length; bIdx++) {
        final bp = vp.beats[bIdx];
        final relX = positions[bp.startTick] ?? 0.0;
        final absX = beatAreaStartX + relX;

        final nextBeatX = bIdx + 1 < vp.beats.length
            ? beatAreaStartX + (positions[vp.beats[bIdx + 1].startTick] ?? relX)
            : contentEndX;
        final colLeft = bIdx == 0 ? beatAreaStartX : (absX - bp.notePlan.preWidth);
        final colRight = math.max(colLeft + 6.0, nextBeatX);

        // Grace beats placed sequentially immediately before main beat onTimeX.
        final graceOut = <BeatLayout>[];
        var gx = absX - bp.notePlan.preWidth;
        for (var gIdx = bp.gracePlans.length - 1; gIdx >= 0; gIdx--) {
          final gp = bp.gracePlans[gIdx];
          gx -= gp.postWidth;
          final gNotes = _buildNoteLayouts(
            spec: spec,
            notePlan: gp.notePlan,
            beatAbsX: gx,
            contentTop: contentTop,
            isGrace: true,
            config: config,
          );
          final gBounds = _unionNoteRects(
            gNotes,
            fallback: NbRect(gx - 4.0, contentTop, 8.0, spec.lineSpacing * 2)
                .scale(scale),
          );
          graceOut.insert(
            0,
            BeatLayout(
              beat: gp.beat,
              startTick: bp.startTick,
              durationTicks: 0,
              onTimeX: gx * scale,
              bounds: gBounds,
              hitBounds: NbRect(
                gx - gp.preWidth,
                staffTop,
                gp.preWidth + gp.postWidth,
                staffHeight,
              ).scale(scale),
              notes: gNotes,
            ),
          );
          gx -= gp.preWidth;
        }

        final noteLayouts = _buildNoteLayouts(
          spec: spec,
          notePlan: bp.notePlan,
          beatAbsX: absX,
          contentTop: contentTop,
          isGrace: false,
          config: config,
        );

        NbRect? stemBounds;
        NbRect? flagBounds;
        final stemPlan = beamResult.beatToStemInfo[bp.beat];
        if (stemPlan != null) {
          final stemAbsX = absX + stemPlan.relX;
          final stemTop = contentTop + stemPlan.topY;
          final stemH = math.max(1.0, stemPlan.bottomY - stemPlan.topY);
          stemBounds =
              NbRect(stemAbsX, stemTop, _stemThickness, stemH).scale(scale);
          if (stemPlan.hasFlag) {
            final fy = stemPlan.direction == BeamDirection.up
                ? stemTop
                : stemTop + stemH - 12.0;
            flagBounds = NbRect(stemAbsX, fy, 7.0, 12.0).scale(scale);
          }
        }

        final restY = contentTop + (spec.lineCount - 1) * spec.lineSpacing * 0.5;
        final beatVisualBounds = _unionNoteRects(
          noteLayouts,
          fallback: NbRect(
            absX - _noteHeadWidth * 0.5,
            restY - spec.lineSpacing * 0.5,
            _noteHeadWidth,
            spec.lineSpacing,
          ).scale(scale),
        );

        beatsOut.add(BeatLayout(
          beat: bp.beat,
          startTick: bp.startTick,
          durationTicks: bp.durationTicks,
          onTimeX: absX * scale,
          bounds: beatVisualBounds,
          hitBounds:
              NbRect(colLeft, staffTop, colRight - colLeft, staffHeight)
                  .scale(scale),
          stemBounds: stemBounds,
          flagBounds: flagBounds,
          graceBeats: graceOut,
          notes: noteLayouts,
        ));
      }

      // Build BeamGroup results for this voice.
      final beamGroupsOut = <BeamGroup>[];
      for (final bp in beamResult.voiceBeamPlans[vIdx] ?? const <_BeamPlan>[]) {
        final startPt = NbPoint(
          beatAreaStartX + bp.startRelX,
          contentTop + bp.startRelY,
        ).scale(scale);
        final endPt = NbPoint(
          beatAreaStartX + bp.endRelX,
          contentTop + bp.endRelY,
        ).scale(scale);
        final stemRects = <NbRect>[];
        for (final beatPlan in bp.beats) {
          final spInfo = beamResult.beatToStemInfo[beatPlan.beat];
          if (spInfo != null) {
            final absBeatX =
                beatAreaStartX + (positions[beatPlan.startTick] ?? 0.0);
            stemRects.add(NbRect(
              absBeatX + spInfo.relX,
              contentTop + spInfo.topY,
              _stemThickness,
              math.max(1.0, spInfo.bottomY - spInfo.topY),
            ).scale(scale));
          }
        }
        final minY = math.min(startPt.y, endPt.y);
        final maxY = math.max(startPt.y, endPt.y);
        final beamThickScaled =
            (bp.beamCount * _beamThickness + (bp.beamCount - 1) * _beamSpacing) *
                scale;
        final groupBounds = NbRect.fromLTRB(
          startPt.x,
          minY - (bp.direction == BeamDirection.up ? 0.0 : beamThickScaled),
          math.max(startPt.x + _stemThickness * scale, endPt.x),
          maxY + (bp.direction == BeamDirection.up ? beamThickScaled : 0.0),
        );

        NbRect? tupletBounds;
        if (bp.hasTuplet) {
          final midX = (startPt.x + endPt.x) * 0.5;
          final ty = bp.direction == BeamDirection.up
              ? minY - 12.0 * scale
              : maxY + 4.0 * scale;
          tupletBounds = NbRect(midX - 5.0 * scale, ty, 10.0 * scale, 10.0 * scale);
        }

        beamGroupsOut.add(BeamGroup(
          voice: bp.voice,
          beats: [for (final b in bp.beats) b.beat],
          direction: bp.direction,
          start: startPt,
          end: endPt,
          slope: bp.slope,
          beamCount: bp.beamCount,
          bounds: groupBounds,
          stemLines: stemRects,
          hasTuplet: bp.hasTuplet,
          tupletNumber: bp.tupletNumber,
          tupletBounds: tupletBounds,
        ));
      }

      voicesOut.add(VoiceLayout(
        voice: vp.voice,
        beats: beatsOut,
        beamGroups: beamGroupsOut,
      ));
    }

    return voicesOut;
  }

  static List<NoteLayout> _buildNoteLayouts({
    required _StaffSpec spec,
    required _BeatNotesPlan notePlan,
    required double beatAbsX,
    required double contentTop,
    required bool isGrace,
    required NbLayoutConfig config,
  }) {
    final scale = config.scale;
    final glyphScale = isGrace ? _graceScale : 1.0;
    final out = <NoteLayout>[];

    for (final pn in notePlan.notes) {
      final centerY = spec.kind == StaffKind.standard
          ? contentTop + (pn.staffLine * 0.5) * spec.lineSpacing
          : contentTop + pn.staffLine * spec.lineSpacing;

      final rectLogical = NbRect(
        beatAbsX - pn.glyphWidth * 0.5,
        centerY - pn.glyphHeight * 0.5,
        pn.glyphWidth,
        pn.glyphHeight,
      );

      NbRect? accidentalRect;
      if (pn.accidental != AccidentalKind.none) {
        final colOffset = (pn.accidentalColumn + 1) *
            (_accidentalWidth + _accidentalGap) *
            glyphScale;
        accidentalRect = NbRect(
          beatAbsX - pn.glyphWidth * 0.5 - colOffset,
          centerY - spec.lineSpacing * glyphScale,
          _accidentalWidth * glyphScale,
          spec.lineSpacing * 2.0 * glyphScale,
        ).scale(scale);
      }

      final ledgerLines = <NbRect>[];
      if (spec.kind == StaffKind.standard) {
        final ext = 3.0 * glyphScale;
        final lw = pn.glyphWidth + ext * 2.0;
        if (pn.staffLine <= -2) {
          for (var s = -2; s >= pn.staffLine; s -= 2) {
            final ly = contentTop + (s * 0.5) * spec.lineSpacing;
            ledgerLines.add(
              NbRect(beatAbsX - lw * 0.5, ly - 0.5, lw, 1.0).scale(scale),
            );
          }
        } else if (pn.staffLine >= 10) {
          for (var s = 10; s <= pn.staffLine; s += 2) {
            final ly = contentTop + (s * 0.5) * spec.lineSpacing;
            ledgerLines.add(
              NbRect(beatAbsX - lw * 0.5, ly - 0.5, lw, 1.0).scale(scale),
            );
          }
        }
      }

      NbRect? bendRect;
      if (pn.note.bendPoints.isNotEmpty) {
        bendRect = NbRect(
          rectLogical.right + 1.0,
          contentTop - 16.0,
          _bendWidth * glyphScale,
          (centerY - (contentTop - 16.0)).clamp(12.0, 80.0),
        ).scale(scale);
      }

      NbRect? slideRect;
      if (pn.note.slideOutType != SlideOutType.none) {
        slideRect = NbRect(
          rectLogical.right + 1.0,
          centerY - 3.0,
          _slideWidth * glyphScale,
          6.0,
        ).scale(scale);
      } else if (pn.note.slideInType != SlideInType.none) {
        slideRect = NbRect(
          rectLogical.left - _slideWidth * glyphScale - 1.0,
          centerY - 3.0,
          _slideWidth * glyphScale,
          6.0,
        ).scale(scale);
      }

      NbRect? articulationRect;
      if (pn.note.isPalmMute ||
          pn.note.vibrato != VibratoType.none ||
          pn.note.harmonicType != HarmonicType.none ||
          pn.note.isStaccato ||
          pn.note.accentuated != AccentuationType.none) {
        articulationRect = NbRect(
          rectLogical.left,
          contentTop - _articulationHeight - 2.0,
          rectLogical.width,
          _articulationHeight,
        ).scale(scale);
      }

      out.add(NoteLayout(
        note: pn.note,
        bounds: rectLogical.scale(scale),
        staffLine: pn.staffLine,
        midiPitch: pn.midiPitch,
        accidental: pn.accidental,
        accidentalBounds: accidentalRect,
        ledgerLines: ledgerLines,
        bendBounds: bendRect,
        slideBounds: slideRect,
        articulationBounds: articulationRect,
      ));
    }

    return out;
  }

  static NbRect _unionNoteRects(
    List<NoteLayout> notes, {
    required NbRect fallback,
  }) {
    if (notes.isEmpty) return fallback;
    var left = notes.first.bounds.left;
    var top = notes.first.bounds.top;
    var right = notes.first.bounds.right;
    var bottom = notes.first.bounds.bottom;
    for (var i = 1; i < notes.length; i++) {
      final r = notes[i].bounds;
      if (r.left < left) left = r.left;
      if (r.top < top) top = r.top;
      if (r.right > right) right = r.right;
      if (r.bottom > bottom) bottom = r.bottom;
    }
    return NbRect.fromLTRB(left, top, right, bottom);
  }
}

class _StaffSpec {
  final Track track;
  final Staff staff;
  final StaffKind kind;
  final int lineCount;
  final double lineSpacing;

  const _StaffSpec({
    required this.track,
    required this.staff,
    required this.kind,
    required this.lineCount,
    required this.lineSpacing,
  });
}

class _PlannedNote {
  final Note note;
  final int midiPitch;
  final int staffLine;
  final AccidentalKind accidental;
  final int accidentalColumn;
  final double glyphWidth;
  final double glyphHeight;

  const _PlannedNote({
    required this.note,
    required this.midiPitch,
    required this.staffLine,
    required this.accidental,
    required this.accidentalColumn,
    required this.glyphWidth,
    required this.glyphHeight,
  });

  _PlannedNote withAccidentalColumn(int col) => _PlannedNote(
        note: note,
        midiPitch: midiPitch,
        staffLine: staffLine,
        accidental: accidental,
        accidentalColumn: col,
        glyphWidth: glyphWidth,
        glyphHeight: glyphHeight,
      );
}

class _BeatNotesPlan {
  final List<_PlannedNote> notes;
  final double preWidth;
  final double postWidth;
  final int minStep;
  final int maxStep;

  const _BeatNotesPlan({
    required this.notes,
    required this.preWidth,
    required this.postWidth,
    required this.minStep,
    required this.maxStep,
  });
}

class _GracePlan {
  final Beat beat;
  final _BeatNotesPlan notePlan;
  final double preWidth;
  final double postWidth;

  const _GracePlan({
    required this.beat,
    required this.notePlan,
    required this.preWidth,
    required this.postWidth,
  });
}

class _BeatPlan {
  final Beat beat;
  final int startTick;
  final int durationTicks;
  final List<_GracePlan> gracePlans;
  final _BeatNotesPlan notePlan;

  const _BeatPlan({
    required this.beat,
    required this.startTick,
    required this.durationTicks,
    required this.gracePlans,
    required this.notePlan,
  });
}

class _VoicePlan {
  final Voice voice;
  final List<_BeatPlan> beats;

  const _VoicePlan({required this.voice, required this.beats});
}

class _StaffMeasurePlan {
  final _StaffSpec spec;
  final Measure measure;
  final Measure? prevMeasure;
  final List<_VoicePlan> voices;

  const _StaffMeasurePlan({
    required this.spec,
    required this.measure,
    required this.prevMeasure,
    required this.voices,
  });
}

class _MasterBarPlan {
  final MasterBar masterBar;
  final int index;
  final MasterBar? prevMasterBar;
  final BarLayoutingInfo barInfo;
  final List<_StaffMeasurePlan> staffPlans;
  final double naturalVoiceWidth;
  final double fixedOverhead;
  final int totalTicks;

  const _MasterBarPlan({
    required this.masterBar,
    required this.index,
    required this.prevMasterBar,
    required this.barInfo,
    required this.staffPlans,
    required this.naturalVoiceWidth,
    required this.fixedOverhead,
    required this.totalTicks,
  });
}

class _HeaderWidths {
  final double preOverhead;
  final double postOverhead;
  final bool hasClef;
  final bool hasKeySig;
  final bool hasTimeSig;

  const _HeaderWidths({
    required this.preOverhead,
    required this.postOverhead,
    required this.hasClef,
    required this.hasKeySig,
    required this.hasTimeSig,
  });
}

class _SystemBucket {
  final List<_MasterBarPlan> plans;
  final bool isFull;

  const _SystemBucket({required this.plans, required this.isFull});
}

class _StemPlan {
  final double relX;
  final double topY;
  final double bottomY;
  final BeamDirection direction;
  final bool hasFlag;

  const _StemPlan({
    required this.relX,
    required this.topY,
    required this.bottomY,
    required this.direction,
    required this.hasFlag,
  });
}

class _BeamPlan {
  final Voice voice;
  final List<_BeatPlan> beats;
  final BeamDirection direction;
  final double startRelX;
  final double startRelY;
  final double endRelX;
  final double endRelY;
  final double slope;
  final int beamCount;
  final bool hasTuplet;
  final int tupletNumber;

  const _BeamPlan({
    required this.voice,
    required this.beats,
    required this.direction,
    required this.startRelX,
    required this.startRelY,
    required this.endRelX,
    required this.endRelY,
    required this.slope,
    required this.beamCount,
    required this.hasTuplet,
    required this.tupletNumber,
  });
}

class _BeamAndStemResult {
  final double topOverflow;
  final double bottomOverflow;
  final Map<int, List<_BeamPlan>> voiceBeamPlans;
  final Map<Beat, _StemPlan> beatToStemInfo;

  const _BeamAndStemResult({
    required this.topOverflow,
    required this.bottomOverflow,
    required this.voiceBeamPlans,
    required this.beatToStemInfo,
  });
}
