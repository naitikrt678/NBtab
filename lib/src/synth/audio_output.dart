import 'timeline.dart';

/// Abstract audio backend for score playback.
///
/// Implement this to route a [NbTabTimeline] to a native MIDI player, a
/// platform channel, or a custom DSP engine.
abstract class NbTabAudioOutput {
  /// Receives the generated timeline before playback starts.
  void load(NbTabTimeline timeline);

  /// Starts or resumes playback.
  void play();

  /// Pauses playback at the current position.
  void pause();

  /// Stops playback and releases the current position.
  void stop();

  /// Releases backend resources.
  void dispose();
}

/// Optional extension for [NbTabAudioOutput] backends that support seeking.
abstract class NbTabSeekableAudioOutput implements NbTabAudioOutput {
  /// Seeks playback to [timeMs] from the start of the loaded timeline.
  void seek(double timeMs);
}
