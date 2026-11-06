import 'package:flutter/material.dart';

import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';

/// Bravura uses four staff spaces per em. Draw at the musical baseline,
/// not the centre of the font's (much taller) text line box.
abstract final class StaffGlyphs {
  static void drawCentered(
    Canvas canvas,
    String glyph,
    Offset center,
    Color color, {
    double size = 40,
  }) {
    final text = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(fontFamily: 'Bravura', fontSize: size, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final metrics = text.computeLineMetrics().first;
    final double targetBaseline =
        center.dy + (metrics.ascent - metrics.descent) / 2;
    final double actualBaseline = text.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    text.paint(
      canvas,
      Offset(center.dx - text.width / 2, targetBaseline - actualBaseline),
    );
    text.dispose();
  }

  static void draw(
    Canvas canvas,
    String glyph,
    Offset origin,
    Color color, {
    double size = 40,
    bool centered = true,
    bool glow = false,
  }) {
    final text = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(
          fontFamily: 'Bravura',
          fontSize: size,
          color: color,
          shadows: glow
              ? [
                  Shadow(
                    color: color.withValues(alpha: .28),
                    blurRadius: size * .16,
                  ),
                  Shadow(
                    color: color.withValues(alpha: .32),
                    blurRadius: size * .07,
                  ),
                ]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = text.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    text.paint(
      canvas,
      origin - Offset(centered ? text.width / 2 : 0, baseline),
    );
    text.dispose();
  }

  static String meter(int number) => String.fromCharCodes(
    number.toString().codeUnits.map((digit) => 0xE080 + digit - 48),
  );

  static void head(
    Canvas canvas,
    Offset center,
    DrumInstrument instrument,
    int baseDuration,
    NoteArticulation articulation,
    Color color, {
    bool selected = false,
  }) {
    final whole = baseDuration >= 3840;
    final half = baseDuration >= 1920;
    final code = switch (instrument.glyph) {
      NoteheadGlyph.solid =>
        whole
            ? 0xE0A2
            : half
            ? 0xE0A3
            : 0xE0A4,
      NoteheadGlyph.cross =>
        whole
            ? 0xE0A7
            : half
            ? 0xE0A8
            : 0xE0A9,
      NoteheadGlyph.circleCross => 0xE0B3,
      NoteheadGlyph.diamond => half ? 0xE0D9 : 0xE0DB,
      NoteheadGlyph.triangle => half ? 0xE0BC : 0xE0BE,
    };
    draw(canvas, String.fromCharCode(code), center, color);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (articulation == NoteArticulation.ghost) {
      final text = TextPainter(
        text: TextSpan(
          text: '(     )',
          style: TextStyle(fontFamily: 'Inter', fontSize: 14, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
    if (articulation == NoteArticulation.open) {
      canvas.drawCircle(center.translate(0, -14), 2.6, stroke);
    }
  }

  static void flag(
    Canvas canvas,
    Offset stemTip,
    int beams,
    bool up,
    Color color,
  ) {
    draw(
      canvas,
      String.fromCharCode(0xE240 + (beams - 1) * 2 + (up ? 0 : 1)),
      stemTip,
      color,
      centered: false,
    );
  }
}
