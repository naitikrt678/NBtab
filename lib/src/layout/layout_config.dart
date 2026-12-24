import 'dart:math' as math;

/// Controls how systems and measures flow across the canvas.
enum LayoutMode {
  /// Multi-system vertical wrapping constrained by [NbLayoutConfig.viewportWidth].
  page,

  /// Single-row horizontal progression without line wrapping.
  horizontal,
}

/// Controls which notation staves are laid out for each track.
enum StaveDisplayMode {
  /// Guitar tablature staff only.
  tabOnly,

  /// Standard 5-line musical notation staff only.
  scoreOnly,

  /// Standard notation stacked above guitar tablature.
  scoreAndTab,
}

/// Outer padding around the score layout in logical pixels.
class NbPadding {
  final double top;
  final double right;
  final double bottom;
  final double left;

  const NbPadding(this.top, this.right, this.bottom, this.left);

  const NbPadding.all(double value)
      : top = value,
        right = value,
        bottom = value,
        left = value;

  const NbPadding.symmetric({double horizontal = 0.0, double vertical = 0.0})
      : top = vertical,
        right = horizontal,
        bottom = vertical,
        left = horizontal;

  double get horizontal => left + right;
  double get vertical => top + bottom;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NbPadding &&
          top == other.top &&
          right == other.right &&
          bottom == other.bottom &&
          left == other.left;

  @override
  int get hashCode => Object.hash(top, right, bottom, left);
}

/// Immutable configuration controlling score layout computation.
class NbLayoutConfig {
  final LayoutMode mode;
  final double viewportWidth;
  final double scale;
  final List<int>? activeTrackIndices;
  final StaveDisplayMode staveDisplayMode;
  final int barsPerRow;
  final double stretchForce;
  final double spacingRatio;
  final double lastSystemFillThreshold;
  final NbPadding padding;

  /// Standard notation staff space in logical pixels (SMuFL 1sp = musicFontSize / 4).
  final double oneStaffSpace;

  /// Guitar tablature inter-string spacing in logical pixels (~1.5 * oneStaffSpace).
  final double tabLineSpacing;

  const NbLayoutConfig({
    this.mode = LayoutMode.page,
    this.viewportWidth = 800.0,
    this.scale = 1.0,
    this.activeTrackIndices,
    this.staveDisplayMode = StaveDisplayMode.scoreAndTab,
    this.barsPerRow = -1,
    this.stretchForce = 1.0,
    this.spacingRatio = math.sqrt2,
    this.lastSystemFillThreshold = 0.7,
    this.padding = const NbPadding.all(16.0),
    this.oneStaffSpace = 9.0,
    this.tabLineSpacing = 13.0,
  })  : assert(viewportWidth > 0, 'viewportWidth must be positive'),
        assert(scale > 0, 'scale must be positive'),
        assert(stretchForce > 0, 'stretchForce must be positive');

  NbLayoutConfig copyWith({
    LayoutMode? mode,
    double? viewportWidth,
    double? scale,
    List<int>? activeTrackIndices,
    bool clearActiveTrackIndices = false,
    StaveDisplayMode? staveDisplayMode,
    int? barsPerRow,
    double? stretchForce,
    double? spacingRatio,
    double? lastSystemFillThreshold,
    NbPadding? padding,
    double? oneStaffSpace,
    double? tabLineSpacing,
  }) {
    return NbLayoutConfig(
      mode: mode ?? this.mode,
      viewportWidth: viewportWidth ?? this.viewportWidth,
      scale: scale ?? this.scale,
      activeTrackIndices: clearActiveTrackIndices
          ? null
          : (activeTrackIndices ?? this.activeTrackIndices),
      staveDisplayMode: staveDisplayMode ?? this.staveDisplayMode,
      barsPerRow: barsPerRow ?? this.barsPerRow,
      stretchForce: stretchForce ?? this.stretchForce,
      spacingRatio: spacingRatio ?? this.spacingRatio,
      lastSystemFillThreshold:
          lastSystemFillThreshold ?? this.lastSystemFillThreshold,
      padding: padding ?? this.padding,
      oneStaffSpace: oneStaffSpace ?? this.oneStaffSpace,
      tabLineSpacing: tabLineSpacing ?? this.tabLineSpacing,
    );
  }
}
