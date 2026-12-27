import 'dart:io';

import 'package:nbtab/nbtab.dart';
import 'package:test/test.dart';

Beat _quarter(int fret, {int string = 1}) => Beat(duration: DurationValue.quarter)
  ..addNote(Note(string: string, fret: fret));

Beat _eighth(int fret, {int string = 1}) => Beat(duration: DurationValue.eighth)
  ..addNote(Note(string: string, fret: fret));

Track _addTrack(
  Score score,
  List<List<Beat>> barBeats, {
  bool mute = false,
  bool solo = false,
  int program = 25,
  int channel = 0,
}) {
  final track = Track(
    name: 'Track',
    playbackInfo: PlaybackInformation(
      program: program,
      primaryChannel: channel,
      isMute: mute,
      isSolo: solo,
    ),
  );
  final staff = Staff(stringTuning: Tuning([64, 59, 55, 50, 45, 40]));
  track.addStaff(staff);
  score.addTrack(track);

  for (var i = 0; i < score.masterBars.length; i++) {
    final measure = Measure(masterBar: score.masterBars[i]);
    final voice = Voice();
    if (i < barBeats.length) {
      for (final beat in barBeats[i]) {
        voice.addBeat(beat);
      }
    }
    measure.addVoice(voice);
    staff.addMeasure(measure);
  }
  return track;
}

Score _score({int bars = 1, int tempo = 120}) {
  final score = Score(tempo: tempo);
  for (var i = 0; i < bars; i++) {
    score.addMasterBar(MasterBar());
  }
  return score;
}

class _FakeOutput implements NbTabAudioOutput {
  int loads = 0;
  int plays = 0;
  int pauses = 0;
  int stops = 0;
  int disposes = 0;
  NbTabTimeline? loaded;

  @override
  void load(NbTabTimeline timeline) {
    loads++;
    loaded = timeline;
  }

  @override
  void play() => plays++;

  @override
  void pause() => pauses++;

  @override
  void stop() => stops++;

  @override
  void dispose() => disposes++;
}

void main() {
  group('Synth Architecture Constraint', () {
    test('zero package:flutter imports in lib/src/synth/', () {
      final synthDir = Directory('lib/src/synth');
      expect(synthDir.existsSync(), isTrue);
      final dartFiles = synthDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(dartFiles, isNotEmpty);
      for (final file in dartFiles) {
        expect(
          file.readAsStringSync().contains('package:flutter'),
          isFalse,
          reason: '${file.path} must remain pure Dart',
        );
      }
    });
  });

  group('NbTabTimeline', () {
    test('orders events by tick and converts tempo changes to milliseconds',
        () {
      final score = Score(tempo: 120);
      score.addMasterBar(MasterBar());
      score.addMasterBar(MasterBar(
        tempoAutomations: [
          Automation(type: AutomationType.tempo, value: 60),
        ],
      ));
      _addTrack(score, [
        [_quarter(0)],
        [_quarter(2)],
      ]);

      final timeline = NbTabTimeline.fromScore(score);
      final tempoEvents = timeline.events
          .where((e) => e.type == NbMidiEventType.tempo)
          .toList();
      expect(tempoEvents.map((e) => e.value), [120, 60]);
      expect(tempoEvents[0].tick, 0);
      expect(tempoEvents[1].tick, 3840);
      expect(tempoEvents[1].timeMs, closeTo(2000, 0.01));

      final noteOns = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      expect(noteOns, hasLength(2));
      expect(noteOns[0].tick, 0);
      expect(noteOns[1].tick, 3840);
      expect(noteOns[1].timeMs, closeTo(2000, 0.01));
      expect(timeline.totalTicks, 7680);
      expect(timeline.durationMs, closeTo(6000, 0.01));
    });

    test('unrolls repeats deterministically', () {
      final score = Score(tempo: 120);
      score.addMasterBar(MasterBar(isRepeatStart: true));
      score.addMasterBar(MasterBar());
      score.addMasterBar(MasterBar(repeatCount: 2));
      _addTrack(score, [
        [_quarter(0)],
        [_quarter(1)],
        [_quarter(2)],
      ]);

      final timeline = NbTabTimeline.fromScore(score);
      expect(timeline.masterBarSequence, [0, 1, 2, 0, 1, 2]);
      expect(timeline.totalTicks, 6 * 3840);
      final noteOns = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      expect(noteOns, hasLength(6));
      expect(noteOns.map((e) => e.tick),
          [0, 3840, 7680, 11520, 15360, 19200]);
    });

    test('skips alternate endings by repeat iteration', () {
      final score = Score(tempo: 120);
      score.addMasterBar(MasterBar(isRepeatStart: true));
      score.addMasterBar(MasterBar(alternateEndings: 1));
      score.addMasterBar(MasterBar(repeatCount: 2, alternateEndings: 2));
      _addTrack(score, [
        [_quarter(0)],
        [_quarter(1)],
        [_quarter(2)],
      ]);

      final timeline = NbTabTimeline.fromScore(score);
      expect(timeline.masterBarSequence, [0, 1, 0, 2]);
      final noteOns = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      expect(noteOns, hasLength(4));
      expect(noteOns.map((e) => e.tick), [0, 3840, 7680, 11520]);
    });

    test('merges tied notes into one note-on/note-off span', () {
      final score = _score();
      final b0 = Beat(duration: DurationValue.quarter)
        ..addNote(Note(string: 1, fret: 0)..isTieOrigin = true);
      final b1 = Beat(duration: DurationValue.quarter)
        ..addNote(Note(string: 1, fret: 0)..isTieDestination = true);
      _addTrack(score, [
        [b0, b1],
      ]);

      final timeline = NbTabTimeline.fromScore(score);
      final noteOns = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      final noteOffs = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOff)
          .toList();
      expect(noteOns, hasLength(1));
      expect(noteOns.single.tick, 0);
      expect(noteOffs, hasLength(1));
      expect(noteOffs.single.tick, 1920);
    });

    test('applies tuplet durations and triplet feel timing', () {
      final tupletScore = _score();
      final tuplets = [
        for (var i = 0; i < 3; i++)
          Beat(
            duration: DurationValue.eighth,
            tupletNumerator: 3,
            tupletDenominator: 2,
          )..addNote(Note(string: 1, fret: i)),
      ];
      _addTrack(tupletScore, [tuplets]);
      final tupletTimeline = NbTabTimeline.fromScore(tupletScore);
      final tupletOns = tupletTimeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      expect(tupletOns.map((e) => e.tick), [0, 320, 640]);

      final swingScore = Score(tempo: 120);
      swingScore.addMasterBar(MasterBar(tripletFeel: TripletFeel.triplet8th));
      _addTrack(swingScore, [
        [_eighth(0), _eighth(2), _eighth(3), _eighth(5)],
      ]);
      final swingTimeline = NbTabTimeline.fromScore(swingScore);
      final swingOns = swingTimeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      final swingOffs = swingTimeline.events
          .where((e) => e.type == NbMidiEventType.noteOff)
          .toList();
      expect(swingOns.map((e) => e.tick), [0, 640, 960, 1600]);
      expect(swingOffs.map((e) => e.tick), [640, 960, 1600, 1920]);
    });

    test('filters muted tracks and honors solo', () {
      final score = _score();
      final track0 = _addTrack(score, [
        [_quarter(0)],
      ]);
      _addTrack(score, [
        [_quarter(1)],
      ], mute: true);
      final track2 = _addTrack(score, [
        [_quarter(2)],
      ], solo: true, program: 40, channel: 2);

      final timeline = NbTabTimeline.fromScore(score);
      final programs = timeline.events
          .where((e) => e.type == NbMidiEventType.program)
          .toList();
      expect(programs, hasLength(1));
      expect(programs.single.trackIndex, track2.index);
      expect(programs.single.value, 40);
      expect(programs.single.channel, 2);

      final noteOns = timeline.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .toList();
      expect(noteOns.map((e) => e.trackIndex).toSet(), {track2.index});

      track2.playbackInfo.isSolo = false;
      final noSolo = NbTabTimeline.fromScore(score);
      final noSoloTracks = noSolo.events
          .where((e) => e.type == NbMidiEventType.noteOn)
          .map((e) => e.trackIndex)
          .toSet();
      expect(noSoloTracks, {track0.index, track2.index});
    });

    test('emits dynamics, bend, and note-on velocity events', () {
      final score = _score();
      final note = Note(
        string: 1,
        fret: 5,
        dynamics: DynamicValue.mf,
      );
      note.addBendPoint(BendPoint(offset: 0, value: 0));
      note.addBendPoint(BendPoint(offset: 30, value: 2));
      final beat = Beat(duration: DurationValue.quarter, dynamics: DynamicValue.mp)
        ..addNote(note);
      _addTrack(score, [
        [beat],
      ]);

      final timeline = NbTabTimeline.fromScore(score);
      final dynamics = timeline.events
          .where((e) => e.type == NbMidiEventType.dynamics)
          .toList();
      expect(dynamics, hasLength(1));
      expect(dynamics.single.value, 64);

      final bends = timeline.events
          .where((e) => e.type == NbMidiEventType.bend)
          .toList();
      expect(bends, hasLength(2));
      expect(bends[0].tick, 0);
      expect(bends[0].value, 0);
      expect(bends[1].tick, 480);
      expect(bends[1].value, closeTo(4096, 0.01));

      final noteOn = timeline.events
          .firstWhere((e) => e.type == NbMidiEventType.noteOn);
      expect(noteOn.note, 64 + 5);
      expect(noteOn.velocity, 80);
    });
  });

  group('NbTabPlaybackClock', () {
    test('tracks elapsed time, maps cursor via layout, and drives output', () {
      final score = _score(bars: 2);
      _addTrack(score, [
        [_quarter(0)],
        [_quarter(2)],
      ]);
      final timeline = NbTabTimeline.fromScore(score);
      final layout = ScoreLayoutEngine.compute(score);
      final output = _FakeOutput();
      final positions = <NbPlaybackPosition>[];
      var completed = 0;
      var now = 0;

      final clock = NbTabPlaybackClock(
        timeline: timeline,
        output: output,
        nowMs: () => now,
        autoTick: false,
        onPosition: positions.add,
        onComplete: () => completed++,
      );

      clock.play();
      expect(clock.isPlaying, isTrue);
      expect(output.loads, 1);
      expect(output.plays, 1);

      now = 1000;
      clock.update();
      final pos0 = clock.position;
      expect(pos0.masterBarIndex, 0);
      expect(pos0.tickOffsetInBar, closeTo(1920, 0.01));
      final cursor0 = layout.cursorAtTick(pos0.masterBarIndex, pos0.tickOffsetInBar);
      expect(cursor0, isNotNull);

      now = 3000;
      clock.update();
      final pos1 = clock.position;
      expect(pos1.masterBarIndex, 1);
      expect(pos1.tickOffsetInBar, closeTo(1920, 0.01));
      final cursor1 = layout.cursorAtTick(pos1.masterBarIndex, pos1.tickOffsetInBar);
      expect(cursor1, isNotNull);
      expect(positions.length, greaterThanOrEqualTo(2));

      clock.pause();
      expect(clock.isPlaying, isFalse);
      expect(output.pauses, 1);
      final pausedAt = clock.currentTick;

      now = 5000;
      clock.update();
      expect(clock.currentTick, pausedAt);

      clock.play();
      now = 6000;
      clock.update();
      expect(completed, 1);
      expect(clock.isPlaying, isFalse);
      expect(output.stops, greaterThanOrEqualTo(1));

      clock.stop();
      expect(clock.currentTick, 0);
      clock.dispose();
      expect(clock.isPlaying, isFalse);
    });
  });
}
