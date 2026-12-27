import 'dart:async';

import 'audio_output.dart';
import 'timeline.dart';

/// Pure Dart playback clock that maps elapsed time to timeline ticks,
/// notifies position updates, and drives an optional [NbTabAudioOutput].
///
/// The clock does not depend on Flutter. UI layers can forward [onPosition]
/// to [ScoreLayout.cursorAtTick].
class NbTabPlaybackClock {
  final NbTabTimeline timeline;

  /// Optional audio backend notified of transport changes.
  NbTabAudioOutput? output;

  /// Called on every position update with the current tick and bar position.
  final void Function(NbPlaybackPosition position)? onPosition;

  /// Called once when playback reaches the end of the timeline.
  final void Function()? onComplete;

  final int Function()? _nowMs;
  final bool _autoTick;
  final Duration _interval;
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _timer;
  bool _isPlaying = false;
  double _anchorTimeMs = 0.0;
  int _anchorNowMs = 0;
  double _timeMs = 0.0;
  NbPlaybackPosition _position;
  bool _loaded = false;

  NbTabPlaybackClock({
    required this.timeline,
    this.output,
    this.onPosition,
    this.onComplete,
    int Function()? nowMs,
    Duration interval = const Duration(milliseconds: 16),
    bool autoTick = true,
  })  : _nowMs = nowMs,
        _autoTick = autoTick,
        _interval = interval,
        _position = timeline.positionAtTick(0);

  bool get isPlaying => _isPlaying;
  NbPlaybackPosition get position => _position;
  int get currentTick => _position.absoluteTick;
  double get currentTimeMs => _timeMs;

  int _now() => _nowMs != null ? _nowMs!() : _stopwatch.elapsedMilliseconds;

  void play() {
    if (_isPlaying) return;
    if (_timeMs >= timeline.durationMs) {
      _timeMs = 0.0;
      _position = timeline.positionAtTick(0);
    }
    if (!_autoTick || _nowMs == null) {
      _stopwatch
        ..reset()
        ..start();
    }
    _anchorTimeMs = _timeMs;
    _anchorNowMs = _now();
    _isPlaying = true;
    if (!_loaded) {
      output?.load(timeline);
      _loaded = true;
    }
    output?.play();
    if (_autoTick) {
      _timer ??= Timer.periodic(_interval, (_) => update());
    }
  }

  void pause() {
    if (!_isPlaying) return;
    update();
    if (!_isPlaying) return;
    _isPlaying = false;
    _timer?.cancel();
    _timer = null;
    _stopwatch.stop();
    output?.pause();
  }

  void stop() {
    _isPlaying = false;
    _timer?.cancel();
    _timer = null;
    _stopwatch
      ..stop()
      ..reset();
    _timeMs = 0.0;
    _position = timeline.positionAtTick(0);
    output?.stop();
    onPosition?.call(_position);
  }

  void seekTick(int tick) {
    final clamped = tick.clamp(0, timeline.totalTicks);
    _timeMs = timeline.timeMsAtTick(clamped);
    _position = timeline.positionAtTick(clamped);
    if (_isPlaying) {
      _anchorTimeMs = _timeMs;
      _anchorNowMs = _now();
    }
    final out = output;
    if (out is NbTabSeekableAudioOutput) {
      out.seek(_timeMs);
    }
    onPosition?.call(_position);
  }

  /// Recomputes the timeline position from the clock. Call this from a UI
  /// ticker, or let the periodic timer call it.
  void update() {
    if (!_isPlaying) return;
    final elapsed = _now() - _anchorNowMs;
    final nextMs =
        (_anchorTimeMs + elapsed).clamp(0.0, timeline.durationMs).toDouble();
    _timeMs = nextMs;
    final tick = timeline.tickAtTimeMs(nextMs);
    final resolved = timeline.positionAtTick(tick);
    _position = NbPlaybackPosition(
      absoluteTick: tick,
      masterBarIndex: resolved.masterBarIndex,
      tickOffsetInBar: resolved.tickOffsetInBar,
      timeMs: nextMs,
    );
    onPosition?.call(_position);
    if (nextMs >= timeline.durationMs) {
      _isPlaying = false;
      _timer?.cancel();
      _timer = null;
      _stopwatch.stop();
      output?.stop();
      onComplete?.call();
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _isPlaying = false;
    _stopwatch.stop();
    output?.stop();
  }
}
