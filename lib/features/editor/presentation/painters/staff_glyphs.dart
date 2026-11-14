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
    double glowStrength = 1,
  }) {
    final double glowSpread = glowStrength > 1 ? 1.25 : 1;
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
                    color: color.withValues(
                      alpha: (.28 * glowStrength).clamp(0, 1).toDouble(),
                    ),
                    blurRadius: size * .16 * glowSpread,
                  ),
                  Shadow(
                    color: color.withValues(
                      alpha: (.32 * glowStrength).clamp(0, 1).toDouble(),
                    ),
                    blurRadius: size * .07 * glowSpread,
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
    DrumTechnique technique = DrumTechnique.standard,
    bool selected = false,
    double size = 40,
  }) {
    final whole = baseDuration >= 3840;
    final half = baseDuration >= 1920;
    final code = switch (instrument.noteheadFor(technique)) {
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
    draw(
      canvas,
      String.fromCharCode(code),
      center,
      color,
      size: size,
      glow: selected,
      glowStrength: selected ? 4 : 1,
    );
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
    if (articulation == NoteArticulation.open ||
        articulation == NoteArticulation.footSplash) {
      canvas.drawCircle(center.translate(0, -14), 2.6, stroke);
    }
    if (technique == DrumTechnique.choked) {
      canvas.drawCircle(center.translate(0, -14), 2.2, Paint()..color = color);
    }
  }

  static void flag(
    Canvas canvas,
    Offset stemTip,
    int beams,
    bool up,
    Color color, {
    double size = 40,
  }) {
    draw(
      canvas,
      String.fromCharCode(0xE240 + (beams - 1) * 2 + (up ? 0 : 1)),
      stemTip,
      color,
      centered: false,
      size: size,
    );
  }
}
