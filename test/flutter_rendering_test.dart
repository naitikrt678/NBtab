import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nbtab/nbtab_flutter.dart';

Score _buildShowcaseScore({int bars = 2, int strings = 6}) {
  final score = Score(title: 'Rendering Test', artist: 'Nbtab', tempo: 120);
  final tuning = List<int>.generate(strings, (i) => 64 - i * 5);

  for (var i = 0; i < bars; i++) {
    score.addMasterBar(MasterBar(
      timeSignatureNumerator: 4,
      timeSignatureDenominator: 4,
      isRepeatStart: i == 0,
      repeatCount: i == bars - 1 ? 2 : 0,
      marker: i == 0 ? 'Intro' : null,
      alternateEndings: i == bars - 1 ? 1 : 0,
      keySignature: 2,
      tempoAutomations: i == 0
          ? [Automation(type: AutomationType.tempo, value: 120)]
          : null,
    ));
  }

  final track = Track(name: 'Guitar');
  final staff = Staff(stringTuning: Tuning(tuning), clef: Clef.g2);
  track.addStaff(staff);
  score.addTrack(track);

  for (var i = 0; i < bars; i++) {
    final measure = Measure(
      clef: Clef.g2,
      keySignature: 2,
      masterBar: score.masterBars[i],
    );
    final voice = Voice();

    // Beamed eighths with full guitar articulations.
    for (var b = 0; b < 4; b++) {
      final beat = Beat(duration: DurationValue.eighth);
      final note = Note(
        string: 1 + ((i + b) % strings),
        fret: (i + b + 1) % 12,
      );
      switch (b) {
        case 0:
          note.addBendPoint(BendPoint(offset: 0, value: 0));
          note.addBendPoint(BendPoint(offset: 30, value: 4));
          note.slideOutType = SlideOutType.shift;
        case 1:
          note.harmonicType = HarmonicType.natural;
          note.vibrato = VibratoType.slight;
        case 2:
          note.isPalmMute = true;
          note.isTieOrigin = true;
        case 3:
          note.isDead = true;
      }
      beat.addNote(note);
      if (b == 1) {
        beat.addGraceBeat(
          Beat(duration: DurationValue.sixteenth, graceType: GraceType.beforeBeat)
            ..addNote(Note(string: 2, fret: 3)),
        );
      }
      voice.addBeat(beat);
    }

    // Tuplet + 16ths for secondary beams and tuplet number.
    final t0 = Beat(
      duration: DurationValue.sixteenth,
      tupletNumerator: 3,
      tupletDenominator: 2,
    )..addNote(Note(string: 3, fret: 5));
    final t1 = Beat(
      duration: DurationValue.sixteenth,
      tupletNumerator: 3,
      tupletDenominator: 2,
    )..addNote(Note(string: 3, fret: 7));
    final t2 = Beat(
      duration: DurationValue.sixteenth,
      tupletNumerator: 3,
      tupletDenominator: 2,
    )..addNote(Note(string: 3, fret: 8, dynamics: DynamicValue.f));
    t2.graceBeats.add(
      Beat(duration: DurationValue.thirtySecond, graceType: GraceType.beforeBeat)
        ..addNote(Note(string: 4, fret: 5)),
    );
    voice
      ..addBeat(t0)
      ..addBeat(t1)
      ..addBeat(t2);

    // Rest beat + whole note for other notehead/rest shapes.
    if (i == 1) {
      voice.addBeat(Beat(duration: DurationValue.quarter, isEmpty: true));
      voice.addBeat(
        Beat(duration: DurationValue.whole)
          ..addNote(Note(string: 1, fret: 0)..isTieDestination = true),
      );
    }

    measure.addVoice(voice);
    staff.addMeasure(measure);
  }
  return score;
}

class _RecordingAudioOutput implements NbTabAudioOutput {
  int loads = 0;
  int stops = 0;

  @override
  void load(NbTabTimeline timeline) => loads++;

  @override
  void play() {}

  @override
  void pause() {}

  @override
  void stop() => stops++;

  @override
  void dispose() {}
}

void main() {
  group('Flutter Architecture Boundaries', () {
    test('pure Dart core stays free of package:flutter imports', () {
      final files = <File>[
        File('lib/nbtab.dart'),
        for (final dir in ['model', 'parser', 'layout', 'synth'])
          ...Directory('lib/src/$dir')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')),
      ];
      expect(files, isNotEmpty);
      for (final file in files) {
        expect(
          file.readAsStringSync().contains('package:flutter'),
          isFalse,
          reason: '${file.path} must stay pure Dart',
        );
      }
      expect(File('lib/nbtab_flutter.dart').existsSync(), isTrue);
    });
  });

  group('NbTabController', () {
    test('manages score, zoom, layout mode, tracks, viewport and theme', () {
      final score = _buildShowcaseScore(bars: 4);
      final controller = NbTabController(
        score: score,
        config: const NbLayoutConfig(viewportWidth: 500),
      );

      expect(controller.layout.systems, isNotEmpty);
      final originalSystems = controller.layout.systems.length;
      expect(originalSystems, greaterThan(0));

      controller.zoom = 2.0;
      expect(controller.zoom, 2.0);
      expect(controller.layout.config.scale, 2.0);
      controller.zoom = 99.0;
      expect(controller.zoom, NbTabController.maxZoom);
      controller.zoom = 0.01;
      expect(controller.zoom, NbTabController.minZoom);
      controller.zoom = 1.0;

      controller.layoutMode = LayoutMode.horizontal;
      expect(controller.layout.systems, hasLength(1));
      expect(controller.layoutMode, LayoutMode.horizontal);

      controller.staveDisplayMode = StaveDisplayMode.tabOnly;
      expect(controller.staveDisplayMode, StaveDisplayMode.tabOnly);
      expect(
        controller.layout.systems.first.measures.first.staves.first.kind,
        StaffKind.tablature,
      );

      controller.activeTrackIndices = [0];
      expect(controller.activeTrackIndices, [0]);
      controller.activeTrackIndices = null;
      expect(controller.activeTrackIndices, isNull);

      controller.viewportWidth = 320;
      expect(controller.layout.config.viewportWidth, 320);

      const theme = NbScoreTheme(foreground: Color(0xFF223344));
      controller.theme = theme;
      expect(controller.theme, theme);

      var notified = 0;
      controller.addListener(() => notified++);
      controller.score = _buildShowcaseScore(bars: 1);
      expect(notified, greaterThan(0));
      controller.dispose();
    });

    test('playback clock drives cursor through ScoreLayout.cursorAtTick',
        () async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 2),
        config: const NbLayoutConfig(viewportWidth: 500),
      );
      expect(controller.timeline.events, isNotEmpty);
      expect(controller.cursor, isNull);

      final output = _RecordingAudioOutput();
      controller.play(output: output);
      expect(controller.isPlaying, isTrue);
      expect(output.loads, 1);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(controller.cursor, isNotNull);
      expect(controller.playbackTick, greaterThanOrEqualTo(0));

      controller.pause();
      expect(controller.isPlaying, isFalse);
      controller.stop();
      expect(controller.cursor, isNull);
      expect(output.stops, greaterThan(0));
      controller.dispose();
    });
  });

  group('ScorePainter', () {
    test('pre-builds glyphs and paints all notation without errors', () {
      for (final strings in [4, 6, 7, 8]) {
        final score = _buildShowcaseScore(bars: 2, strings: strings);
        for (final mode in StaveDisplayMode.values) {
          final layout = ScoreLayoutEngine.compute(
            score,
            NbLayoutConfig(
              viewportWidth: 600,
              staveDisplayMode: mode,
              mode: LayoutMode.page,
            ),
          );
          final painter = ScorePainter(
            layout: layout,
            viewport: const NbRect(0, 0, 600, 500),
          );
          expect(painter.cachedGlyphCount, greaterThan(0));

          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          painter.paint(canvas, const Size(600, 500));
          recorder.endRecording().dispose();
        }
      }
    });

    test('viewport culling only paints measures intersecting viewport', () {
      final score = _buildShowcaseScore(bars: 8);
      final layout = ScoreLayoutEngine.compute(
        score,
        const NbLayoutConfig(viewportWidth: 320),
      );
      expect(layout.systems.length, greaterThan(1));

      const viewport = NbRect(0, 0, 320, 180);
      final visible = layout.visibleMeasures(viewport);
      final all = [for (final sys in layout.systems) ...sys.measures];
      expect(visible.length, lessThan(all.length));
      expect(visible.length, greaterThan(0));

      final painter = ScorePainter(layout: layout, viewport: viewport);
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(320, 180));
      recorder.endRecording().dispose();
    });

    test('shouldRepaint reacts to layout, viewport, theme, and cursor changes',
        () {
      final score = _buildShowcaseScore(bars: 1);
      final layout = ScoreLayoutEngine.compute(score);
      final a = ScorePainter(layout: layout);
      final b = ScorePainter(layout: layout);
      expect(a.shouldRepaint(b), isFalse);
      expect(
        a.shouldRepaint(ScorePainter(layout: layout, viewport: const NbRect(0, 0, 10, 10))),
        isTrue,
      );
      expect(
        a.shouldRepaint(ScorePainter(
          layout: layout,
          theme: const NbScoreTheme(foreground: Color(0xFFFFFFFF)),
        )),
        isTrue,
      );
      final cursor = layout.cursorAtTick(0, 960);
      expect(cursor, isNotNull);
      expect(
        a.shouldRepaint(ScorePainter(layout: layout, cursor: cursor)),
        isTrue,
      );
    });

    test('paints with an active playback cursor line', () {
      final score = _buildShowcaseScore(bars: 1);
      final layout = ScoreLayoutEngine.compute(score);
      final cursor = layout.cursorAtTick(0, 960);
      expect(cursor, isNotNull);

      final painter = ScorePainter(
        layout: layout,
        viewport: const NbRect(0, 0, 600, 500),
        cursor: cursor,
      );
      expect(painter.cursor, same(cursor));

      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(600, 500));
      recorder.endRecording().dispose();
    });
  });

  group('NbTabViewer', () {
    testWidgets('renders the score and syncs viewport width', (tester) async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 2),
        config: const NbLayoutConfig(viewportWidth: 800),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              height: 360,
              child: NbTabViewer(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomPaint), findsWidgets);
      expect(controller.viewportWidth, closeTo(480, 1.0));
      expect(controller.layout.systems, isNotEmpty);
      final customPaint = tester.widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere((c) => c.painter is ScorePainter);
      expect(customPaint.painter, isA<ScorePainter>());
      expect(tester.takeException(), isNull);
      controller.dispose();
    });

    testWidgets('pinch gesture updates zoom and rebuilds layout', (tester) async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 2),
        config: const NbLayoutConfig(viewportWidth: 480),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              height: 360,
              child: NbTabViewer(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.zoom, 1.0);

      final g1 = await tester.startGesture(const Offset(200, 180), pointer: 1);
      final g2 = await tester.startGesture(const Offset(280, 180), pointer: 2);
      await tester.pump();
      await g1.moveTo(const Offset(160, 180));
      await g2.moveTo(const Offset(320, 180));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pumpAndSettle();

      expect(controller.zoom, greaterThan(1.05));
      expect(controller.layout.config.scale, controller.zoom);
      expect(tester.takeException(), isNull);
      controller.dispose();
    });

    testWidgets('drag gesture pans the horizontal viewport', (tester) async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 8),
        config: const NbLayoutConfig(
          mode: LayoutMode.horizontal,
          viewportWidth: 400,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 300,
              child: NbTabViewer(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.layout.totalSize.width, greaterThan(400));

      await tester.drag(find.byType(NbTabViewer), const Offset(-150, 0));
      await tester.pumpAndSettle();

      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere((c) => c.painter is ScorePainter)
          .painter! as ScorePainter;
      expect(painter.viewport!.left, greaterThan(0));
      controller.dispose();
    });

    testWidgets('golden: standard notation + tablature showcase', (tester) async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 2),
        config: const NbLayoutConfig(
          mode: LayoutMode.page,
          viewportWidth: 520,
          staveDisplayMode: StaveDisplayMode.scoreAndTab,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: const ValueKey('nb_golden'),
              child: SizedBox(
                width: 520,
                height: 460,
                child: NbTabViewer(controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('nb_golden')),
        matchesGoldenFile('goldens/nb_tab_viewer.png'),
      );
      controller.dispose();
    });

    testWidgets('golden: playback cursor line', (tester) async {
      final controller = NbTabController(
        score: _buildShowcaseScore(bars: 2),
        config: const NbLayoutConfig(
          mode: LayoutMode.page,
          viewportWidth: 520,
          staveDisplayMode: StaveDisplayMode.scoreAndTab,
        ),
      );
      controller.seekTick(1440);
      expect(controller.cursor, isNotNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: const ValueKey('nb_cursor_golden'),
              child: SizedBox(
                width: 520,
                height: 460,
                child: NbTabViewer(controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere((c) => c.painter is ScorePainter)
          .painter! as ScorePainter;
      expect(painter.cursor, isNotNull);
      await expectLater(
        find.byKey(const ValueKey('nb_cursor_golden')),
        matchesGoldenFile('goldens/nb_cursor.png'),
      );
      controller.dispose();
    });
  });
}
