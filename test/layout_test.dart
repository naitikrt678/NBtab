import 'dart:io';

import 'package:nbtab/nbtab.dart';
import 'package:test/test.dart';

Score _buildSampleScore({
  int barCount = 8,
  int trackCount = 1,
  List<int>? tuning,
  Clef clef = Clef.g2,
  int keySignature = 0,
}) {
  final score = Score(title: 'Layout Test Score', tempo: 120);

  for (var i = 0; i < barCount; i++) {
    score.addMasterBar(MasterBar(
      timeSignatureNumerator: 4,
      timeSignatureDenominator: 4,
      isRepeatStart: i == 0,
      repeatCount: i == barCount - 1 ? 2 : 0,
      keySignature: keySignature,
      marker: i == 0 ? 'Intro' : (i == 4 ? 'Chorus' : null),
    ));
  }

  for (var t = 0; t < trackCount; t++) {
    final track = Track(name: 'Track ${t + 1}');
    final staff = Staff(
      stringTuning: Tuning(tuning ?? [64, 59, 55, 50, 45, 40]),
      clef: clef,
    );
    track.addStaff(staff);
    score.addTrack(track);

    for (var i = 0; i < barCount; i++) {
      final measure = Measure(
        clef: clef,
        keySignature: keySignature,
        masterBar: score.masterBars[i],
      );
      final voice = Voice();
      for (var b = 0; b < 4; b++) {
        final beat = Beat(duration: DurationValue.quarter);
        beat.addNote(Note(
          string: 1 + ((i + b + t) % staff.stringTuning.length),
          fret: (i * 2 + b) % 12,
        ));
        voice.addBeat(beat);
      }
      measure.addVoice(voice);
      staff.addMeasure(measure);
    }
  }

  return score;
}

void main() {
  group('Architecture Constraint', () {
    test('zero package:flutter imports in lib/src/layout/', () {
      final layoutDir = Directory('lib/src/layout');
      expect(layoutDir.existsSync(), isTrue);

      final dartFiles = layoutDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(dartFiles, isNotEmpty);

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          content.contains('package:flutter'),
          isFalse,
          reason: '${file.path} must remain 100% pure Dart (zero Flutter imports)',
        );
      }
    });
  });

  group('Geometry Primitives', () {
    test('NbPoint, NbSize, NbRect operations and scaling', () {
      const p = NbPoint(10, 20);
      expect(p.translate(5, -5), equals(const NbPoint(15, 15)));
      expect(p.scale(2), equals(const NbPoint(20, 40)));

      const r = NbRect(10, 20, 30, 40);
      expect(r.right, equals(40));
      expect(r.bottom, equals(60));
      expect(r.center, equals(const NbPoint(25, 40)));
      expect(r.contains(10, 20), isTrue);
      expect(r.contains(40, 60), isTrue);
      expect(r.contains(41, 60), isFalse);
      expect(r.overlaps(const NbRect(35, 50, 10, 10)), isTrue);
      expect(r.overlaps(const NbRect(45, 50, 10, 10)), isFalse);
      expect(r.scale(2), equals(const NbRect(20, 40, 60, 80)));
    });
  });

  group('Page vs Horizontal Layout & Wrapping', () {
    test('horizontal mode renders all measures in a single system row', () {
      final score = _buildSampleScore(barCount: 8);
      final layout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(
          mode: LayoutMode.horizontal,
          viewportWidth: 500,
        ),
      );

      expect(layout.systems, hasLength(1));
      final measures = layout.systems.first.measures;
      expect(measures, hasLength(8));

      for (var i = 1; i < measures.length; i++) {
        expect(measures[i].bounds.left,
            closeTo(measures[i - 1].bounds.right, 0.001));
        expect(measures[i].bounds.top, equals(measures[0].bounds.top));
      }
      expect(layout.totalSize.width, greaterThan(500));
    });

    test('page mode wraps across viewport widths and scales coordinates', () {
      final score = _buildSampleScore(barCount: 10);

      final narrow = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(mode: LayoutMode.page, viewportWidth: 360),
      );
      final wide = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(mode: LayoutMode.page, viewportWidth: 900),
      );

      expect(narrow.systems.length, greaterThan(wide.systems.length));
      for (final sys in narrow.systems) {
        expect(sys.bounds.right, lessThanOrEqualTo(360.5));
      }
      for (var i = 1; i < narrow.systems.length; i++) {
        expect(narrow.systems[i].bounds.top,
            greaterThan(narrow.systems[i - 1].bounds.bottom));
      }

      // Zoom/scale factor scales output geometry and wraps earlier at fixed viewportWidth.
      final zoomed = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(
          mode: LayoutMode.page,
          viewportWidth: 900,
          scale: 2.0,
        ),
      );
      expect(zoomed.systems.length, greaterThan(wide.systems.length));
      expect(zoomed.systems.first.bounds.right, lessThanOrEqualTo(901.0));
    });
  });

  group('Stave Display Modes, Clefs, Tab Strings & Headers', () {
    test('supports tabOnly, scoreOnly, and scoreAndTab modes', () {
      final score = _buildSampleScore(barCount: 2);

      final tabOnly = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.tabOnly),
      );
      final scoreOnly = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.scoreOnly),
      );
      final both = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.scoreAndTab),
      );

      final tabStaves = tabOnly.systems.first.measures.first.staves;
      expect(tabStaves, hasLength(1));
      expect(tabStaves.first.kind, equals(StaffKind.tablature));

      final scoreStaves = scoreOnly.systems.first.measures.first.staves;
      expect(scoreStaves, hasLength(1));
      expect(scoreStaves.first.kind, equals(StaffKind.standard));
      expect(scoreStaves.first.lineCount, equals(5));

      final bothStaves = both.systems.first.measures.first.staves;
      expect(bothStaves, hasLength(2));
      expect(bothStaves[0].kind, equals(StaffKind.standard));
      expect(bothStaves[1].kind, equals(StaffKind.tablature));
      expect(bothStaves[1].bounds.top, greaterThan(bothStaves[0].bounds.bottom));
    });

    test('supports 4, 6, 7, and 8-string tablature and articulation offsets', () {
      for (final count in [4, 6, 7, 8]) {
        final tuning = List<int>.generate(count, (i) => 64 - i * 5);
        final score = _buildSampleScore(barCount: 1, tuning: tuning);
        final note = score.tracks.first.mainStaff.measures.first.voices.first
            .beats.first.notes.first;
        note.addBendPoint(BendPoint(offset: 30, value: 4));
        note.slideOutType = SlideOutType.shift;
        note.isPalmMute = true;

        final layout = ScoreLayoutEngine.compute(
          score,
          const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.tabOnly),
        );

        final staffLayout = layout.systems.first.measures.first.staves.first;
        expect(staffLayout.lineCount, equals(count));
        expect(staffLayout.lineYPositions, hasLength(count));

        final noteLayout = staffLayout.voices.first.beats.first.notes.first;
        expect(noteLayout.bendBounds, isNotNull);
        expect(noteLayout.slideBounds, isNotNull);
        expect(noteLayout.articulationBounds, isNotNull);
      }
    });

    test('maps treble, bass, and alto clefs and emits measure header elements', () {
      for (final clef in [Clef.g2, Clef.f4, Clef.c3]) {
        final score = _buildSampleScore(
          barCount: 2,
          clef: clef,
          keySignature: 2, // D major (2 sharps)
        );
        final layout = ScoreLayoutEngine.compute(
          score,
          const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.scoreOnly),
        );
        final measure0 = layout.systems.first.measures.first;
        final headers = measure0.staves.first.headerElements;
        final kinds = headers.map((h) => h.kind).toSet();

        expect(kinds, contains(HeaderElementKind.clef));
        expect(kinds, contains(HeaderElementKind.keySignature));
        expect(kinds, contains(HeaderElementKind.timeSignature));
        expect(kinds, contains(HeaderElementKind.repeatStart));
        expect(
          measure0.markers.map((m) => m.kind),
          containsAll([HeaderElementKind.sectionMarker, HeaderElementKind.tempo]),
        );

        final noteLayout =
            measure0.staves.first.voices.first.beats.first.notes.first;
        // Same MIDI pitch must map to distinct diatonic staff lines across clefs.
        expect(noteLayout.midiPitch, greaterThan(0));
      }

      // Verify exact middle-C (MIDI 60: string 5, fret 15? Easier: tuning [60], fret 0) clef Y mapping.
      double middleCStep(Clef clef) {
        final s = _buildSampleScore(barCount: 1, tuning: [60], clef: clef);
        final l = ScoreLayoutEngine.compute(
          s,
          const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.scoreOnly),
        );
        return l.systems.first.measures.first.staves.first.voices.first.beats
            .first.notes.first.staffLine
            .toDouble();
      }

      expect(middleCStep(Clef.g2), equals(10)); // 1 ledger line below treble staff
      expect(middleCStep(Clef.c3), equals(4)); // middle line of alto staff
      expect(middleCStep(Clef.f4), equals(-2)); // 1 ledger line above bass staff
    });

    test('accidental collision avoidance offsets adjacent chord accidentals and beams eighth notes', () {
      final score = Score();
      score.addMasterBar(MasterBar());
      final track = Track(name: 'Lead');
      final staff = Staff(stringTuning: Tuning([64, 59, 55, 50, 45, 40]));
      track.addStaff(staff);
      score.addTrack(track);

      final measure = Measure(masterBar: score.masterBars.first);
      final voice = Voice();

      // Beat 0: C#4 (string 2, fret 2 -> 61) and D#4 (string 2? use string 1 fret 0? No: string 3 fret 6=61, string 2 fret 4=63 -> C#4 + D#4)
      final chordBeat = Beat(duration: DurationValue.eighth);
      chordBeat.addNote(Note(string: 3, fret: 6)); // C#4 (61)
      chordBeat.addNote(Note(string: 2, fret: 4)); // D#4 (63)
      voice.addBeat(chordBeat);

      // Beat 1..3: 8th notes for beam grouping + dense 16th/32nd + tuplet + grace
      final b1 = Beat(duration: DurationValue.eighth)..addNote(Note(string: 1, fret: 1));
      final b2 = Beat(
        duration: DurationValue.sixteenth,
        tupletNumerator: 3,
        tupletDenominator: 2,
      )..addNote(Note(string: 1, fret: 3));
      b2.addGraceBeat(Beat(duration: DurationValue.sixteenth, graceType: GraceType.beforeBeat)
        ..addNote(Note(string: 1, fret: 2)));
      final b3 = Beat(
        duration: DurationValue.thirtySecond,
        tupletNumerator: 3,
        tupletDenominator: 2,
      )..addNote(Note(string: 1, fret: 5));

      voice
        ..addBeat(b1)
        ..addBeat(b2)
        ..addBeat(b3);
      measure.addVoice(voice);
      staff.addMeasure(measure);

      final layout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.scoreOnly),
      );

      final staffLayout = layout.systems.first.measures.first.staves.first;
      final beat0 = staffLayout.voices.first.beats[0];
      expect(beat0.notes, hasLength(2));
      final acc0 = beat0.notes[0].accidentalBounds;
      final acc1 = beat0.notes[1].accidentalBounds;
      expect(acc0, isNotNull);
      expect(acc1, isNotNull);
      expect(acc0!.overlaps(acc1!), isFalse,
          reason: 'Close accidentals in a chord must be staggered horizontally');

      // Dense subdivisions + grace notes do not overlap horizontally.
      final beats = staffLayout.voices.first.beats;
      for (var i = 1; i < beats.length; i++) {
        expect(beats[i].onTimeX, greaterThan(beats[i - 1].onTimeX));
      }
      expect(beats[2].graceBeats, hasLength(1));
      expect(beats[2].graceBeats.first.onTimeX, lessThan(beats[2].onTimeX));

      // Beam groups created for eighth/16th/32nd notes.
      expect(staffLayout.beamGroups, isNotEmpty);
      expect(staffLayout.beamGroups.first.stemLines.length, greaterThanOrEqualTo(2));
    });
  });

  group('Multi-Track Alignment, Active Tracks & Hit-Testing', () {
    test('multi-track Y-stacking, activeTrackIndices filtering, and beat X alignment', () {
      final score = _buildSampleScore(barCount: 3, trackCount: 2);

      // Give Track 0 quarter notes and Track 1 eighth notes at beat 0 & 1 (ticks 0, 480, 960, 1440).
      final t1Voice = score.tracks[1].mainStaff.measures[0].voices[0];
      t1Voice.beats.clear();
      for (var i = 0; i < 8; i++) {
        t1Voice.addBeat(
          Beat(duration: DurationValue.eighth)..addNote(Note(string: 1, fret: i)),
        );
      }

      final multiLayout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.tabOnly),
      );
      final m0 = multiLayout.systems.first.measures.first;
      expect(m0.staves, hasLength(2));
      expect(m0.staves[1].bounds.top, greaterThan(m0.staves[0].bounds.bottom));

      // Beat at tick 960 in Track 0 (beat index 1, quarter) and Track 1 (beat index 2, 3rd eighth) must share exact onTimeX!
      final t0BeatAt960 = m0.staves[0].voices[0].beats[1];
      final t1BeatAt960 = m0.staves[1].voices[0].beats[2];
      expect(t0BeatAt960.startTick, equals(960));
      expect(t1BeatAt960.startTick, equals(960));
      expect(t0BeatAt960.onTimeX, closeTo(t1BeatAt960.onTimeX, 0.001));

      // Active track filtering renders only selected track.
      final filtered = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(
          staveDisplayMode: StaveDisplayMode.tabOnly,
          activeTrackIndices: [1],
        ),
      );
      expect(filtered.systems.first.measures.first.staves, hasLength(1));
      expect(filtered.systems.first.measures.first.staves.first.trackIndex, equals(1));
    });

    test('spatial hit-testing maps (x, y) to exact MasterBar, Measure, Beat, and Note', () {
      final score = _buildSampleScore(barCount: 6, trackCount: 2);
      final layout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(
          mode: LayoutMode.page,
          viewportWidth: 500,
          staveDisplayMode: StaveDisplayMode.scoreAndTab,
        ),
      );

      final targetMeasure = layout.findMeasure(4)!;
      final targetStaff = targetMeasure.staves[2]; // Track 1, Standard staff
      final targetBeat = targetStaff.voices.first.beats[2];
      final targetNote = targetBeat.notes.first;

      final hit = layout.hitTest(targetNote.center.x, targetNote.center.y);
      expect(hit, isNotNull);
      expect(hit!.masterBar, same(score.masterBars[4]));
      expect(hit.measure, same(targetStaff.measure));
      expect(hit.beat, same(targetBeat.beat));
      expect(hit.note, same(targetNote.note));

      // Out-of-bounds returns null.
      expect(layout.hitTest(-10, -10), isNull);
      expect(layout.hitTest(99999, 99999), isNull);
    });

    test('playback cursor interpolates X/Y along beat timelines', () {
      final score = _buildSampleScore(barCount: 2);
      final layout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(staveDisplayMode: StaveDisplayMode.tabOnly),
      );

      final m0 = layout.findMeasure(0)!;
      final beats = m0.staves.first.voices.first.beats;

      final cStart = layout.cursorAtTick(0, 0)!;
      final cMid = layout.cursorAtTick(0, 480)!;
      final cBeat1 = layout.cursorAtTick(0, 960)!;

      expect(cStart.x, closeTo(beats[0].onTimeX, 0.001));
      expect(cBeat1.x, closeTo(beats[1].onTimeX, 0.001));
      expect(cMid.x, closeTo((beats[0].onTimeX + beats[1].onTimeX) * 0.5, 0.001));
      expect(cMid.topY, equals(m0.bounds.top));
      expect(cMid.bottomY, equals(m0.bounds.bottom));
    });
  });
}
