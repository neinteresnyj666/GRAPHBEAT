import 'package:flutter/material.dart';

import '../painters/staff_glyphs.dart';

/// Compact Bravura duration glyph shared by the score tools and metronome.
/// The 32-unit drawing grid keeps notehead, stem and flags visually identical.
class ScoreDurationGlyphPainter extends CustomPainter {
  const ScoreDurationGlyphPainter({
    required this.color,
    required this.flags,
    this.openHead = false,
  });

  final Color color;
  final int flags;
  final bool openHead;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final int head = flags == -1
        ? 0xE0A2
        : openHead
        ? 0xE0A3
        : 0xE0A4;
    StaffGlyphs.drawCentered(
      canvas,
      String.fromCharCode(head),
      const Offset(9, 22),
      color,
      size: 32,
    );
    if (flags == -1) {
      canvas.restore();
      return;
    }
    canvas.drawLine(
      const Offset(14, 21),
      const Offset(14, 4),
      Paint()
        ..color = color
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.square,
    );
    if (flags > 0) {
      StaffGlyphs.flag(canvas, const Offset(14, 4), flags, true, color, size: 32);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ScoreDurationGlyphPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.flags != flags ||
      oldDelegate.openHead != openHead;
}
