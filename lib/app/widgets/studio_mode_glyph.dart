import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Original vectors, with one optical weight across all four mode cards.
class StudioModeGlyph extends CustomPainter {
  StudioModeGlyph(this.index, this.palette);
  final StudioPalette palette;
  final int index;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 72, size.height / 72);
    final pen = Paint()
      ..color = palette.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = palette.textPrimary;
    void line(double x, double y, double a, double b) =>
        canvas.drawLine(Offset(x, y), Offset(a, b), pen);
    switch (index) {
      case 0:
        // Music sheet and a pencil: edit the score rather than a generic text icon.
        canvas.drawPath(
          Path()
            ..moveTo(52, 32)
            ..lineTo(52, 19)
            ..lineTo(43, 10)
            ..lineTo(13, 10)
            ..lineTo(13, 62)
            ..lineTo(34, 62)
            ..moveTo(46, 62)
            ..lineTo(52, 62)
            ..lineTo(52, 51),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(43, 10)
            ..lineTo(43, 20)
            ..lineTo(52, 20),
          pen,
        );
        for (final y in [31.0, 37.0, 43.0]) {
          line(20, y, 39, y);
        }
        canvas.drawOval(Rect.fromLTWH(22, 47, 7, 5), fill);
        line(29, 49, 29, 36);
        canvas.drawPath(
          Path()
            ..moveTo(38, 53)
            ..lineTo(55, 34)
            ..lineTo(61, 39)
            ..lineTo(44, 58)
            ..lineTo(36, 61)
            ..close(),
          pen,
        );
        line(53, 37, 58, 42);
        line(37, 57, 41, 60);
      case 1:
        // A real pendulum metronome, drawn at the same scale as the other icons.
        canvas.drawPath(
          Path()
            ..moveTo(20, 58)
            ..lineTo(29, 12)
            ..quadraticBezierTo(30, 8, 34, 8)
            ..lineTo(38, 8)
            ..quadraticBezierTo(42, 8, 43, 12)
            ..lineTo(52, 58)
            ..close(),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(18, 58, 36, 7),
            Radius.circular(2),
          ),
          pen,
        );
        line(36, 53, 48, 20);
        canvas.drawCircle(Offset(36, 53), 2.1, fill);
        canvas.save();
        canvas.translate(44, 31);
        canvas.rotate(.35);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-3, -4, 6, 8),
            Radius.circular(1),
          ),
          pen,
        );
        canvas.restore();
        line(33, 21, 39, 21);
        line(32, 28, 38, 28);
        line(31, 35, 36, 35);
      case 2:
        // A friendly listening ear with a small curl and two beat pulses.
        canvas.drawPath(
          Path()
            ..moveTo(21, 32)
            ..cubicTo(18, 16, 30, 7, 41, 10)
            ..cubicTo(57, 14, 57, 34, 46, 42)
            ..cubicTo(40, 47, 44, 55, 36, 60)
            ..cubicTo(29, 65, 21, 60, 22, 53),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(29, 30)
            ..cubicTo(26, 19, 36, 16, 42, 21)
            ..cubicTo(49, 27, 43, 34, 37, 34)
            ..cubicTo(31, 34, 30, 42, 36, 44),
          pen,
        );
        canvas.drawArc(Rect.fromLTWH(5, 23, 17, 25), -.9, 1.8, false, pen);
        canvas.drawArc(Rect.fromLTWH(-2, 16, 24, 39), -.75, 1.5, false, pen);
        canvas.drawCircle(Offset(58, 42), 1.7, fill);
        canvas.drawCircle(Offset(62, 49), 1.7, fill);
      default:
        // Compact drum kit: bass, two toms and two independent cymbal stands.
        canvas.drawCircle(Offset(36, 48), 14, pen);
        canvas.drawCircle(Offset(39, 52), 3.5, pen);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(22, 22, 12, 12),
            Radius.circular(2),
          ),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(38, 22, 12, 12),
            Radius.circular(2),
          ),
          pen,
        );
        line(28, 34, 31, 35);
        line(44, 34, 42, 35);
        canvas.drawOval(Rect.fromLTWH(2, 17, 20, 4), pen);
        line(12, 14, 12, 57);
        line(12, 57, 6, 63);
        line(12, 57, 18, 63);
        canvas.drawOval(Rect.fromLTWH(52, 13, 18, 4), pen);
        line(61, 10, 61, 58);
        line(61, 58, 55, 64);
        line(61, 58, 67, 64);
        line(27, 59, 24, 65);
        line(45, 59, 48, 65);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StudioModeGlyph old) =>
      old.index != index || old.palette != palette;
}
