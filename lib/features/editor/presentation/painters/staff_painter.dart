import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/services/staff_rhythm.dart';
import '../controllers/editor_state.dart';
import 'staff_glyphs.dart';
import '../../domain/entities/staff_voicing.dart';

class StaffPainter extends CustomPainter {
  StaffPainter({
    required this.pattern,
    required this.palette,
    this.grid = GridSubdivision.sixteenth,
    this.selection,
    this.zoom = 1,
    this.playTick,
    this.voicing = StaffVoicing.handsFeet,
    this.hoveredTimeSignatureMeasureId,
  });
  final DrumPattern pattern;
  final StudioPalette palette;
  final GridSubdivision grid;
  final NoteSelection? selection;
  final double zoom;
  final double? playTick;
  final StaffVoicing voicing;
  final String? hoveredTimeSignatureMeasureId;
  static const scale = 1.2;
  static const height = 272.0;

  List<int> get voices {
    final active = <int>{
      for (final bar in pattern.measures)
        for (final note in bar.notes)
          voicing.voiceOf(DrumKit.requireById(note.instrumentId)),
    };
    return active.isEmpty ? [0] : (active.toList()..sort());
  }

  /// Выбирает ширину по музыкальной длине/zoom с минимальным расстоянием для плотных tuplets.
  double barWidth(int i) {
    final bar = pattern.measures[i];
    final tokens = [
      for (final voice in voices)
        ...StaffRhythm.engraved(bar, voicing, voice, grid),
    ];
    final shortest = tokens.map((t) => t.duration).reduce(math.min);
    // Dense tuplets need a minimum readable gap even when zoomed out.
    return math.max(
      math.max(240, bar.lengthTicks / 960 * 152) * zoom,
      bar.lengthTicks / shortest * 18 + 60,
    );
  }

  double get width => layoutWidth * scale;

  double get layoutWidth =>
      72 +
      List.generate(pattern.measureCount, barWidth).fold(0.0, (a, b) => a + b);

  /// Hit-test исходных головок в локальных координатах canvas; радиус выбора 12 px.
  NoteSelection? noteAt(Offset point) {
    point = point / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final m = pattern.measures[i];
      final w = barWidth(i);
      for (final n in m.notes) {
        final center = Offset(
          left + 42 + n.tick / m.lengthTicks * (w - 60),
          88 + StaffRhythm.position(n.instrumentId) * 5.0,
        );
        if ((point - center).distance < 12) {
          return NoteSelection(measureId: m.id, noteId: n.id);
        }
      }
      left += w;
    }
    return null;
  }

  /// Returns the measure under a score tap, including empty rhythmic space.
  String? measureAt(Offset point) {
    final x = point.dx / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final right = left + barWidth(i);
      if (x < right) return pattern.measures[i].id;
      left = right;
    }
    return null;
  }

  /// Hit-test visible meter glyphs; unchanged meters intentionally have no target.
  String? timeSignatureMeasureAt(Offset point) {
    point = point / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final measure = pattern.measures[i];
      final bool visible =
          i == 0 ||
          measure.timeSignature != pattern.measures[i - 1].timeSignature;
      if (visible &&
          _timeSignatureBounds(left, measure.timeSignature).contains(point)) {
        return measure.id;
      }
      left += barWidth(i);
    }
    return null;
  }

  Rect _timeSignatureBounds(double left, TimeSignature signature) {
    final digits = math.max(
      signature.numerator.toString().length,
      signature.denominator.toString().length,
    );
    final width = math.max(34.0, digits * 22.0 + 8);
    return Rect.fromCenter(
      center: Offset(left + 13, 108),
      width: width,
      height: 58,
    );
  }

  /// Рисует текст центрированно; music выбирает Bravura для SMuFL-пауз.
  void text(
    Canvas c,
    String s,
    double x,
    double y, {
    double size = 12,
    bool music = false,
    Color? color,
  }) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: music
            ? TextStyle(
                fontFamily: 'Bravura',
                fontSize: size,
                color: color ?? palette.textPrimary,
              )
            : StudioTypography.figure(
                palette,
                size: size,
                color: color ?? palette.textPrimary,
              ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(c, Offset(x - p.width / 2, y - p.height / 2));
  }

  @override
  /// Рисует оба голоса из StaffRhythm, затем тактовые черты и курсор. Музыкальное состояние не изменяет.
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final ink = Paint()
      ..color = palette.textPrimary
      ..strokeWidth = 1.1;
    final line = Paint()
      ..color = palette.gridPrimary
      ..strokeWidth = .7;
    const top = 88.0;
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(
        Offset(16, top + i * 10),
        Offset(layoutWidth - 8, top + i * 10),
        line,
      );
    }
    // Neutral percussion clef: two vertical bars spanning the middle lines.
    canvas.drawRect(const Rect.fromLTWH(26, 98, 4, 20), ink);
    canvas.drawRect(const Rect.fromLTWH(35, 98, 4, 20), ink);
    var left = 60.0;
    var absolute = 0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final m = pattern.measures[index];
      final w = barWidth(index);
      final start = left + 42;
      final usable = w - 60;
      double x(int tick) => start + tick / m.lengthTicks * usable;
      text(canvas, '${index + 1}', left + 12, 24, color: palette.textSecondary);
      final bool showTimeSignature =
          index == 0 ||
          m.timeSignature != pattern.measures[index - 1].timeSignature;
      if (showTimeSignature) {
        StaffGlyphs.draw(
          canvas,
          StaffGlyphs.meter(m.timeSignature.numerator),
          Offset(left + 13, 98),
          palette.textPrimary,
          glow: hoveredTimeSignatureMeasureId == m.id,
        );
        StaffGlyphs.draw(
          canvas,
          StaffGlyphs.meter(m.timeSignature.denominator),
          Offset(left + 13, 118),
          palette.textPrimary,
          glow: hoveredTimeSignatureMeasureId == m.id,
        );
      }
      for (final voice in voices) {
        final up = voice == 0;
        final stemEnd = up ? 47.0 : 169.0;
        final tokens = StaffRhythm.engraved(m, voicing, voice, grid);
        for (var ti = 0; ti < tokens.length; ti++) {
          final t = tokens[ti];
          if (!t.isRest && t.notes.every((note) => note.tick < t.tick)) {
            continue;
          }
          final xx = x(t.tick);
          if (t.isRest) {
            final glyph = switch (t.baseDuration) {
              >= 3840 => '\uE4E3',
              >= 1920 => '\uE4E4',
              >= 960 => '\uE4E5',
              >= 480 => '\uE4E6',
              >= 240 => '\uE4E7',
              >= 120 => '\uE4E8',
              _ => '\uE4E9',
            };
            text(
              canvas,
              glyph,
              xx,
              up ? 77 : 143,
              size: 31,
              music: true,
              color: palette.textPrimary,
            );
          } else {
            final ys = <double>[];
            for (final n in t.notes) {
              final instrument = DrumKit.requireById(n.instrumentId);
              final articulation =
                  instrument.supportsArticulation(n.articulation)
                  ? n.articulation
                  : NoteArticulation.normal;
              final yy = top + StaffRhythm.position(n.instrumentId) * 5;
              ys.add(yy);
              if (yy <= top - 10 || yy >= top + 50) {
                for (
                  var ledger = yy < top ? top - 10 : top + 50;
                  yy < top ? ledger >= yy : ledger <= yy;
                  ledger += yy < top ? -10 : 10
                ) {
                  canvas.drawLine(
                    Offset(xx - 8, ledger),
                    Offset(xx + 8, ledger),
                    line,
                  );
                }
              }
              StaffGlyphs.head(
                canvas,
                Offset(xx, yy),
                instrument,
                math.min(t.baseDuration, 960),
                n.tick == t.tick && articulation != NoteArticulation.accent
                    ? articulation
                    : NoteArticulation.normal,
                palette.textPrimary,
                selected: selection?.noteId == n.id,
              );
            }
            // Акцент находится снаружи штилей/связок, а не поверх головки.
            if (t.notes.any((n) {
              final instrument = DrumKit.requireById(n.instrumentId);
              return n.tick == t.tick &&
                  n.articulation == NoteArticulation.accent &&
                  instrument.supportsAccent;
            })) {
              final accentY = up ? stemEnd - 12 : stemEnd + 12;
              canvas.drawPath(
                Path()
                  ..moveTo(xx - 5, accentY - 3)
                  ..lineTo(xx + 5, accentY)
                  ..lineTo(xx - 5, accentY + 3),
                Paint()
                  ..color = palette.textPrimary
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.3,
              );
            }
            final stemX = xx + (up ? 5.4 : -5.4);
            {
              canvas.drawLine(
                Offset(stemX, up ? ys.reduce(math.max) : ys.reduce(math.min)),
                Offset(stemX, stemEnd),
                ink,
              );
            }
            final next = ti + 1 < tokens.length ? tokens[ti + 1] : null;
            final previous = ti > 0 ? tokens[ti - 1] : null;
            bool connects(StaffToken? other) =>
                other != null &&
                !other.isRest &&
                other.beams > 0 &&
                t.beams > 0 &&
                (grid.isTriplet
                    ? other.tick ~/ (grid.tickStep * 3) ==
                          t.tick ~/ (grid.tickStep * 3)
                    : other.tick ~/ m.timeSignature.pulseTicks ==
                          t.tick ~/ m.timeSignature.pulseTicks) &&
                other.triplet == t.triplet;
            final forward = connects(next);
            final backward = connects(previous);
            for (var b = 0; b < t.beams; b++) {
              final yy = stemEnd + (up ? 1 : -1) * b * 5;
              if (forward && b < next!.beams) {
                canvas.drawLine(
                  Offset(stemX, yy),
                  Offset(x(next.tick) + (up ? 5.4 : -5.4), yy),
                  Paint()
                    ..color = palette.textPrimary
                    ..strokeWidth = 3,
                );
              } else if (!backward || b >= previous!.beams) {
                if (forward || backward) {
                  // Дополнительное ребро в смешанной группе — короткий крючок,
                  // а не флажок, который пересекал бы уже существующую связку.
                  canvas.drawLine(
                    Offset(stemX, yy),
                    Offset(stemX + (forward ? 9 : -9), yy),
                    Paint()
                      ..color = palette.textPrimary
                      ..strokeWidth = 3,
                  );
                } else {
                  if (b == 0) {
                    StaffGlyphs.flag(
                      canvas,
                      Offset(stemX, stemEnd),
                      t.beams,
                      up,
                      palette.textPrimary,
                    );
                  }
                }
              }
            }
          }
          if (t.dotted && (t.isRest || t.baseDuration <= 960)) {
            final dotRows = t.isRest
                ? <double>{up ? 76 : 142}
                : <double>{
                    for (final note in t.notes)
                      top +
                          StaffRhythm.position(note.instrumentId) * 5 -
                          (StaffRhythm.position(note.instrumentId).isEven
                              ? 5
                              : 0),
                  };
            for (final y in dotRows) {
              canvas.drawCircle(Offset(xx + 11, y), 1.6, ink);
            }
          }
        }
        if (grid.isTriplet) {
          final int unit = grid.tickStep;
          final int groupSpan = unit * 3;
          final int binaryStep = groupSpan ~/ 2;
          for (
            var groupStart = 0;
            groupStart + groupSpan <= m.lengthTicks;
            groupStart += groupSpan
          ) {
            final int groupEnd = groupStart + groupSpan;
            final groupNotes = m.notes.where(
              (note) =>
                  voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                      voice &&
                  note.tick >= groupStart &&
                  note.tick < groupEnd,
            );
            if (!groupNotes.any((note) => note.tick % binaryStep != 0)) {
              continue;
            }
            final groupTokens = tokens
                .where(
                  (token) => token.tick >= groupStart && token.tick < groupEnd,
                )
                .toList();
            final isFullyBeamed =
                List.generate(3, (slot) {
                  final tick = groupStart + slot * unit;
                  return groupTokens.any(
                    (token) =>
                        token.tick == tick && !token.isRest && token.beams > 0,
                  );
                }).every((hasAttack) => hasAttack) &&
                groupTokens
                        .where((token) => !token.isRest && token.beams > 0)
                        .length ==
                    3;
            // Extend the bracket evenly past the outer rhythmic positions,
            // matching the reference while keeping it centered on the group.
            const bracketInset = 18.0;
            final double x1 = x(groupStart) - bracketInset;
            final double x2 = x(groupStart + unit * 2) + bracketInset;
            // Center the tuplet numeral on the middle rhythmic position;
            // bracket padding must not shift the numeral horizontally.
            final middle = x(groupStart + unit);
            if (isFullyBeamed) {
              // A continuous beam replaces the tuplet bracket, as in
              // conventional percussion engraving. Keep the numeral close
              // to the beam while leaving the note stems unobstructed.
              StaffGlyphs.draw(
                canvas,
                String.fromCharCode(0xE883),
                Offset(middle, up ? 36 : 188),
                palette.textPrimary,
                size: 40,
              );
              continue;
            }
            final y = up ? 30.0 : 192.0;
            final bracket = Paint()
              ..color = palette.textPrimary
              ..strokeWidth = 1.25;
            canvas.drawLine(
              Offset(x1, y + (up ? 4 : -4)),
              Offset(x1, y),
              bracket,
            );
            canvas.drawLine(Offset(x1, y), Offset(middle - 16, y), bracket);
            canvas.drawLine(Offset(middle + 16, y), Offset(x2, y), bracket);
            canvas.drawLine(
              Offset(x2, y),
              Offset(x2, y + (up ? 4 : -4)),
              bracket,
            );
            StaffGlyphs.draw(
              canvas,
              String.fromCharCode(0xE883),
              Offset(middle, y + (up ? 12 : 25)),
              palette.textPrimary,
              size: 40,
            );
          }
        }
      }
      canvas.drawLine(
        Offset(left + w - 8, top),
        Offset(left + w - 8, top + 40),
        ink,
      );
      if (playTick != null &&
          playTick! >= absolute &&
          playTick! < absolute + m.lengthTicks) {
        final xx = x((playTick! - absolute).round());
        canvas.drawLine(
          Offset(xx, 38),
          Offset(xx, 185),
          Paint()
            ..color = palette.success
            ..strokeWidth = 2,
        );
      }
      absolute += m.lengthTicks;
      left += w;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StaffPainter old) =>
      voicing != old.voicing ||
      hoveredTimeSignatureMeasureId != old.hoveredTimeSignatureMeasureId ||
      grid != old.grid ||
      pattern != old.pattern ||
      selection != old.selection ||
      zoom != old.zoom ||
      palette != old.palette ||
      playTick != old.playTick;
}
