import 'dart:math' as math;
import 'dart:ui';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';

/// Draws instrument-specific noteheads and articulation marks.
///
/// Percussion notation uses different noteheads for different sound sources
/// (x for hi-hats, solid heads for drums, diamond for ride bells). Keeping this
/// logic in one painter ensures the same visual language everywhere a note is
/// represented.
abstract final class NoteMarkerPainter {
  static void paint({
    required Canvas canvas,
    required Offset center,
    required DrumInstrument instrument,
    required NoteArticulation articulation,
    required StudioPalette palette,
    required Color color,
    bool selected = false,
    bool preview = false,
  }) {
    final bool ghost = articulation == NoteArticulation.ghost;
    final Color effectiveColor = color.withValues(alpha: preview ? 0.3 : 1);
    final double scale = ghost ? 0.78 : 1;

    if (selected) {
      final Paint ring = Paint()
        ..color = palette.accent.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      canvas.drawOval(
        Rect.fromCenter(center: center, width: 27, height: 24),
        ring,
      );
    }

    switch (instrument.glyph) {
      case NoteheadGlyph.solid:
        _paintSolidHead(canvas, center, effectiveColor, scale, ghost);
      case NoteheadGlyph.cross:
        _paintCross(canvas, center, effectiveColor, 10.5 * scale);
      case NoteheadGlyph.circleCross:
        _paintCircleCross(canvas, center, effectiveColor, 10.5 * scale);
      case NoteheadGlyph.diamond:
        _paintDiamond(canvas, center, effectiveColor, 9 * scale, ghost);
      case NoteheadGlyph.triangle:
        _paintTriangle(canvas, center, effectiveColor, 10 * scale);
    }

    if (articulation == NoteArticulation.accent) {
      _paintAccent(canvas, center, color);
    } else if (articulation == NoteArticulation.open ||
        articulation == NoteArticulation.footSplash) {
      _paintOpen(canvas, center, color);
    } else if (articulation == NoteArticulation.ghost && !preview) {
      _paintGhostParentheses(canvas, center, palette);
    }
  }

  static void _paintSolidHead(
    Canvas canvas,
    Offset center,
    Color color,
    double scale,
    bool ghost,
  ) {
    final Paint paint = Paint()..color = color;
    final Rect head = Rect.fromCenter(
      center: center,
      width: 11.4 * scale,
      height: 7.6 * scale,
    );

    // Наклонная заполненная головка, как в печатной ударной нотации.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 6);
    canvas.drawOval(head.shift(-center), paint);
    canvas.restore();
  }

  static void _paintCross(
    Canvas canvas,
    Offset center,
    Color color,
    double size,
  ) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = 1.2;
    final double half = size / 2;
    canvas.drawLine(
      center.translate(-half, -half),
      center.translate(half, half),
      paint,
    );
    canvas.drawLine(
      center.translate(half, -half),
      center.translate(-half, half),
      paint,
    );
  }

  static void _paintCircleCross(
    Canvas canvas,
    Offset center,
    Color color,
    double size,
  ) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.35;
    canvas.drawCircle(center, size * 0.58, paint);
    final double half = size * 0.3;
    canvas.drawLine(
      center.translate(-half, -half),
      center.translate(half, half),
      paint,
    );
    canvas.drawLine(
      center.translate(half, -half),
      center.translate(-half, half),
      paint,
    );
  }

  static void _paintDiamond(
    Canvas canvas,
    Offset center,
    Color color,
    double radius,
    bool ghost,
  ) {
    final Path path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.86, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.86, center.dy)
      ..close();
    final Paint paint = Paint()
      ..color = color
      ..style = ghost ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = 1.2;
    canvas.drawPath(path, paint);
  }

  static void _paintTriangle(
    Canvas canvas,
    Offset center,
    Color color,
    double radius,
  ) {
    final Path path = Path()
      ..moveTo(center.dx, center.dy - radius * 0.86)
      ..lineTo(center.dx + radius * 0.86, center.dy + radius * 0.64)
      ..lineTo(center.dx - radius * 0.86, center.dy + radius * 0.64)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static void _paintAccent(Canvas canvas, Offset center, Color color) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path path = Path()
      ..moveTo(center.dx - 3.1, center.dy - 14.5)
      ..lineTo(center.dx + 2.6, center.dy - 11.2)
      ..lineTo(center.dx - 3.1, center.dy - 7.9);
    canvas.drawPath(path, paint);
  }

  static void _paintOpen(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(
      center.translate(6.6, -9.2),
      2.5,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
  }

  static void _paintGhostParentheses(
    Canvas canvas,
    Offset center,
    StudioPalette palette,
  ) {
    final Paint paint = Paint()
      ..color = palette.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const double radius = 9;
    final Rect leftArc = Rect.fromCenter(
      center: center.translate(-4, 0),
      width: radius * 1.4,
      height: radius * 2,
    );
    final Rect rightArc = Rect.fromCenter(
      center: center.translate(4, 0),
      width: radius * 1.4,
      height: radius * 2,
    );
    canvas.drawArc(leftArc, math.pi * 0.6, math.pi * 0.8, false, paint);
    canvas.drawArc(rightArc, -math.pi * 0.4, math.pi * 0.8, false, paint);
  }
}
