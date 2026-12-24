/// Immutable 2D point in logical or scaled layout coordinates.
class NbPoint {
  final double x;
  final double y;

  const NbPoint(this.x, this.y);

  static const NbPoint zero = NbPoint(0.0, 0.0);

  NbPoint translate(double dx, double dy) => NbPoint(x + dx, y + dy);

  NbPoint scale(double factor) => NbPoint(x * factor, y * factor);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NbPoint && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'NbPoint($x, $y)';
}

/// Immutable 2D size dimensions.
class NbSize {
  final double width;
  final double height;

  const NbSize(this.width, this.height);

  static const NbSize zero = NbSize(0.0, 0.0);

  NbSize scale(double factor) => NbSize(width * factor, height * factor);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NbSize && width == other.width && height == other.height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'NbSize($width, $height)';
}

/// Immutable axis-aligned 2D rectangle with pure Dart hit-testing & overlap checks.
class NbRect {
  final double left;
  final double top;
  final double width;
  final double height;

  const NbRect(this.left, this.top, this.width, this.height);

  const NbRect.fromLTRB(double left, double top, double right, double bottom)
      : left = left,
        top = top,
        width = right - left,
        height = bottom - top;

  static const NbRect zero = NbRect(0.0, 0.0, 0.0, 0.0);

  double get x => left;
  double get y => top;
  double get right => left + width;
  double get bottom => top + height;

  NbPoint get topLeft => NbPoint(left, top);
  NbPoint get bottomRight => NbPoint(right, bottom);
  NbPoint get center => NbPoint(left + width * 0.5, top + height * 0.5);
  NbSize get size => NbSize(width, height);

  bool contains(double px, double py) =>
      px >= left && px <= right && py >= top && py <= bottom;

  bool containsPoint(NbPoint p) => contains(p.x, p.y);

  bool overlaps(NbRect other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;

  NbRect translate(double dx, double dy) =>
      NbRect(left + dx, top + dy, width, height);

  NbRect scale(double factor) => NbRect(
        left * factor,
        top * factor,
        width * factor,
        height * factor,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NbRect &&
          left == other.left &&
          top == other.top &&
          width == other.width &&
          height == other.height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'NbRect($left, $top, $width, $height)';
}
