import 'dart:math' as math;
import 'dart:typed_data';

import 'timeline.dart';

class _ActiveVoice {
  final int channel;
  final int note;
  final int startSample;
  final int endSample;
  final double frequency;
  final double amplitude;
  final bool isDrum;

  _ActiveVoice({
    required this.channel,
    required this.note,
    required this.startSample,
    required this.endSample,
    required this.frequency,
    required this.amplitude,
    required this.isDrum,
  });
}

/// Pure Dart polyphonic PCM/WAV renderer for a [NbTabTimeline].
///
/// Renders pitched notes using a lightweight damped-harmonic plucked string
/// model and MIDI channel 9 drums using short percussive bursts. Zero Flutter
/// dependencies so it can run on a background `Isolate`.
class NbTabPcmSynth {
  final int sampleRate;
  final double masterGain;

  const NbTabPcmSynth({
    this.sampleRate = 22050,
    this.masterGain = 0.25,
  });

  /// Converts a MIDI note number (0..127) to frequency in Hz.
  static double midiToFrequency(int note) =>
      440.0 * math.pow(2.0, (note - 69) / 12.0);

  /// Renders [timeline] (or the slice `[startMs, endMs]`) to 16-bit mono PCM.
  Int16List renderPcm(
    NbTabTimeline timeline, {
    double startMs = 0.0,
    double? endMs,
  }) {
    final totalMs = endMs ?? timeline.durationMs;
    final durationMs = math.max(0.0, totalMs - startMs);
    final totalSamples = (durationMs * sampleRate / 1000.0).ceil();
    if (totalSamples <= 0) return Int16List(0);

    final mix = Float32List(totalSamples);
    final active = <int, _ActiveVoice>{};
    final voices = <_ActiveVoice>[];

    int keyFor(int ch, int note) => (ch << 8) | (note & 0xFF);
    int msToSample(double ms) => ((ms - startMs) * sampleRate / 1000.0).round();

    for (final ev in timeline.events) {
      if (ev.note == null) continue;
      final note = ev.note!;
      final ch = ev.channel;
      final key = keyFor(ch, note);

      if (ev.type == NbMidiEventType.noteOn) {
        // Close any still-open voice with the same channel+note.
        final prev = active.remove(key);
        if (prev != null) {
          voices.add(_ActiveVoice(
            channel: prev.channel,
            note: prev.note,
            startSample: prev.startSample,
            endSample: math.max(prev.startSample + 1, msToSample(ev.timeMs)),
            frequency: prev.frequency,
            amplitude: prev.amplitude,
            isDrum: prev.isDrum,
          ));
        }
        final vel = ((ev.velocity ?? 90) / 127.0).clamp(0.05, 1.0);
        final isDrum = ch == 9;
        active[key] = _ActiveVoice(
          channel: ch,
          note: note,
          startSample: msToSample(ev.timeMs),
          endSample: totalSamples,
          frequency: midiToFrequency(note),
          amplitude: vel * masterGain,
          isDrum: isDrum,
        );
      } else if (ev.type == NbMidiEventType.noteOff) {
        final prev = active.remove(key);
        if (prev != null) {
          final end = msToSample(ev.timeMs);
          voices.add(_ActiveVoice(
            channel: prev.channel,
            note: prev.note,
            startSample: prev.startSample,
            endSample: math.max(prev.startSample + 1, end),
            frequency: prev.frequency,
            amplitude: prev.amplitude,
            isDrum: prev.isDrum,
          ));
        }
      }
    }
    voices.addAll(active.values);

    final twoPiOverSr = 2.0 * math.pi / sampleRate;
    final attackSamples = math.max(1, (0.004 * sampleRate).round());
    final releaseSamples = math.max(1, (0.025 * sampleRate).round());

    for (final v in voices) {
      final start = v.startSample.clamp(0, totalSamples);
      final rawEnd = v.isDrum
          ? math.min(v.endSample, v.startSample + (0.14 * sampleRate).round())
          : v.endSample;
      final end = math.min(totalSamples, rawEnd + (v.isDrum ? 0 : releaseSamples));
      if (end <= start) continue;

      final w = v.frequency * twoPiOverSr;
      if (v.isDrum) {
        final isKick = v.note <= 36;
        final isHat = v.note >= 42 && v.note <= 46;
        var seed = (v.startSample * 1103515245 + 12345) & 0x7fffffff;
        for (var i = start; i < end; i++) {
          final local = i - v.startSample;
          final t = local / sampleRate;
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final noise = (seed / 0x3fffffff) - 1.0;
          final double sample;
          if (isKick) {
            final env = math.exp(-t * 28.0);
            sample = math.sin(2.0 * math.pi * (55.0 + 95.0 * math.exp(-t * 35.0)) * t) * env;
          } else if (isHat) {
            sample = noise * math.exp(-t * 65.0) * 0.45;
          } else {
            sample = noise * math.exp(-t * 32.0) * 0.7;
          }
          mix[i] += (sample * v.amplitude).toDouble();
        }
      } else {
        for (var i = start; i < end; i++) {
          final local = i - v.startSample;
          final t = local / sampleRate;
          double env;
          if (local < attackSamples) {
            env = local / attackSamples;
          } else if (i >= rawEnd) {
            env = math.max(0.0, 1.0 - (i - rawEnd) / releaseSamples) *
                math.exp(-t * 2.6);
          } else {
            env = math.exp(-t * 2.6);
          }
          // Fundamental + warm 2nd/3rd harmonics for a guitar-like timbre.
          final phase = w * local;
          final body = math.sin(phase) +
              0.42 * math.sin(phase * 2.0) * math.exp(-t * 4.0) +
              0.18 * math.sin(phase * 3.0) * math.exp(-t * 7.0);
          mix[i] += (body * 0.62 * env * v.amplitude).toDouble();
        }
      }
    }

    final out = Int16List(totalSamples);
    for (var i = 0; i < totalSamples; i++) {
      // Soft clip via tanh-like curve to prevent harsh digital distortion.
      final x = mix[i];
      final limited = x / (1.0 + x.abs() * 0.4);
      out[i] = (limited.clamp(-1.0, 1.0) * 32767.0).round();
    }
    return out;
  }

  /// Renders [timeline] into a complete 16-bit mono RIFF/WAVE byte buffer.
  Uint8List renderWav(
    NbTabTimeline timeline, {
    double startMs = 0.0,
    double? endMs,
  }) {
    final pcm = renderPcm(timeline, startMs: startMs, endMs: endMs);
    return encodeWav(pcm, sampleRate: sampleRate);
  }

  /// Wraps 16-bit signed mono [pcm] samples into a standard RIFF/WAVE buffer.
  static Uint8List encodeWav(Int16List pcm, {int sampleRate = 22050}) {
    final dataBytes = pcm.length * 2;
    final buffer = ByteData(44 + dataBytes);

    // RIFF header
    buffer.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    buffer.setUint32(8, 0x57415645, Endian.big); // "WAVE"

    // fmt chunk
    buffer.setUint32(12, 0x666d7420, Endian.big); // "fmt "
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    buffer.setUint16(22, 1, Endian.little); // NumChannels = 1
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
    buffer.setUint16(32, 2, Endian.little); // BlockAlign
    buffer.setUint16(34, 16, Endian.little); // BitsPerSample

    // data chunk
    buffer.setUint32(36, 0x64617461, Endian.big); // "data"
    buffer.setUint32(40, dataBytes, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      buffer.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return buffer.buffer.asUint8List();
  }
}
