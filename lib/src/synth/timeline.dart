import 'dart:math' as math;

import '../model/beat.dart';
import '../model/enums.dart';
import '../model/note.dart';
import '../model/score.dart';
import '../model/track.dart';
import '../model/voice.dart';

/// MIDI event categories emitted by [NbTabTimeline].
enum NbMidiEventType {
  tempo,
  program,
  bend,
  dynamics,
  noteOff,
  noteOn,
}

/// A single deterministic MIDI event with absolute tick and millisecond time.
class NbMidiEvent {
  final NbMidiEventType type;
  final int tick;

  /// Event time in milliseconds from the start of playback.
  /// Set once while the timeline is built.
  double timeMs;
  final int trackIndex;
  final int channel;
  final int? note;
  final int? velocity;

  /// Payload: BPM for tempo, program number for program, 14-bit signed pitch
  /// bend for bend, velocity for dynamics/noteOn.
  final double value;
  final int? bank;
  final int? stringIndex;

  NbMidiEvent({
    required this.type,
    required this.tick,
    this.timeMs = 0,
    this.trackIndex = -1,
    this.channel = 0,
    this.note,
    this.velocity,
    this.value = 0,
    this.bank,
    this.stringIndex,
  });
}

/// A tempo-map segment used to convert between ticks and milliseconds.
class NbTempoPoint {
  final int tick;
  final double timeMs;
  final double bpm;

  const NbTempoPoint(this.tick, this.timeMs, this.bpm);
}

/// Playback position resolved from an absolute tick.
class NbPlaybackPosition {
  final int absoluteTick;
  final int masterBarIndex;
  final double tickOffsetInBar;
  final double timeMs;

  const NbPlaybackPosition({
    required this.absoluteTick,
    required this.masterBarIndex,
    required this.tickOffsetInBar,
    required this.timeMs,
  });
}

class _RepeatGroup {
  final int opening;
  final List<int> closings = [];
  bool closed = false;

  _RepeatGroup(this.opening);
}

class _RepeatState {
  final _RepeatGroup group;
  final List<int> iterations;

  _RepeatState(this.group) : iterations = List<int>.filled(group.closings.length, 0);

  int closingIndex = 0;
}

class _BeatSpan {
  final Beat beat;
  final int startTick;
  final int durationTicks;

  const _BeatSpan(this.beat, this.startTick, this.durationTicks);
}

class _NoteSpan {
  final int trackIndex;
  final int channel;
  final int pitch;
  final int velocity;
  final int startTick;
  final int? stringIndex;
  int endTick;

  _NoteSpan({
    required this.trackIndex,
    required this.channel,
    required this.pitch,
    required this.velocity,
    required this.startTick,
    required this.endTick,
    this.stringIndex,
  });
}

/// Pure Dart deterministic MIDI timeline for a [Score].
///
/// Expands repeats and alternate endings, applies tempo changes, dynamics,
/// programs, bends, ties, tuplets, and triplet feels, and exposes tick/time
/// positioning for UI cursor synchronization.
class NbTabTimeline {
  final List<NbMidiEvent> events;
  final List<int> masterBarSequence;
  final List<int> barStartTicks;
  final int totalTicks;
  final double durationMs;
  final List<NbTempoPoint> tempoMap;

  NbTabTimeline._({
    required this.events,
    required this.masterBarSequence,
    required this.barStartTicks,
    required this.totalTicks,
    required this.durationMs,
    required this.tempoMap,
  });

  /// Builds a timeline from [score]. [trackIndices] optionally limits playback
  /// to specific track indices (muted/solo rules still apply).
  factory NbTabTimeline.fromScore(Score score, {List<int>? trackIndices}) {
    final bars = score.masterBars;
    final sequence = _unroll(bars);
    final barTicks = [for (final mb in bars) _masterBarTicks(mb)];

    final hasSolo = score.tracks.any((t) => t.playbackInfo.isSolo);
    final allowed = trackIndices?.toSet();
    final tracks = <Track>[];
    for (final track in score.tracks) {
      final info = track.playbackInfo;
      final muted = info.isMute || (hasSolo && !info.isSolo);
      if (muted) continue;
      if (allowed != null && !allowed.contains(track.index)) continue;
      tracks.add(track);
    }

    final barStarts = <int>[];
    var totalTicks = 0;
    for (final barIdx in sequence) {
      barStarts.add(totalTicks);
      totalTicks += barIdx < barTicks.length ? barTicks[barIdx] : 3840;
    }

    final events = <NbMidiEvent>[];
    final initialTempo = score.tempo > 0 ? score.tempo.toDouble() : 120.0;
    events.add(NbMidiEvent(
      type: NbMidiEventType.tempo,
      tick: 0,
      value: initialTempo,
    ));

    for (final track in tracks) {
      final info = track.playbackInfo;
      events.add(NbMidiEvent(
        type: NbMidiEventType.program,
        tick: 0,
        trackIndex: track.index,
        channel: info.primaryChannel,
        value: info.program.toDouble(),
        bank: info.bank,
      ));
    }

    final spans = <_NoteSpan>[];
    final openTies = <String, _NoteSpan>{};
    var previousBarIndex = -1;

    for (var occ = 0; occ < sequence.length; occ++) {
      final barIdx = sequence[occ];
      if (barIdx < 0 || barIdx >= bars.length) continue;
      if (barIdx <= previousBarIndex) openTies.clear();
      previousBarIndex = barIdx;

      final masterBar = bars[barIdx];
      final occStart = barStarts[occ];
      final occTicks = barTicks[barIdx];

      for (final a in masterBar.tempoAutomations) {
        if (a.type == AutomationType.tempo && a.value > 0) {
          final pos = a.ratioPosition.clamp(0.0, 1.0);
          events.add(NbMidiEvent(
            type: NbMidiEventType.tempo,
            tick: occStart + (occTicks * pos).round(),
            value: a.value,
          ));
        }
      }

      for (final track in tracks) {
        final info = track.playbackInfo;
        for (var s = 0; s < track.staves.length; s++) {
          final staff = track.staves[s];
          if (barIdx >= staff.measures.length) continue;
          final measure = staff.measures[barIdx];
          if (measure.voices.isEmpty) continue;
          final voice = measure.voices.firstWhere(
            (v) => !v.isEmpty,
            orElse: () => measure.voices.first,
          );
          if (voice.beats.isEmpty) continue;

          for (final span in _beatSpans(voice, masterBar.tripletFeel)) {
            final beat = span.beat;
            final beatStart = occStart + span.startTick;

            for (final a in beat.automations) {
              if (a.type == AutomationType.tempo && a.value > 0) {
                events.add(NbMidiEvent(
                  type: NbMidiEventType.tempo,
                  tick: beatStart,
                  value: a.value,
                ));
              }
            }

            if (beat.notes.isEmpty) continue;

            events.add(NbMidiEvent(
              type: NbMidiEventType.dynamics,
              tick: beatStart,
              trackIndex: track.index,
              channel: info.primaryChannel,
              value: beat.dynamics.midiVelocity.toDouble(),
            ));

            for (final note in beat.notes) {
              final pitch = _notePitch(staff, note);
              if (pitch == null) continue;
              final key = '${track.index}:$s:${note.string}';
              final tieOpen = openTies.remove(key);
              if (note.isTieDestination && tieOpen != null) {
                tieOpen.endTick = math.max(
                  tieOpen.endTick,
                  beatStart + span.durationTicks,
                );
                if (note.isTieOrigin) openTies[key] = tieOpen;
                continue;
              }

              final noteSpan = _NoteSpan(
                trackIndex: track.index,
                channel: info.primaryChannel,
                pitch: pitch,
                velocity: note.dynamics.midiVelocity,
                startTick: beatStart,
                endTick: beatStart + span.durationTicks,
                stringIndex: note.string,
              );
              spans.add(noteSpan);
              if (note.isTieOrigin) openTies[key] = noteSpan;

              if (note.bendPoints.isNotEmpty && !note.isTieDestination) {
                for (final bp in note.bendPoints) {
                  final ratio = bp.offset.clamp(0, 60) / 60.0;
                  final bendTick =
                      beatStart + (span.durationTicks * ratio).round();
                  final semitones = bp.value / 2.0;
                  final bend14 = (semitones / 2.0 * 8192)
                      .round()
                      .clamp(-8192, 8191);
                  events.add(NbMidiEvent(
                    type: NbMidiEventType.bend,
                    tick: bendTick,
                    trackIndex: track.index,
                    channel: info.primaryChannel,
                    value: bend14.toDouble(),
                  ));
                }
              }
            }
          }
        }
      }
    }

    for (final span in spans) {
      events.add(NbMidiEvent(
        type: NbMidiEventType.noteOn,
        tick: span.startTick,
        trackIndex: span.trackIndex,
        channel: span.channel,
        note: span.pitch,
        velocity: span.velocity,
        value: span.velocity.toDouble(),
        stringIndex: span.stringIndex,
      ));
      events.add(NbMidiEvent(
        type: NbMidiEventType.noteOff,
        tick: math.max(span.endTick, span.startTick + 1),
        trackIndex: span.trackIndex,
        channel: span.channel,
        note: span.pitch,
        stringIndex: span.stringIndex,
      ));
    }

    events.sort((a, b) {
      var c = a.tick.compareTo(b.tick);
      if (c != 0) return c;
      c = _priority(a.type).compareTo(_priority(b.type));
      if (c != 0) return c;
      c = a.trackIndex.compareTo(b.trackIndex);
      if (c != 0) return c;
      c = (a.note ?? -1).compareTo(b.note ?? -1);
      if (c != 0) return c;
      return (a.stringIndex ?? 0).compareTo(b.stringIndex ?? 0);
    });

    final tempoMap = <NbTempoPoint>[];
    var currentBpm = initialTempo;
    tempoMap.add(NbTempoPoint(0, 0.0, currentBpm));
    var lastTick = 0;
    var lastTime = 0.0;
    var i = 0;
    while (i < events.length) {
      final tick = events[i].tick;
      lastTime += (tick - lastTick) * 60000.0 / (currentBpm * 960.0);
      lastTick = tick;

      var j = i;
      while (j < events.length && events[j].tick == tick) {
        events[j].timeMs = lastTime;
        j++;
      }

      var tempoChanged = false;
      for (var k = i; k < j; k++) {
        if (events[k].type == NbMidiEventType.tempo && events[k].value > 0) {
          currentBpm = events[k].value.clamp(1.0, 1000.0);
          tempoChanged = true;
        }
      }
      if (tempoChanged) {
        if (tempoMap.last.tick == tick) {
          tempoMap[tempoMap.length - 1] =
              NbTempoPoint(tick, lastTime, currentBpm);
        } else {
          tempoMap.add(NbTempoPoint(tick, lastTime, currentBpm));
        }
      }
      i = j;
    }

    final tailTick = math.max(totalTicks, lastTick);
    final durationMs = lastTime +
        (tailTick - lastTick) * 60000.0 / (currentBpm * 960.0);

    return NbTabTimeline._(
      events: List.unmodifiable(events),
      masterBarSequence: List.unmodifiable(sequence),
      barStartTicks: List.unmodifiable(barStarts),
      totalTicks: totalTicks,
      durationMs: durationMs,
      tempoMap: List.unmodifiable(tempoMap),
    );
  }

  /// Playback position for [tick] on the unrolled timeline.
  NbPlaybackPosition positionAtTick(int tick) {
    final clamped = tick.clamp(0, totalTicks);
    if (masterBarSequence.isEmpty) {
      return NbPlaybackPosition(
        absoluteTick: clamped,
        masterBarIndex: 0,
        tickOffsetInBar: 0,
        timeMs: 0,
      );
    }

    var occ = 0;
    for (var i = 0; i < barStartTicks.length; i++) {
      if (barStartTicks[i] <= clamped) {
        occ = i;
      } else {
        break;
      }
    }
    final barIndex = masterBarSequence[occ];
    final start = barStartTicks[occ];
    final end = occ + 1 < barStartTicks.length
        ? barStartTicks[occ + 1]
        : totalTicks;
    final offset = (clamped - start).clamp(0, math.max(0, end - start));

    return NbPlaybackPosition(
      absoluteTick: clamped,
      masterBarIndex: barIndex,
      tickOffsetInBar: offset.toDouble(),
      timeMs: timeMsAtTick(clamped),
    );
  }

  /// Converts a [masterBarIndex] and optional [tickOffsetInBar] back to the
  /// first matching absolute tick on the unrolled timeline, or null if not found.
  int? tickAtMasterBar(int masterBarIndex, [double tickOffsetInBar = 0]) {
    for (var i = 0; i < masterBarSequence.length; i++) {
      if (masterBarSequence[i] == masterBarIndex) {
        final start = barStartTicks[i];
        final end = i + 1 < barStartTicks.length ? barStartTicks[i + 1] : totalTicks;
        return (start + tickOffsetInBar.round()).clamp(start, math.max(start, end));
      }
    }
    return null;
  }

  /// Forces cursor/audio callback position for [ms] of playback time.
  NbPlaybackPosition positionAtTimeMs(double ms) =>
      positionAtTick(tickAtTimeMs(ms));

  /// Converts an absolute tick to milliseconds using the tempo map.
  double timeMsAtTick(int tick) {
    if (tempoMap.isEmpty) return 0;
    var seg = tempoMap.first;
    for (final p in tempoMap) {
      if (p.tick <= tick) {
        seg = p;
      } else {
        break;
      }
    }
    return seg.timeMs +
        (tick - seg.tick) * 60000.0 / (seg.bpm * 960.0);
  }

  /// Converts milliseconds to an absolute tick using the tempo map.
  int tickAtTimeMs(double ms) {
    if (ms <= 0 || tempoMap.isEmpty) return 0;
    if (ms >= durationMs) return totalTicks;
    var seg = tempoMap.first;
    for (final p in tempoMap) {
      if (p.timeMs <= ms) {
        seg = p;
      } else {
        break;
      }
    }
    final tick = seg.tick +
        (ms - seg.timeMs) * seg.bpm * 960.0 / 60000.0;
    return tick.round().clamp(0, totalTicks);
  }

  static int _priority(NbMidiEventType type) => switch (type) {
        NbMidiEventType.tempo => 0,
        NbMidiEventType.program => 1,
        NbMidiEventType.bend => 2,
        NbMidiEventType.dynamics => 3,
        NbMidiEventType.noteOff => 4,
        NbMidiEventType.noteOn => 5,
      };

  static int _masterBarTicks(MasterBar mb) {
    final num = mb.timeSignatureNumerator <= 0 ? 4 : mb.timeSignatureNumerator;
    final den = mb.timeSignatureDenominator <= 0 ? 4 : mb.timeSignatureDenominator;
    return ((3840 * num) / den).round();
  }

  static int? _notePitch(Staff staff, Note note) {
    final index = note.string - 1;
    final tuning = staff.stringTuning.tunings;
    if (index < 0 || index >= tuning.length) return null;
    final pitch = tuning[index] + note.fret + staff.capo;
    return pitch < 0 || pitch > 127 ? null : pitch;
  }

  static List<_BeatSpan> _beatSpans(Voice voice, TripletFeel feel) {
    if (voice.beats.isEmpty) return const [];

    final raw = <({Beat beat, int duration})>[];
    for (final beat in voice.beats) {
      var d = beat.duration.ticks.toDouble();
      if (beat.dots > 0) d *= 2.0 - 1.0 / (1 << beat.dots);
      if (beat.tupletNumerator > 0 &&
          beat.tupletDenominator > 0 &&
          beat.tupletNumerator != beat.tupletDenominator) {
        d = d * beat.tupletDenominator / beat.tupletNumerator;
      }
      raw.add((beat: beat, duration: math.max(1, d.round())));
    }

    final rawStart = <int>[];
    var acc = 0;
    for (final r in raw) {
      rawStart.add(acc);
      acc += r.duration;
    }

    final durations = [for (final r in raw) r.duration];
    if (feel != TripletFeel.none) {
      final isEighth = feel == TripletFeel.triplet8th ||
          feel == TripletFeel.dotted8th ||
          feel == TripletFeel.scottish8th;
      final interval = isEighth
          ? DurationValue.eighth.ticks
          : DurationValue.sixteenth.ticks;
      final pair = switch (feel) {
        TripletFeel.triplet8th => (640, 320),
        TripletFeel.dotted8th => (720, 240),
        TripletFeel.scottish8th => (240, 720),
        TripletFeel.triplet16th => (320, 160),
        TripletFeel.dotted16th => (360, 120),
        TripletFeel.scottish16th => (120, 360),
        TripletFeel.none => (interval, interval),
      };
      for (var i = 0; i + 1 < raw.length; i++) {
        final beat = raw[i].beat;
        final plain = beat.dots == 0 &&
            (beat.tupletNumerator <= 1 ||
                beat.tupletNumerator == beat.tupletDenominator);
        if (!plain || raw[i].duration != interval) continue;
        if (raw[i + 1].duration != interval) continue;
        if (rawStart[i] % (interval * 2) != 0) continue;
        if (rawStart[i + 1] != rawStart[i] + interval) continue;
        durations[i] = pair.$1;
        durations[i + 1] = pair.$2;
        i++;
      }
    }

    final spans = <_BeatSpan>[];
    var t = 0;
    for (var i = 0; i < raw.length; i++) {
      spans.add(_BeatSpan(raw[i].beat, t, durations[i]));
      t += durations[i];
    }
    return spans;
  }

  static List<int> _unroll(List<MasterBar> bars) {
    if (bars.isEmpty) return const [];
    final groups = _buildRepeatGroups(bars);
    final out = <int>[];
    final stack = <_RepeatState>[];
    final onStack = <_RepeatGroup>{};
    var previousAlternateEndings = 0;
    var index = 0;

    while (index < bars.length) {
      final masterBar = bars[index];
      final group = groups[index];
      var alt = masterBar.alternateEndings;
      if (alt == 0) alt = previousAlternateEndings;
      var shouldPlay = true;

      if (group != null &&
          masterBar.isRepeatStart &&
          group.opening == index &&
          group.closed) {
        if (!onStack.contains(group)) {
          stack.add(_RepeatState(group));
          onStack.add(group);
          previousAlternateEndings = 0;
          alt = masterBar.alternateEndings;
        }
      }

      if (stack.isNotEmpty && alt != 0) {
        final repeat = stack.last;
        final iteration = repeat.iterations[repeat.closingIndex];
        previousAlternateEndings = alt;
        shouldPlay = (alt & (1 << iteration)) != 0;
      }

      if (shouldPlay) out.add(index);

      final extraRepeats = masterBar.repeatCount - 1;
      if (stack.isNotEmpty && extraRepeats > 0) {
        final repeat = stack.last;
        final iteration = repeat.iterations[repeat.closingIndex];
        if (iteration < extraRepeats) {
          repeat.iterations[repeat.closingIndex] = iteration + 1;
          for (var k = 0; k < repeat.closingIndex; k++) {
            repeat.iterations[k] = 0;
          }
          repeat.closingIndex = 0;
          previousAlternateEndings = 0;
          index = repeat.group.opening;
          continue;
        }
        if (repeat.closingIndex < repeat.group.closings.length - 1) {
          repeat.closingIndex++;
          index++;
          continue;
        }
        stack.removeLast();
        onStack.remove(repeat.group);
        index++;
        continue;
      }
      index++;
    }

    return out;
  }

  static List<_RepeatGroup?> _buildRepeatGroups(List<MasterBar> bars) {
    final groups = List<_RepeatGroup?>.filled(bars.length, null);
    final opened = <_RepeatGroup>[];
    var properlyOpened = 0;
    _RepeatGroup? current;

    for (var i = 0; i < bars.length; i++) {
      final masterBar = bars[i];
      if (masterBar.isRepeatStart) {
        if (current != null && current.closed) {
          if (opened.isNotEmpty) opened.removeLast();
          properlyOpened = math.max(0, properlyOpened - 1);
          current = null;
        }
        current = _RepeatGroup(i);
        opened.add(current);
        properlyOpened++;
      } else if (current == null) {
        current = _RepeatGroup(i);
        opened.add(current);
      }

      groups[i] = current;
      if (masterBar.repeatCount > 0) {
        current.closings.add(i);
        current.closed = true;
      }

      if (masterBar.repeatCount > 0 && properlyOpened > 1) {
        opened.removeLast();
        properlyOpened--;
        current = opened.isNotEmpty ? opened.last : null;
      }
    }

    return groups;
  }
}
