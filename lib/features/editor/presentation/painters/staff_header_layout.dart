import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/entities/measure.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/triplet_feel.dart';
import 'staff_glyphs.dart';
import 'staff_measure_layout.dart';

/// Screen and PDF consume the same header primitives, outside the notation body.
sealed class HeaderPrimitive {
  const HeaderPrimitive();
}

class HeaderGlyph extends HeaderPrimitive {
  const HeaderGlyph(this.code, this.at, this.size);
  final int code;
  final Offset at;
  final double size;
}

class HeaderLine extends HeaderPrimitive {
  const HeaderLine(this.a, this.b, this.width);
  final Offset a, b;
  final double width;
}

class HeaderDot extends HeaderPrimitive {
  const HeaderDot(this.at, this.radius);
  final Offset at;
  final double radius;
}

class HeaderText extends HeaderPrimitive {
  const HeaderText(this.text, this.at, this.size);
  final String text;
  final Offset at;
  final double size;
}

class HeaderPlacement {
  const HeaderPlacement(this.measureId, this.kind, this.bounds);
  final String measureId, kind;
  final Rect bounds;
}

final class StaffHeaderLayout {
  StaffHeaderLayout(
    this.pattern,
    this.barWidth, {
    this.showTempoAtStart = true,
    this.continuesSection = false,
  }) {
    _build();
  }
  final DrumPattern pattern;
  final double Function(int) barWidth;
  final bool showTempoAtStart, continuesSection;
  final primitives = <HeaderPrimitive>[];
  final placements = <HeaderPlacement>[];

  /// A conservative common reserve keeps all systems aligned and supports even
  /// several tempo changes inside a single bar without overlapping labels.
  static final _heights = Expando<double>();
  static double heightFor(DrumPattern pattern) =>
      _heights[pattern] ??= _heightFor(pattern);
  static double _heightFor(DrumPattern pattern) {
    final marks = pattern.tempoMarks;
    var rows = 0, start = 0, cursor = 0;
    for (final bar in pattern.measures) {
      final before = cursor;
      final atStart = cursor < marks.length && marks[cursor].tick == start;
      while (cursor < marks.length &&
          marks[cursor].tick < start + bar.lengthTicks) {
        cursor++;
      }
      rows = math.max(rows, cursor - before + (atStart ? 0 : 1));
      start += bar.lengthTicks;
    }
    return rows * 26.0 +
        (pattern.measures.any((m) => m.notation.tripletFeel != null) ? 66 : 0) +
        (pattern.measures.any((m) => m.sectionName != null) ? 18 : 0) +
        (pattern.measures.any((m) => _beatLabels(m).isNotEmpty) ? 16 : 0) +
        8;
  }

  static Iterable<(int, String)> _beatLabels(Measure bar) sync* {
    String normalize(String label) =>
        label.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
    final title = normalize(bar.sectionName ?? '');
    for (final entry in bar.notation.importedBeatText.entries) {
      final tick = int.tryParse(entry.key);
      if (tick == null || tick < 0 || tick >= bar.lengthTicks) continue;
      final label = entry.value;
      if (title.isEmpty) {
        yield (tick, label);
        continue;
      }
      if (normalize(label) == title) continue;
      // Older imports may have joined distinct labels from simultaneous voices.
      final remaining = label
          .split(' · ')
          .where((part) => normalize(part) != title);
      yield (tick, remaining.join(' · '));
    }
  }

  double get height => heightFor(pattern);

  void _build() {
    final marks = pattern.tempoMarks
        .where((m) => showTempoAtStart || m.tick != 0)
        .toList();
    var maxTempoRows = 0, absolute = 0;
    for (final bar in pattern.measures) {
      maxTempoRows = math.max(
        maxTempoRows,
        pattern.tempoMarks
            .where(
              (m) => m.tick >= absolute && m.tick < absolute + bar.lengthTicks,
            )
            .length,
      );
      absolute += bar.lengthTicks;
    }
    final feelY = maxTempoRows * 26.0;
    final sectionY =
        feelY +
        (pattern.measures.any((m) => m.notation.tripletFeel != null) ? 66 : 0);
    final beatTextY =
        sectionY +
        (pattern.measures.any((m) => m.sectionName != null) ? 18 : 0);
    var left = 60.0;
    absolute = 0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final bar = pattern.measures[i], width = barWidth(i);
      final available = math.max(1.0, width - 20);
      final localMarks = marks
          .where(
            (m) => m.tick >= absolute && m.tick < absolute + bar.lengthTicks,
          )
          .toList();
      for (var j = 0; j < localMarks.length; j++) {
        final mark = localMarks[j];
        final xx =
            (left + 10 + (mark.tick - absolute) / bar.lengthTicks * available)
                .clamp(left + 10, left + width - 70)
                .toDouble();
        final yy = j * 26.0;
        primitives.add(HeaderGlyph(0xE0A4, Offset(xx + 4, yy + 19), 24));
        primitives.add(
          HeaderLine(Offset(xx + 7.54, yy + 19), Offset(xx + 7.54, yy + 2), .9),
        );
        primitives.add(
          HeaderLine(Offset(xx + 15, yy + 10), Offset(xx + 23, yy + 10), .8),
        );
        primitives.add(
          HeaderLine(Offset(xx + 15, yy + 14), Offset(xx + 23, yy + 14), .8),
        );
        // Keep the original engraved Bravura numerals used by the tempo mark.
        var digitX = xx + 28;
        for (final code in StaffGlyphs.meter(mark.bpm).runes) {
          final digit = TextPainter(
            text: TextSpan(
              text: String.fromCharCode(code),
              style: const TextStyle(fontFamily: 'Bravura', fontSize: 22),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          primitives.add(
            HeaderGlyph(code, Offset(digitX + digit.width / 2, yy + 12), 22),
          );
          digitX += digit.width;
          digit.dispose();
        }
        placements.add(
          HeaderPlacement(bar.id, 'tempo', Rect.fromLTWH(xx, yy, 60, 24)),
        );
      }
      final feel = bar.notation.tripletFeel;
      if (feel != null) {
        final scale = math.min(.75, available / 158);
        final origin = Offset(left + 10, feelY + 2);
        _feel(feel, origin, scale);
        placements.add(
          HeaderPlacement(
            bar.id,
            'feel',
            Rect.fromLTWH(origin.dx, origin.dy, 158 * scale, 76 * scale),
          ),
        );
      }
      if (bar.sectionName != null &&
          (i == 0
              ? !continuesSection
              : pattern.measures[i - 1].sectionName != bar.sectionName)) {
        final title = bar.sectionName!.toUpperCase();
        final measure = TextPainter(
          text: TextSpan(
            text: title,
            style: const TextStyle(fontFamily: 'Inter', fontSize: 9),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final size =
            9.0 * math.min(1.0, available / math.max(1.0, measure.width));
        measure.dispose();
        primitives.add(
          HeaderText(title, Offset(left + 10, sectionY + 2), size),
        );
        placements.add(
          HeaderPlacement(
            bar.id,
            'section',
            Rect.fromLTWH(left + 10, sectionY, available, 16),
          ),
        );
      }
      for (final (tick, label) in _beatLabels(bar)) {
        final x = left + StaffMeasureLayout(bar, width).x(tick.toDouble());
        primitives.add(HeaderText(label, Offset(x, beatTextY + 2), 9));
      }
      left += width;
      absolute += bar.lengthTicks;
    }
  }

  void _feel(TripletFeel feel, Offset origin, double scale) {
    Offset p(double x, double y) => origin + Offset(x, y) * scale;
    void line(double x, double y, double xx, double yy, [double width = 1.2]) =>
        primitives.add(HeaderLine(p(x, y), p(xx, yy), width * scale));
    void pair(
      double x,
      double right, {
      int beams = 1,
      int leftBeams = 0,
      int rightBeams = 0,
      bool dotLeft = false,
      bool dotRight = false,
    }) {
      for (final xx in [x, right]) {
        primitives.add(HeaderGlyph(0xE0A4, p(xx, 59), 40 * scale));
        line(xx + 5.9, 59, xx + 5.9, 28);
      }
      for (var b = 0; b < beams; b++) {
        line(x + 5.9, 28 + b * 5, right + 5.9, 28 + b * 5, 3);
      }
      for (var b = beams; b < leftBeams; b++) {
        line(x + 5.9, 28 + b * 5, x + 15.9, 28 + b * 5, 3);
      }
      for (var b = beams; b < rightBeams; b++) {
        if (beams == 0) {
          primitives.add(
            HeaderGlyph(
              0xE240 + (rightBeams - 1) * 2,
              p(right + 5.9, 28),
              40 * scale,
            ),
          );
          break;
        }
        line(right - 4.1, 28 + b * 5, right + 5.9, 28 + b * 5, 3);
      }
      if (dotLeft) primitives.add(HeaderDot(p(x + 12, 59), 1.6 * scale));
      if (dotRight) primitives.add(HeaderDot(p(right + 12, 59), 1.6 * scale));
    }

    // Same Bravura heads, flags, beam counts and ratios as the Feel chooser.
    final beams = feel.unit == 240 ? 2 : 1;
    final triplet =
        feel == TripletFeel.triplet8th || feel == TripletFeel.triplet16th;
    final dotted =
        feel == TripletFeel.dotted8th || feel == TripletFeel.dotted16th;
    final scottish =
        feel == TripletFeel.scottish8th || feel == TripletFeel.scottish16th;
    primitives.add(HeaderText('(', p(0, 31), 25 * scale));
    pair(17, 43, beams: beams);
    line(65, 41, 77, 41);
    line(65, 48, 77, 48);
    pair(
      98,
      130,
      beams: triplet ? beams - 1 : beams,
      leftBeams: scottish
          ? beams + 1
          : triplet
          ? beams - 1
          : beams,
      rightBeams: triplet
          ? beams
          : dotted
          ? beams + 1
          : beams,
      dotLeft: dotted,
      dotRight: scottish,
    );
    if (triplet) {
      line(98, 20, 98, 15);
      line(98, 15, 108, 15);
      line(128, 15, 140, 15);
      line(140, 15, 140, 20);
      primitives.add(HeaderGlyph(0xE883, p(119, 13), 34 * scale));
    }
    primitives.add(HeaderText(')', p(149, 31), 25 * scale));
  }
}

class StaffHeaderPainter extends CustomPainter {
  const StaffHeaderPainter(this.layout, this.color);
  final StaffHeaderLayout layout;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(1.2);
    for (final item in layout.primitives) {
      switch (item) {
        case HeaderGlyph():
          StaffGlyphs.draw(
            canvas,
            String.fromCharCode(item.code),
            item.at,
            color,
            size: item.size,
            centered: item.code != 0xE240,
          );
        case HeaderLine():
          canvas.drawLine(
            item.a,
            item.b,
            Paint()
              ..color = color
              ..strokeWidth = item.width,
          );
        case HeaderDot():
          canvas.drawCircle(item.at, item.radius, Paint()..color = color);
        case HeaderText():
          final text = TextPainter(
            text: TextSpan(
              text: item.text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: item.size,
                color: color,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          text.paint(canvas, item.at);
          text.dispose();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StaffHeaderPainter old) =>
      old.layout != layout || old.color != color;
}
