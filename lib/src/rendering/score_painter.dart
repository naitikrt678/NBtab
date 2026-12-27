import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../layout/layout.dart';
import '../model/beat.dart';
import '../model/enums.dart';
import '../model/note.dart';

/// Colors used by [ScorePainter].
@immutable
class NbScoreTheme {
  final Color foreground;
  final Color background;
  final Color accent;

  const NbScoreTheme({
    this.foreground = const Color(0xFF111111),
    this.background = const Color(0xFFFFFFFF),
    this.accent = const Color(0xFFE53935),
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NbScoreTheme &&
          foreground == other.foreground &&
          background == other.background &&
          accent == other.accent;

  @override
  int get hashCode => Object.hash(foreground, background, accent);
}

enum _TextKind { tabFret, label, timeSignature, tuplet, mute, note }

/// Pre-built musical symbol paths. All paths use a normalized unit box so
/// they are scaled into place with canvas transforms instead of rebuilt.
class _Symbols {
  static final Path noteHead = Path()
    ..addOval(const Rect.fromLTRB(0.04, 0.18, 0.96, 0.82));

  static final Path hollowHead = Path()
    ..fillType = PathFillType.evenOdd
    ..addOval(const Rect.fromLTRB(0.04, 0.18, 0.96, 0.82))
    ..addOval(const Rect.fromLTRB(0.27, 0.33, 0.73, 0.67));

  static final Path flag = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.6, 0.08, 1.0, 0.35, 0.82, 1.0)
    ..cubicTo(0.82, 0.62, 0.48, 0.4, 0, 0.32)
    ..close();

  static final Path sharp = Path()
    ..addRect(const Rect.fromLTRB(0.34, 0.0, 0.46, 1.0))
    ..addRect(const Rect.fromLTRB(0.58, 0.0, 0.70, 1.0))
    ..addPolygon(const [
      Offset(0.1, 0.36),
      Offset(0.9, 0.22),
      Offset(0.9, 0.34),
      Offset(0.1, 0.48),
    ], true)
    ..addPolygon(const [
      Offset(0.1, 0.72),
      Offset(0.9, 0.58),
      Offset(0.9, 0.70),
      Offset(0.1, 0.84),
    ], true);

  static final Path flat = Path()
    ..addRect(const Rect.fromLTRB(0.28, 0.0, 0.4, 1.0))
    ..moveTo(0.4, 0.38)
    ..cubicTo(0.98, 0.32, 0.98, 0.86, 0.4, 0.72)
    ..close();

  static final Path natural = Path()
    ..addRect(const Rect.fromLTRB(0.28, 0.0, 0.4, 1.0))
    ..addRect(const Rect.fromLTRB(0.58, 0.0, 0.7, 1.0))
    ..addRect(const Rect.fromLTRB(0.28, 0.26, 0.7, 0.38))
    ..addRect(const Rect.fromLTRB(0.28, 0.62, 0.7, 0.74));

  static final Path doubleSharp = Path()
    ..addPolygon(const [
      Offset(0.16, 0.12),
      Offset(0.3, 0.04),
      Offset(0.84, 0.88),
      Offset(0.7, 0.96),
    ], true)
    ..addPolygon(const [
      Offset(0.7, 0.04),
      Offset(0.84, 0.12),
      Offset(0.3, 0.96),
      Offset(0.16, 0.88),
    ], true);

  static final Path doubleFlat = Path()
    ..addPath(flat.shift(const Offset(0, 0)), Offset.zero)
    ..addPath(flat.shift(const Offset(0.42, 0)), Offset.zero);

  static final Path trebleClef = Path()
    ..moveTo(0.55, 1.0)
    ..cubicTo(0.4, 0.9, 0.38, 0.74, 0.5, 0.62)
    ..cubicTo(0.64, 0.48, 0.78, 0.4, 0.72, 0.24)
    ..cubicTo(0.66, 0.08, 0.4, 0.05, 0.3, 0.18)
    ..cubicTo(0.2, 0.3, 0.28, 0.46, 0.44, 0.6)
    ..cubicTo(0.6, 0.74, 0.68, 0.86, 0.55, 1.0)
    ..close()
    ..addOval(const Rect.fromLTRB(0.2, 0.72, 0.36, 0.88));

  static final Path bassClef = Path()
    ..moveTo(0.26, 0.12)
    ..cubicTo(0.56, 0.12, 0.76, 0.3, 0.76, 0.56)
    ..cubicTo(0.76, 0.8, 0.56, 0.96, 0.34, 0.94)
    ..cubicTo(0.48, 0.86, 0.56, 0.72, 0.5, 0.58)
    ..cubicTo(0.44, 0.44, 0.24, 0.42, 0.16, 0.52)
    ..cubicTo(0.2, 0.3, 0.34, 0.2, 0.56, 0.2)
    ..cubicTo(0.36, 0.14, 0.28, 0.12, 0.26, 0.12)
    ..close()
    ..addOval(const Rect.fromLTRB(0.76, 0.2, 0.88, 0.32))
    ..addOval(const Rect.fromLTRB(0.76, 0.4, 0.88, 0.52));

  static final Path cClef = Path()
    ..addRect(const Rect.fromLTRB(0.3, 0.02, 0.4, 0.98))
    ..addRect(const Rect.fromLTRB(0.46, 0.32, 0.76, 0.42))
    ..addRect(const Rect.fromLTRB(0.46, 0.58, 0.76, 0.68));

  static final Path neutralClef = Path()
    ..addRect(const Rect.fromLTRB(0.3, 0.04, 0.4, 0.96))
    ..addRect(const Rect.fromLTRB(0.6, 0.04, 0.7, 0.96));

  static final Path quarterRest = Path()
    ..addPolygon(const [
      Offset(0.24, 0.08),
      Offset(0.78, 0.3),
      Offset(0.34, 0.5),
      Offset(0.78, 0.74),
      Offset(0.3, 0.92),
      Offset(0.62, 0.66),
      Offset(0.24, 0.44),
      Offset(0.62, 0.28),
    ], true);

  static final Path halfRest = Path()
    ..addRect(const Rect.fromLTRB(0.16, 0.36, 0.84, 0.56));

  static final Path wholeRest = Path()
    ..addRect(const Rect.fromLTRB(0.16, 0.5, 0.84, 0.7));

  static final Path tie = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.3, 0.9, 0.7, 0.9, 1, 0)
    ..cubicTo(0.7, 0.45, 0.3, 0.45, 0, 0)
    ..close();

  static final Path slide = Path()
    ..moveTo(0, 0.55)
    ..lineTo(0.72, 0.24)
    ..lineTo(0.72, 0.08)
    ..lineTo(1, 0.42)
    ..lineTo(0.72, 0.76)
    ..lineTo(0.72, 0.6)
    ..lineTo(0, 0.86)
    ..close();

  static final Path bend = Path()
    ..moveTo(0, 1.0)
    ..cubicTo(0.05, 0.36, 0.3, 0.14, 0.62, 0.14)
    ..lineTo(0.62, 0.0)
    ..lineTo(1.0, 0.24)
    ..lineTo(0.62, 0.48)
    ..lineTo(0.62, 0.32)
    ..cubicTo(0.4, 0.32, 0.22, 0.56, 0.18, 1.0)
    ..close();

  static final Path vibrato = Path()
    ..addPolygon(const [
      Offset(0, 0.55),
      Offset(0.2, 0.2),
      Offset(0.42, 0.72),
      Offset(0.64, 0.2),
      Offset(0.86, 0.72),
      Offset(1, 0.42),
      Offset(0.88, 0.92),
      Offset(0.64, 0.42),
      Offset(0.42, 0.94),
      Offset(0.2, 0.42),
      Offset(0, 0.86),
    ], true);

  static final Path harmonic = Path()
    ..addPolygon(const [
      Offset(0.5, 0),
      Offset(1, 0.5),
      Offset(0.5, 1),
      Offset(0, 0.5),
    ], true);

  static final Path accent = Path()
    ..addPolygon(const [
      Offset(0, 0.1),
      Offset(0.28, 0.1),
      Offset(1, 0.5),
      Offset(0.28, 0.9),
      Offset(0, 0.9),
      Offset(0.68, 0.5),
    ], true);

  static Path forAccidental(AccidentalKind kind) => switch (kind) {
        AccidentalKind.sharp => sharp,
        AccidentalKind.flat => flat,
        AccidentalKind.natural => natural,
        AccidentalKind.doubleSharp => doubleSharp,
        AccidentalKind.doubleFlat => doubleFlat,
        AccidentalKind.none => noteHead,
      };

  static Path forClef(Clef clef) => switch (clef) {
        Clef.g2 => trebleClef,
        Clef.f4 => bassClef,
        Clef.c3 || Clef.c4 => cClef,
        Clef.neutral => neutralClef,
      };
}

/// Pre-allocated paints, text painters, and symbol paths for [ScorePainter].
/// Nothing here is created inside [ScorePainter.paint].
class _RenderResources {
  final double scale;
  final Color foreground;
  final Color accent;

  final Map<String, TextPainter> _texts = {};

  late final Paint backgroundPaint = Paint()..color = const Color(0x00000000);
  late final Paint linePaint = Paint()
    ..color = foreground.withValues(alpha: 0.8)
    ..strokeWidth = math.max(0.8, 1.0 * scale);
  late final Paint tabLinePaint = Paint()
    ..color = foreground.withValues(alpha: 0.45)
    ..strokeWidth = math.max(0.6, 0.8 * scale);
  late final Paint ledgerPaint = Paint()
    ..color = foreground
    ..strokeWidth = math.max(0.8, 1.0 * scale);
  late final Paint fillPaint = Paint()..color = foreground;
  late final Paint accentPaint = Paint()..color = accent;
  late final Paint cursorPaint = Paint()
    ..color = accent
    ..strokeWidth = math.max(1.5, 2.0 * scale);
  late final Paint beamPaint = Paint()
    ..color = foreground
    ..strokeWidth = 4.5 * scale;
  late final Paint barPaint = Paint()
    ..color = foreground
    ..strokeWidth = 2.0 * scale;
  late final Paint thinBarPaint = Paint()
    ..color = foreground
    ..strokeWidth = math.max(0.8, 1.0 * scale);

  _RenderResources(
    ScoreLayout layout, {
    required Color foreground,
    required Color background,
    required Color accent,
  })  : scale = layout.config.scale,
        foreground = foreground,
        accent = accent {
    backgroundPaint.color = background;
    _collect(layout);
  }

  TextPainter tp(_TextKind kind, String text) => _texts['${kind.index}:$text']!;

  void _put(_TextKind kind, String text) {
    final key = '${kind.index}:$text';
    if (_texts.containsKey(key)) return;
    final style = switch (kind) {
      _TextKind.tabFret => TextStyle(
          fontSize: math.max(7.0, 10.5 * scale),
          fontWeight: FontWeight.w600,
          color: foreground,
          height: 1.0,
        ),
      _TextKind.label => TextStyle(
          fontSize: math.max(6.0, 9.5 * scale),
          fontWeight: FontWeight.w500,
          color: foreground,
          height: 1.0,
        ),
      _TextKind.timeSignature => TextStyle(
          fontSize: math.max(10.0, 16.0 * scale),
          fontWeight: FontWeight.w700,
          color: foreground,
          height: 1.0,
        ),
      _TextKind.tuplet => TextStyle(
          fontSize: math.max(6.0, 8.5 * scale),
          fontWeight: FontWeight.w600,
          color: foreground,
          height: 1.0,
        ),
      _TextKind.mute => TextStyle(
          fontSize: math.max(5.0, 7.5 * scale),
          fontWeight: FontWeight.w700,
          color: foreground,
          height: 1.0,
        ),
      _TextKind.note => TextStyle(
          fontSize: math.max(6.0, 8.5 * scale),
          fontWeight: FontWeight.w700,
          color: foreground,
          height: 1.0,
        ),
    };
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _texts[key] = painter;
  }

  void _collect(ScoreLayout layout) {
    for (final system in layout.systems) {
      for (final measure in system.measures) {
        for (final marker in measure.markers) {
          if (marker.kind == HeaderElementKind.sectionMarker &&
              marker.label != null) {
            _put(_TextKind.label, marker.label!);
          } else if (marker.kind == HeaderElementKind.tempo) {
            _put(
              _TextKind.label,
              marker.label ?? '\u2669=${marker.value ?? ''}',
            );
          } else if (marker.kind == HeaderElementKind.alternateEnding) {
            final mask = marker.value ?? 0;
            for (var i = 0; i < 8; i++) {
              if (mask & (1 << i) != 0) _put(_TextKind.label, '${i + 1}.');
            }
          }
        }
        for (final staff in measure.staves) {
          for (final header in staff.headerElements) {
            if (header.kind == HeaderElementKind.clef && header.label != null) {
              _put(_TextKind.label, header.label!);
            } else if (header.kind == HeaderElementKind.timeSignature) {
              _put(_TextKind.timeSignature, '${header.value ?? 4}');
              _put(_TextKind.timeSignature, '${header.secondaryValue ?? 4}');
            }
          }
          for (final group in staff.beamGroups) {
            if (group.hasTuplet) {
              _put(_TextKind.tuplet, '${group.tupletNumber}');
            }
          }
          for (final voice in staff.voices) {
            for (final beat in voice.beats) {
              _collectBeat(staff, beat);
              for (final grace in beat.graceBeats) {
                _collectBeat(staff, grace);
              }
            }
          }
        }
      }
    }
  }

  void _collectBeat(StaffLayout staff, BeatLayout beat) {
    for (final note in beat.notes) {
      final n = note.note;
      if (staff.kind == StaffKind.tablature) {
        _put(_TextKind.tabFret, _tabText(n));
      } else if (n.isDead || n.isGhost) {
        _put(_TextKind.note, 'x');
      }
      if (n.isPalmMute) _put(_TextKind.mute, 'P.M.');
    }
  }
}

String _tabText(Note note) =>
    note.isDead ? 'X' : (note.isGhost ? '(${note.fret})' : '${note.fret}');

/// Renders an immutable [ScoreLayout] with viewport culling.
///
/// All [Paint], [Path], and [TextPainter] instances are built once in the
/// constructor. Only Flutter canvas value types (Offset/Rect) are created
/// during [paint].
class ScorePainter extends CustomPainter {
  final ScoreLayout layout;
  final NbRect? viewport;
  final NbScoreTheme theme;
  final CursorPosition? cursor;
  final _RenderResources _res;

  ScorePainter({
    required this.layout,
    this.viewport,
    this.theme = const NbScoreTheme(),
    this.cursor,
  }) : _res = _RenderResources(
          layout,
          foreground: theme.foreground,
          background: theme.background,
          accent: theme.accent,
        );

  /// Number of pre-built symbol text painters for this layout.
  int get cachedGlyphCount => _res._texts.length;

  @override
  void paint(Canvas canvas, Size size) {
    final view = viewport ??
        NbRect(0, 0, layout.totalSize.width, layout.totalSize.height);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      _res.backgroundPaint,
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));

    for (final system in layout.visibleSystems(view)) {
      _paintAccolade(canvas, system);
    }
    for (final measure in layout.visibleMeasures(view)) {
      _paintMeasure(canvas, measure, view);
    }
    final c = cursor;
    if (c != null && c.rect.overlaps(view)) {
      canvas.drawLine(
        Offset(c.x, c.topY),
        Offset(c.x, c.bottomY),
        _res.cursorPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ScorePainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.viewport != viewport ||
      oldDelegate.theme != theme ||
      oldDelegate.cursor != cursor;

  void _paintAccolade(Canvas canvas, SystemLayout system) {
    if (system.accoladeWidth <= 0 || system.measures.isEmpty) return;
    final firstStaves = system.measures.first.staves;
    if (firstStaves.isEmpty) return;
    final top = firstStaves.map((s) => s.bounds.top).reduce(math.min);
    final bottom = firstStaves.map((s) => s.bounds.bottom).reduce(math.max);
    final x = system.bounds.left + system.accoladeWidth * 0.4;
    final hook = system.accoladeWidth * 0.35;
    canvas.drawLine(Offset(x, top), Offset(x, bottom), _res.barPaint);
    canvas.drawLine(Offset(x, top), Offset(x + hook, top), _res.thinBarPaint);
    canvas.drawLine(
      Offset(x, bottom),
      Offset(x + hook, bottom),
      _res.thinBarPaint,
    );
  }

  void _paintMeasure(Canvas canvas, MeasureLayout measure, NbRect view) {
    for (final marker in measure.markers) {
      if (!marker.bounds.overlaps(view)) continue;
      _paintMarker(canvas, marker);
    }
    for (final staff in measure.staves) {
      if (!staff.bounds.overlaps(view)) continue;
      _paintStaff(canvas, measure, staff, view);
    }
  }

  void _paintMarker(Canvas canvas, HeaderElement marker) {
    switch (marker.kind) {
      case HeaderElementKind.sectionMarker:
        final label = marker.label;
        if (label != null) {
          _drawTextLeft(canvas, _res.tp(_TextKind.label, label), marker.bounds);
          canvas.drawLine(
            Offset(marker.bounds.left, marker.bounds.bottom),
            Offset(marker.bounds.right, marker.bounds.bottom),
            _res.thinBarPaint,
          );
        }
      case HeaderElementKind.tempo:
        final text = marker.label ?? '\u2669=${marker.value ?? ''}';
        if (_res._texts.containsKey('${_TextKind.label.index}:$text')) {
          _drawTextLeft(canvas, _res.tp(_TextKind.label, text), marker.bounds);
        }
      case HeaderElementKind.alternateEnding:
        final mask = marker.value ?? 0;
        final y = marker.bounds.top + 2 * _res.scale;
        canvas.drawLine(
          Offset(marker.bounds.left, y),
          Offset(marker.bounds.right, y),
          _res.thinBarPaint,
        );
        canvas.drawLine(
          Offset(marker.bounds.left, y),
          Offset(marker.bounds.left, y + 6 * _res.scale),
          _res.thinBarPaint,
        );
        canvas.drawLine(
          Offset(marker.bounds.right, y),
          Offset(marker.bounds.right, y + 6 * _res.scale),
          _res.thinBarPaint,
        );
        var slot = 0;
        for (var i = 0; i < 8; i++) {
          if (mask & (1 << i) == 0) continue;
          final text = '${i + 1}.';
          final w = 12.0 * _res.scale;
          final r = NbRect(
            marker.bounds.left + 4 * _res.scale + slot * w,
            y,
            w,
            14 * _res.scale,
          );
          _drawTextCentered(canvas, _res.tp(_TextKind.label, text), r);
          slot++;
        }
      case HeaderElementKind.clef:
      case HeaderElementKind.keySignature:
      case HeaderElementKind.timeSignature:
      case HeaderElementKind.repeatStart:
      case HeaderElementKind.repeatEnd:
      case HeaderElementKind.barLine:
        break;
    }
  }

  void _paintStaff(
    Canvas canvas,
    MeasureLayout measure,
    StaffLayout staff,
    NbRect view,
  ) {
    final left = measure.bounds.left;
    final right = staff.bounds.right;
    final linePaint =
        staff.kind == StaffKind.tablature ? _res.tabLinePaint : _res.linePaint;
    for (final y in staff.lineYPositions) {
      canvas.drawLine(Offset(left, y), Offset(right, y), linePaint);
    }

    for (final header in staff.headerElements) {
      if (!header.bounds.overlaps(view)) continue;
      _paintHeader(canvas, header, staff);
    }

    for (final group in staff.beamGroups) {
      if (!group.bounds.overlaps(view)) continue;
      _paintBeamGroup(canvas, group);
    }

    for (final voice in staff.voices) {
      for (final beat in voice.beats) {
        if (!beat.bounds.overlaps(view) && !beat.hitBounds.overlaps(view)) {
          continue;
        }
        _paintBeat(canvas, staff, beat);
      }
    }
  }

  void _paintHeader(Canvas canvas, HeaderElement header, StaffLayout staff) {
    final b = header.bounds;
    switch (header.kind) {
      case HeaderElementKind.clef:
        if (staff.kind == StaffKind.tablature) {
          _drawTextCentered(
            canvas,
            _res.tp(_TextKind.label, header.label ?? 'TAB'),
            b,
          );
        } else {
          _drawUnitPath(
            canvas,
            _Symbols.forClef(header.clef ?? staff.measure.clef),
            b,
          );
        }
      case HeaderElementKind.keySignature:
        _paintKeySignature(canvas, header, staff);
      case HeaderElementKind.timeSignature:
        final topHalf = NbRect(b.left, b.top, b.width, b.height * 0.5);
        final bottomHalf = NbRect(b.left, b.top + b.height * 0.5, b.width, b.height * 0.5);
        _drawTextCentered(
          canvas,
          _res.tp(_TextKind.timeSignature, '${header.value ?? 4}'),
          topHalf,
        );
        _drawTextCentered(
          canvas,
          _res.tp(_TextKind.timeSignature, '${header.secondaryValue ?? 4}'),
          bottomHalf,
        );
      case HeaderElementKind.repeatStart:
        _paintRepeat(canvas, b, start: true);
      case HeaderElementKind.repeatEnd:
        _paintRepeat(canvas, b, start: false);
      case HeaderElementKind.barLine:
        _paintBarLine(canvas, b, header.value ?? 1);
      case HeaderElementKind.tempo:
      case HeaderElementKind.sectionMarker:
      case HeaderElementKind.alternateEnding:
        break;
    }
  }

  void _paintKeySignature(
    Canvas canvas,
    HeaderElement header,
    StaffLayout staff,
  ) {
    final count = header.accidentalCount ?? (header.value ?? 0).abs();
    if (count <= 0) return;
    final isFlat = (header.value ?? 0) < 0;
    final path = isFlat ? _Symbols.flat : _Symbols.sharp;
    final cellW = header.bounds.width / count;
    final contentTop = staff.contentBounds.top;
    final contentHeight = staff.contentBounds.height;
    final symH = staff.lineSpacing * 1.5;
    const sharpY = [0.35, 0.72, 0.15, 0.55, 0.9, 0.25, 0.65];
    const flatY = [0.15, 0.55, 0.9, 0.3, 0.7, 0.1, 0.5];
    final offsets = isFlat ? flatY : sharpY;
    for (var i = 0; i < count && i < offsets.length; i++) {
      final x = header.bounds.left + i * cellW;
      final y = contentTop + contentHeight * offsets[i];
      _drawUnitPath(
        canvas,
        path,
        NbRect(x + cellW * 0.1, y - symH * 0.5, cellW * 0.8, symH),
      );
    }
  }

  void _paintRepeat(Canvas canvas, NbRect b, {required bool start}) {
    final dotR = math.max(1.0, 1.4 * _res.scale);
    final y1 = b.top + b.height * 0.36;
    final y2 = b.top + b.height * 0.64;
    if (start) {
      canvas.drawLine(
        Offset(b.left + 1.5 * _res.scale, b.top),
        Offset(b.left + 1.5 * _res.scale, b.bottom),
        _res.barPaint,
      );
      canvas.drawLine(
        Offset(b.left + b.width * 0.35, b.top),
        Offset(b.left + b.width * 0.35, b.bottom),
        _res.thinBarPaint,
      );
      canvas.drawCircle(Offset(b.left + b.width * 0.75, y1), dotR, _res.fillPaint);
      canvas.drawCircle(Offset(b.left + b.width * 0.75, y2), dotR, _res.fillPaint);
    } else {
      canvas.drawLine(
        Offset(b.right - 1.5 * _res.scale, b.top),
        Offset(b.right - 1.5 * _res.scale, b.bottom),
        _res.barPaint,
      );
      canvas.drawLine(
        Offset(b.right - b.width * 0.35, b.top),
        Offset(b.right - b.width * 0.35, b.bottom),
        _res.thinBarPaint,
      );
      canvas.drawCircle(Offset(b.right - b.width * 0.75, y1), dotR, _res.fillPaint);
      canvas.drawCircle(Offset(b.right - b.width * 0.75, y2), dotR, _res.fillPaint);
    }
  }

  void _paintBarLine(Canvas canvas, NbRect b, int lines) {
    if (lines >= 2) {
      canvas.drawLine(
        Offset(b.left + 0.5, b.top),
        Offset(b.left + 0.5, b.bottom),
        _res.thinBarPaint,
      );
      canvas.drawLine(
        Offset(b.right - 0.5, b.top),
        Offset(b.right - 0.5, b.bottom),
        _res.thinBarPaint,
      );
    } else {
      canvas.drawLine(
        Offset(b.left + b.width * 0.5, b.top),
        Offset(b.left + b.width * 0.5, b.bottom),
        _res.thinBarPaint,
      );
    }
  }

  void _paintBeamGroup(Canvas canvas, BeamGroup group) {
    final thick = _res.beamPaint.strokeWidth;
    final spacing = 2.5 * _res.scale;
    for (var i = 0; i < group.beamCount; i++) {
      final dy = group.direction == BeamDirection.up
          ? i * (thick + spacing)
          : -i * (thick + spacing);
      canvas.drawLine(
        Offset(group.start.x, group.start.y + dy),
        Offset(group.end.x, group.end.y + dy),
        _res.beamPaint,
      );
    }
    if (group.hasTuplet && group.tupletBounds != null) {
      _drawTextCentered(
        canvas,
        _res.tp(_TextKind.tuplet, '${group.tupletNumber}'),
        group.tupletBounds!,
      );
    }
  }

  void _paintBeat(Canvas canvas, StaffLayout staff, BeatLayout beatLayout) {
    final beat = beatLayout.beat;
    if (beat.isRest) {
      _paintRest(canvas, staff, beatLayout, beat.duration);
      return;
    }

    if (staff.kind == StaffKind.standard) {
      final stem = beatLayout.stemBounds;
      if (stem != null) {
        canvas.drawRect(
          Rect.fromLTWH(stem.left, stem.top, stem.width, stem.height),
          _res.fillPaint,
        );
      }
      final flag = beatLayout.flagBounds;
      if (flag != null) {
        final up = stem == null || stem.top < beatLayout.bounds.center.y;
        _paintFlag(canvas, flag, up: up);
      }
    }

    for (final note in beatLayout.notes) {
      _paintNote(canvas, staff, beat, note);
    }
    for (final grace in beatLayout.graceBeats) {
      for (final note in grace.notes) {
        _paintNote(canvas, staff, grace.beat, note);
      }
    }
  }

  void _paintFlag(Canvas canvas, NbRect r, {required bool up}) {
    if (up) {
      _drawUnitPath(canvas, _Symbols.flag, r);
    } else {
      canvas.save();
      canvas.translate(r.left, r.bottom);
      canvas.scale(r.width, -r.height);
      canvas.drawPath(_Symbols.flag, _res.fillPaint);
      canvas.restore();
    }
  }

  void _paintRest(
    Canvas canvas,
    StaffLayout staff,
    BeatLayout beatLayout,
    DurationValue duration,
  ) {
    final path = switch (duration) {
      DurationValue.whole ||
      DurationValue.doubleWhole ||
      DurationValue.quadrupleWhole =>
        _Symbols.wholeRest,
      DurationValue.half => _Symbols.halfRest,
      _ => _Symbols.quarterRest,
    };
    final centerY = staff.kind == StaffKind.standard
        ? staff.contentBounds.top +
            (staff.lineCount - 1) * staff.lineSpacing * 0.5
        : staff.contentBounds.top +
            (staff.lineCount - 1) * staff.lineSpacing * 0.5;
    final size = staff.lineSpacing * 1.8;
    _drawUnitPath(
      canvas,
      path,
      NbRect(
        beatLayout.onTimeX - size * 0.5,
        centerY - size * 0.65,
        size,
        size * 1.3,
      ),
    );
  }

  void _paintNote(
    Canvas canvas,
    StaffLayout staff,
    Beat beat,
    NoteLayout noteLayout,
  ) {
    final note = noteLayout.note;
    final isTab = staff.kind == StaffKind.tablature;

    if (isTab) {
      _drawTextCentered(
        canvas,
        _res.tp(_TextKind.tabFret, _tabText(note)),
        noteLayout.bounds,
      );
    } else {
      for (final ledger in noteLayout.ledgerLines) {
        final cy = ledger.center.y;
        canvas.drawLine(
          Offset(ledger.left, cy),
          Offset(ledger.right, cy),
          _res.ledgerPaint,
        );
      }
      if (note.isDead) {
        _drawTextCentered(
          canvas,
          _res.tp(_TextKind.note, 'x'),
          noteLayout.bounds,
        );
      } else {
        final hollow = beat.duration == DurationValue.whole ||
            beat.duration == DurationValue.half ||
            beat.duration == DurationValue.doubleWhole ||
            beat.duration == DurationValue.quadrupleWhole;
        _drawUnitPath(
          canvas,
          hollow ? _Symbols.hollowHead : _Symbols.noteHead,
          noteLayout.bounds,
        );
        if (note.isGhost) {
          _drawTextCentered(
            canvas,
            _res.tp(_TextKind.note, 'x'),
            noteLayout.bounds,
          );
        }
      }
      final acc = noteLayout.accidental;
      final accBounds = noteLayout.accidentalBounds;
      if (acc != AccidentalKind.none && accBounds != null) {
        _drawUnitPath(canvas, _Symbols.forAccidental(acc), accBounds);
      }
    }

    if (note.isTieOrigin || note.isHammerPullOrigin) {
      final h = staff.lineSpacing * (note.isTieOrigin ? 0.75 : 0.5);
      final w = staff.lineSpacing * 1.3;
      final y = noteLayout.bounds.center.y - h * 0.5;
      _drawUnitPath(
        canvas,
        _Symbols.tie,
        NbRect(noteLayout.bounds.right + _res.scale, y, w, h),
      );
    }

    final art = noteLayout.articulationBounds;
    if (art != null) {
      if (note.harmonicType != HarmonicType.none) {
        _drawUnitPath(
          canvas,
          _Symbols.harmonic,
          NbRect(art.left + art.width * 0.15, art.top, art.width * 0.7, art.height),
        );
      } else if (note.vibrato != VibratoType.none) {
        _drawUnitPath(
          canvas,
          _Symbols.vibrato,
          NbRect(art.left, art.top + art.height * 0.2, art.width, art.height * 0.6),
        );
      } else if (note.isPalmMute) {
        _drawTextCentered(
          canvas,
          _res.tp(_TextKind.mute, 'P.M.'),
          art,
        );
      } else if (note.isStaccato) {
        canvas.drawCircle(
          Offset(art.center.x, art.bottom - art.height * 0.2),
          math.max(1.0, 1.4 * _res.scale),
          _res.fillPaint,
        );
      } else if (note.accentuated != AccentuationType.none) {
        _drawUnitPath(
          canvas,
          _Symbols.accent,
          NbRect(art.left + art.width * 0.2, art.top, art.width * 0.6, art.height),
        );
        if (note.accentuated == AccentuationType.heavy) {
          _drawUnitPath(
            canvas,
            _Symbols.accent,
            NbRect(
              art.left + art.width * 0.2,
              art.top + art.height * 0.45,
              art.width * 0.6,
              art.height * 0.55,
            ),
          );
        }
      }
    }

    final bend = noteLayout.bendBounds;
    if (bend != null) {
      _drawUnitPath(canvas, _Symbols.bend, bend);
    }

    final slide = noteLayout.slideBounds;
    if (slide != null) {
      _drawUnitPath(
        canvas,
        _Symbols.slide,
        slide,
        mirrorX: note.slideInType != SlideInType.none &&
            note.slideOutType == SlideOutType.none,
      );
    }
  }

  void _drawUnitPath(
    Canvas canvas,
    Path path,
    NbRect r, {
    bool mirrorX = false,
  }) {
    if (r.width <= 0 || r.height <= 0) return;
    canvas.save();
    if (mirrorX) {
      canvas.translate(r.right, r.top);
      canvas.scale(-r.width, r.height);
    } else {
      canvas.translate(r.left, r.top);
      canvas.scale(r.width, r.height);
    }
    canvas.drawPath(path, _res.fillPaint);
    canvas.restore();
  }

  void _drawTextCentered(Canvas canvas, TextPainter tp, NbRect r) {
    tp.paint(
      canvas,
      Offset(
        r.left + (r.width - tp.width) * 0.5,
        r.top + (r.height - tp.height) * 0.5,
      ),
    );
  }

  void _drawTextLeft(Canvas canvas, TextPainter tp, NbRect r) {
    tp.paint(
      canvas,
      Offset(r.left, r.top + (r.height - tp.height) * 0.5),
    );
  }
}
