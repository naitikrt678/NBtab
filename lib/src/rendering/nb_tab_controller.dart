import 'package:flutter/foundation.dart';

import '../layout/layout.dart';
import '../model/score.dart';
import '../synth/synth.dart';
import 'score_painter.dart';

/// State holder for [NbTabViewer]: score, layout configuration, zoom, active
/// tracks, layout mode, and the cached immutable [ScoreLayout].
class NbTabController extends ChangeNotifier {
  static const double minZoom = 0.25;
  static const double maxZoom = 4.0;

  NbTabController({
    Score? score,
    NbLayoutConfig config = const NbLayoutConfig(),
    NbScoreTheme theme = const NbScoreTheme(),
  })  : _score = score,
        _config = config,
        _theme = theme;

  Score? _score;
  NbLayoutConfig _config;
  NbScoreTheme _theme;
  ScoreLayout? _layout;
  NbTabTimeline? _timeline;
  NbTabTimeline? _clockTimeline;
  NbTabPlaybackClock? _clock;
  NbTabAudioOutput? _audioOutput;
  CursorPosition? _cursor;

  Score? get score => _score;
  NbLayoutConfig get config => _config;
  NbScoreTheme get theme => _theme;

  /// Current immutable layout, computed lazily from [score] and [config].
  ScoreLayout get layout => _layout ??= ScoreLayoutEngine.compute(
        _score ?? Score(),
        _config,
      );

  /// Deterministic playback timeline, computed lazily from [score].
  NbTabTimeline get timeline =>
      _timeline ??= NbTabTimeline.fromScore(_score ?? Score());

  /// Current playback cursor resolved via [ScoreLayout.cursorAtTick], or null.
  CursorPosition? get cursor => _cursor;

  bool get isPlaying => _clock?.isPlaying ?? false;
  int get playbackTick => _clock?.currentTick ?? 0;

  double get zoom => _config.scale;
  LayoutMode get layoutMode => _config.mode;
  StaveDisplayMode get staveDisplayMode => _config.staveDisplayMode;
  List<int>? get activeTrackIndices => _config.activeTrackIndices;
  double get viewportWidth => _config.viewportWidth;

  set score(Score? value) {
    if (identical(_score, value)) return;
    _score = value;
    _resetPlayback();
    _invalidate();
  }

  set zoom(double value) {
    final next = value.clamp(minZoom, maxZoom).toDouble();
    if (next == _config.scale) return;
    _config = _config.copyWith(scale: next);
    _invalidate();
  }

  set layoutMode(LayoutMode mode) {
    if (mode == _config.mode) return;
    _config = _config.copyWith(mode: mode);
    _invalidate();
  }

  set staveDisplayMode(StaveDisplayMode mode) {
    if (mode == _config.staveDisplayMode) return;
    _config = _config.copyWith(staveDisplayMode: mode);
    _invalidate();
  }

  set viewportWidth(double width) {
    if (width <= 0 || width == _config.viewportWidth) return;
    _config = _config.copyWith(viewportWidth: width);
    _invalidate();
  }

  set activeTrackIndices(List<int>? indices) {
    _config = indices == null
        ? _config.copyWith(clearActiveTrackIndices: true)
        : _config.copyWith(activeTrackIndices: List.unmodifiable(indices));
    _invalidate();
  }

  set theme(NbScoreTheme value) {
    if (value == _theme) return;
    _theme = value;
    notifyListeners();
  }

  void updateConfig(NbLayoutConfig config) {
    _config = config;
    _invalidate();
  }

  NbTabPlaybackClock _ensureClock() {
    final current = timeline;
    if (_clock == null || !identical(_clockTimeline, current)) {
      _clock?.dispose();
      _clockTimeline = current;
      _clock = NbTabPlaybackClock(
        timeline: current,
        output: _audioOutput,
        onPosition: _onPlaybackPosition,
      );
    } else {
      _clock!.output = _audioOutput;
    }
    return _clock!;
  }

  /// Starts or resumes playback of [timeline], driving [cursor] from the clock.
  void play({NbTabAudioOutput? output}) {
    if (output != null) _audioOutput = output;
    _ensureClock().play();
    notifyListeners();
  }

  void pause() {
    _clock?.pause();
    notifyListeners();
  }

  void stop() {
    _clock?.stop();
    _cursor = null;
    notifyListeners();
  }

  /// Moves the playback cursor to [tick] on the unrolled timeline.
  void seekTick(int tick) {
    _ensureClock().seekTick(tick);
    notifyListeners();
  }

  /// Clears the cached timeline and cursor, e.g. after changing track mute/solo.
  void refreshTimeline() {
    _resetPlayback();
    notifyListeners();
  }

  void _onPlaybackPosition(NbPlaybackPosition position) {
    _cursor = layout.cursorAtTick(
      position.masterBarIndex,
      position.tickOffsetInBar,
    );
    notifyListeners();
  }

  void _resetPlayback() {
    _clock?.dispose();
    _clock = null;
    _clockTimeline = null;
    _timeline = null;
    _cursor = null;
  }

  void _invalidate() {
    _layout = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _clock?.dispose();
    _clock = null;
    super.dispose();
  }
}
