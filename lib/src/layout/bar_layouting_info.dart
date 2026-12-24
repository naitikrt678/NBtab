import 'dart:math' as math;

import '../model/beat.dart';

/// A horizontal spacing spring anchored at a rhythmic [timePosition] (in ticks).
///
/// Multiple voices, staves, and tracks sharing the same [timePosition] within a
/// master bar merge their pre/post width requirements into one [Spring],
/// guaranteeing strict vertical beat alignment across the entire system.
class Spring {
  final int timePosition;
  double longestDuration = 0.0;
  double smallestDuration = 0.0;
  double springConstant = 0.0;
  double preBeatWidth = 0.0;
  double graceBeatWidth = 0.0;
  double postSpringWidth = 0.0;
  final Set<double> allDurations = {};

  Spring(this.timePosition);

  double get preSpringWidth => preBeatWidth + graceBeatWidth;
  double get springWidth => preSpringWidth + postSpringWidth;
}

/// Pre-pass horizontal spacing solver for a single MasterBar across all active
/// tracks, staves, and polyphonic voices.
///
/// Implements alphaTab's Gourlay/Dorico power-law spring-and-rod model:
/// doubling a note's duration multiplies its horizontal space by `spacingRatio`.
class BarLayoutingInfo {
  static const double _defaultMinDuration = 30.0;
  static const double _defaultMinDurationWidth = 6.5;
  static const double _spacingRatioMin = 1.2;
  static const double _spacingRatioMax = 2.0;

  final double _spacingExponent;
  final Map<int, Spring> springs = {};
  final List<Spring> _timeSortedSprings = [];

  double preBeatSize = 0.0;
  double postBeatSize = 0.0;
  double minStretchForce = 0.0;
  double totalSpringConstant = 0.0;
  double _localMinDuration = _defaultMinDuration;
  double computedWithMinDuration = 0.0;

  double? _cachedForce;
  Map<int, double>? _cachedPositions;

  BarLayoutingInfo({double spacingRatio = math.sqrt2})
      : _spacingExponent = spacingExponentFromRatio(spacingRatio);

  double get localMinDuration => _localMinDuration;

  static double spacingExponentFromRatio(double spacingRatio) {
    final clamped = spacingRatio.clamp(_spacingRatioMin, _spacingRatioMax);
    return math.log(clamped) / math.ln2;
  }

  /// Effective rhythmic display duration in quarter-note ticks (quarter = 960).
  static double computeBeatDisplayTicks(Beat beat) {
    var ticks = beat.duration.ticks.toDouble();
    if (beat.dots > 0) {
      ticks *= 2.0 - 1.0 / (1 << beat.dots);
    }
    if (beat.tupletNumerator > 0 &&
        beat.tupletDenominator > 0 &&
        beat.tupletNumerator != beat.tupletDenominator) {
      ticks = ticks * beat.tupletDenominator / beat.tupletNumerator;
    }
    return ticks < 1.0 ? 1.0 : ticks;
  }

  Spring addSpring(
    int startTick,
    double durationTicks,
    double graceBeatWidth,
    double preBeatWidth,
    double postSpringWidth,
  ) {
    final safeDuration = durationTicks < 1.0 ? 1.0 : durationTicks;
    var spring = springs[startTick];
    if (spring == null) {
      spring = Spring(startTick)
        ..allDurations.add(safeDuration)
        ..smallestDuration = safeDuration
        ..longestDuration = safeDuration
        ..graceBeatWidth = graceBeatWidth
        ..preBeatWidth = preBeatWidth
        ..postSpringWidth = postSpringWidth;

      if (_timeSortedSprings.isNotEmpty && safeDuration < _localMinDuration) {
        _localMinDuration = safeDuration;
      } else if (_timeSortedSprings.isEmpty && safeDuration < _localMinDuration) {
        _localMinDuration = safeDuration;
      }

      springs[startTick] = spring;
      var insertPos = _timeSortedSprings.length;
      while (insertPos > 0 &&
          _timeSortedSprings[insertPos - 1].timePosition > startTick) {
        insertPos--;
      }
      _timeSortedSprings.insert(insertPos, spring);
    } else {
      if (spring.postSpringWidth < postSpringWidth) {
        spring.postSpringWidth = postSpringWidth;
      }
      if (spring.graceBeatWidth < graceBeatWidth) {
        spring.graceBeatWidth = graceBeatWidth;
      }
      if (spring.preBeatWidth < preBeatWidth) {
        spring.preBeatWidth = preBeatWidth;
      }
      if (safeDuration < spring.smallestDuration) {
        spring.smallestDuration = safeDuration;
      }
      if (safeDuration > spring.longestDuration) {
        spring.longestDuration = safeDuration;
      }
      spring.allDurations.add(safeDuration);
      if (safeDuration < _localMinDuration) {
        _localMinDuration = safeDuration;
      }
    }

    _cachedForce = null;
    _cachedPositions = null;
    return spring;
  }

  void finish() {
    _calculateSpringConstants(_localMinDuration);
    computedWithMinDuration = _localMinDuration;
  }

  void recomputeSpringConstants(double minDuration) {
    final safeMin = minDuration < 1.0 ? 1.0 : minDuration;
    _calculateSpringConstants(safeMin);
    computedWithMinDuration = safeMin;
    _cachedForce = null;
    _cachedPositions = null;
  }

  void _calculateSpringConstants(double minDuration) {
    if (_timeSortedSprings.isEmpty) {
      totalSpringConstant = -1.0;
      minStretchForce = -1.0;
      return;
    }

    var invTotalSpringConstant = 0.0;
    for (var i = 0; i < _timeSortedSprings.length; i++) {
      final current = _timeSortedSprings[i];
      final duration = i == _timeSortedSprings.length - 1
          ? current.longestDuration
          : (_timeSortedSprings[i + 1].timePosition - current.timePosition)
              .abs()
              .toDouble();
      current.springConstant =
          _calculateSpringConstant(current, duration, minDuration);
      invTotalSpringConstant += 1.0 / current.springConstant;
    }
    totalSpringConstant = 1.0 / invTotalSpringConstant;

    // Minimum force guaranteeing adjacent beats/accidentals/grace notes do not overlap.
    minStretchForce = 0.0;
    for (var i = 0; i < _timeSortedSprings.length; i++) {
      final current = _timeSortedSprings[i];
      var requiredSpace = i == _timeSortedSprings.length - 1
          ? current.postSpringWidth
          : current.postSpringWidth + _timeSortedSprings[i + 1].preSpringWidth;
      if (i == 0) {
        requiredSpace += current.preSpringWidth;
      }
      final requiredForce = requiredSpace * current.springConstant;
      if (requiredForce > minStretchForce) {
        minStretchForce = requiredForce;
      }
    }
  }

  double _calculateSpringConstant(
    Spring spring,
    double duration,
    double minDuration,
  ) {
    final safeDur = duration <= 0.0 ? 15.0 : duration;
    if (spring.smallestDuration <= 0.0) {
      spring.smallestDuration = safeDur;
    }
    final smallestDuration = spring.smallestDuration;
    final phi =
        math.pow(safeDur / minDuration, _spacingExponent).toDouble();
    return (smallestDuration / safeDur) *
        (1.0 / (phi * _defaultMinDurationWidth));
  }

  double spaceToForce(double space) {
    if (totalSpringConstant <= 0.0) return -1.0;
    var remaining = space;
    if (_timeSortedSprings.isNotEmpty) {
      remaining -= _timeSortedSprings[0].preSpringWidth;
    }
    return math.max(remaining, 0.0) * totalSpringConstant;
  }

  double calculateVoiceWidth(double force) {
    var width = 0.0;
    if (totalSpringConstant > 0.0) {
      width = force / totalSpringConstant;
    }
    if (_timeSortedSprings.isNotEmpty) {
      width += _timeSortedSprings[0].preSpringWidth;
    }
    return width;
  }

  /// Maps each beat [timePosition] (tick) to its relative X offset from beat-area start.
  Map<int, double> buildOnTimePositions(double force) {
    if (totalSpringConstant <= 0.0 || _timeSortedSprings.isEmpty) {
      return const {};
    }
    if (_cachedForce != null &&
        (_cachedForce! - force).abs() < 1e-6 &&
        _cachedPositions != null) {
      return _cachedPositions!;
    }

    final positions = <int, double>{};
    var springX = _timeSortedSprings[0].preSpringWidth;
    for (var i = 0; i < _timeSortedSprings.length; i++) {
      final spring = _timeSortedSprings[i];
      positions[spring.timePosition] = springX;
      springX += force / spring.springConstant;
    }

    _cachedForce = force;
    _cachedPositions = Map.unmodifiable(positions);
    return _cachedPositions!;
  }

  List<Spring> get timeSortedSprings => List.unmodifiable(_timeSortedSprings);
}
