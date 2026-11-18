import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/services/staff_rhythm.dart';

/// Bravura uses four staff spaces per em. Draw at the musical baseline,
/// not the centre of the font's (much taller) text line box.
abstract final class StaffGlyphs {
  static final Map<int, double> _noteheadHalfWidths = <int, double>{};

  /// Chooses the notehead in a chord that actually sits on the shared stem.
  /// Collision-avoiding heads are shifted horizontally; anchoring to one of
  /// those shifted heads makes beams miss the note column.
  static DrumNote stemAnchorNote(
    List<DrumNote> notes,
    Map<String, double> headOffsets, {
    required bool stemsUp,
  }) {
    final centeredHeads = notes
        .where((note) => (headOffsets[note.id] ?? 0).abs() < .001)
        .toList();
    final candidates = centeredHeads.isEmpty ? notes : centeredHeads;
    return candidates.reduce((a, b) {
      final int aPosition = StaffRhythm.position(a.instrumentId);
      final int bPosition = StaffRhythm.position(b.instrumentId);
      return (stemsUp ? bPosition > aPosition : bPosition < aPosition) ? b : a;
    });
  }

  /// Horizontal distance from a notehead center to the stem side, based on
  /// the Bravura glyph's advance width. A single fixed x offset leaves visible
  /// gaps on narrow heads such as diamond and circle-cross.
  static double stemAttachmentX(
    DrumInstrument instrument,
    DrumTechnique technique,
    int baseDuration, {
    double size = 40,
  }) {
    final bool whole = baseDuration >= 3840;
    final bool half = baseDuration >= 1920;
    final code = headCode(instrument, baseDuration, technique);
    final double? specialAdvance = switch (code) {
      0xE0F7 => 250,
      0xE0F8 || 0xE0F9 => 385,
      0xE0D9 || 0xE0DB => 245,
      _ => null,
    };
    if (specialAdvance != null) return specialAdvance * size / 2000;
    final double advance = switch (instrument.noteheadFor(technique)) {
      NoteheadGlyph.solid => whole ? 422 : 295,
      NoteheadGlyph.cross =>
        whole
            ? 377
            : half
            ? 334
            : 290,
      NoteheadGlyph.circleCross => 249,
      NoteheadGlyph.diamond => 245,
      NoteheadGlyph.triangle => half ? 285 : 293,
    };
    return advance * size / 2000;
  }

  /// Vertical inset from notehead center to the actual contour at the stem's
  /// x position. The side points of a circle-cross and diamond are centered;
  /// triangle heads meet the stem at their lower corners.
  static double stemAttachmentOffset(
    DrumInstrument instrument,
    DrumTechnique technique, {
    required bool stemsUp,
    double size = 40,
  }) {
    if (technique == DrumTechnique.rimshot && instrument.id == 'snare') {
      return 0;
    }
    if (instrument.id == 'china' ||
        instrument.id == 'crash' ||
        instrument.id == 'splash') {
      return (stemsUp ? -1 : 1) * size * .10;
    }
    return switch (instrument.noteheadFor(technique)) {
      NoteheadGlyph.solid => 0,
      NoteheadGlyph.cross => (stemsUp ? -1 : 1) * size * .10,
      NoteheadGlyph.circleCross || NoteheadGlyph.diamond => 0,
      NoteheadGlyph.triangle => size * .125,
    };
  }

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
    final code = headCode(instrument, baseDuration, technique);
    draw(
      canvas,
      String.fromCharCode(code),
      center,
      color,
      size: size,
      glow: selected,
      glowStrength: selected ? 4 : 1,
    );
    if (instrument.id == 'china') {
      canvas.drawLine(
        center.translate(-size * .1925, 0),
        center.translate(size * .1925, 0),
        Paint()
          ..color = color
          ..strokeWidth = size * .035,
      );
    }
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
        technique == DrumTechnique.open ||
        articulation == NoteArticulation.footSplash) {
      canvas.drawCircle(center.translate(0, -14), 2.6, stroke);
    }
    if (technique == DrumTechnique.choked) {
      canvas.drawCircle(center.translate(0, -14), 2.2, Paint()..color = color);
    }
  }

  /// Horizontal ink extent of the same Bravura notehead used by [head].
  /// Hairpins use it to meet the outer edge of their first and last noteheads.
  static double headHalfWidth(
    DrumInstrument instrument,
    int baseDuration,
    DrumTechnique technique, {
    double size = 40,
  }) {
    final int code = headCode(instrument, baseDuration, technique);
    // The Splash hat extends beyond its glyph advance on both sides.
    if (code == 0xE0F9) return size * .266;
    return _noteheadHalfWidths.putIfAbsent(code, () {
      final text = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(code),
          style: TextStyle(fontFamily: 'Bravura', fontSize: size),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final boxes = text.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      if (boxes.isEmpty) return text.width / 2;
      final double left = boxes.map((box) => box.left).reduce(math.min);
      final double right = boxes.map((box) => box.right).reduce(math.max);
      final double glyphCenter = text.width / 2;
      return math.max((left - glyphCenter).abs(), (right - glyphCenter).abs());
    });
  }

  static int headCode(
    DrumInstrument instrument,
    int baseDuration,
    DrumTechnique technique,
  ) {
    if (instrument.isHiHat && technique == DrumTechnique.halfOpen) {
      return 0xE0F7;
    }
    if (instrument.id == 'snare' && technique == DrumTechnique.rimshot) {
      return baseDuration >= 1920 ? 0xE0D9 : 0xE0DB;
    }
    if (instrument.id == 'china' || instrument.id == 'crash') return 0xE0F8;
    if (instrument.id == 'splash') return 0xE0F9;
    final whole = baseDuration >= 3840;
    final half = baseDuration >= 1920;
    return switch (instrument.noteheadFor(technique)) {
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
