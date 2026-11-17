import 'dart:math' as math;
import 'dart:ui';

import '../../domain/services/staff_rhythm.dart';

/// Shared screen/PDF placement. Rests in independent voices are valid, but
/// their ink must not cover noteheads, stems, beams or another rest.
abstract final class StaffRestLayout {
  static Rect inkBounds(StaffToken token, Offset origin) {
    // Bravura SVG glyph bounds, at the same 31-unit size as both renderers.
    final (width, top, bottom) = switch (token.baseDuration) {
      >= 3840 => (283.0, -9.0, 135.0),
      >= 1920 => (283.0, -142.0, 2.0),
      >= 960 => (270.0, -373.0, 375.0),
      >= 480 => (250.0, -174.0, 251.0),
      >= 240 => (320.0, -179.0, 500.0),
      >= 120 => (363.0, -426.0, 500.0),
      _ => (424.0, -430.0, 753.0),
    };
    var bounds = Rect.fromLTRB(
      origin.dx - width * .031 / 2,
      origin.dy + top * .031,
      origin.dx + width * .031 / 2,
      origin.dy + bottom * .031,
    );
    if (token.dotted) {
      bounds = bounds.expandToInclude(
        Rect.fromCircle(center: origin + const Offset(11, -1), radius: 1.6),
      );
    }
    return bounds;
  }

  static Map<StaffToken, Offset> positions(
    NotationPlan plan,
    double Function(num) x, {
    double staffTop = 88,
  }) {
    final occupied = <Rect>[];
    final heads = <Rect>[];
    for (final voice in plan.voices) {
      final directions = StaffRhythm.stemDirections(
        voice.tokens,
        voice.beams,
        defaultUp: voice.defaultUp,
      );
      for (var i = 0; i < voice.tokens.length; i++) {
        final token = voice.tokens[i];
        if (token.isRest) continue;
        final xx = x(token.positionTicks), rail = directions[i] ? 47.0 : 169.0;
        for (final note in token.notes) {
          final yy = staffTop + StaffRhythm.position(note.instrumentId) * 5;
          final head = Rect.fromCenter(
            center: Offset(xx, yy),
            width: 40,
            height: 16,
          );
          heads.add(head);
          occupied.add(head);
          if (token.baseDuration < 3840) {
            final stemX = xx + (directions[i] ? 6 : -6);
            occupied.add(
              Rect.fromLTRB(
                stemX - 2,
                math.min(yy, rail) - 2,
                stemX + 2,
                math.max(yy, rail) + 2,
              ),
            );
          }
          final grace = note.graceGroup;
          if (grace != null) {
            for (var j = 0; j < grace.hits.length; j++) {
              occupied.add(
                Rect.fromCenter(
                  center: Offset(
                    xx - 36 - j * 14,
                    staffTop +
                        StaffRhythm.position(grace.hits[j].instrumentId) * 5,
                  ),
                  width: 16,
                  height: 18,
                ),
              );
            }
          }
        }
        if (voice.beams[i].forward > 0 && i + 1 < voice.tokens.length) {
          final next = x(voice.tokens[i + 1].positionTicks);
          final last = rail + (directions[i] ? 1 : -1) * (token.beams - 1) * 5;
          occupied.add(
            Rect.fromLTRB(
              math.min(xx, next) - 3,
              math.min(rail, last) - 3,
              math.max(xx, next) + 3,
              math.max(rail, last) + 3,
            ),
          );
        }
      }
      for (final group in voice.tuplets) {
        final y = voice.defaultUp ? 22.0 : 182.0;
        occupied.add(
          Rect.fromLTRB(
            x(group.start.approximateTicks) - 10,
            y - 10,
            x((group.end - group.unit).approximateTicks) + 10,
            y + 10,
          ),
        );
      }
    }
    for (final accent in plan.accents) {
      occupied.add(
        Rect.fromCenter(
          center: Offset(x(accent.position.approximateTicks), 38),
          width: 22,
          height: 22,
        ),
      );
    }
    final result = <StaffToken, Offset>{};
    for (final voice in plan.voices) {
      final sign = voice.defaultUp ? -1 : 1;
      for (final token in voice.tokens.where(
        (t) => t.isRest && !t.isMeasureRest,
      )) {
        final initial = Offset(
          x(token.positionTicks),
          (voice.defaultUp ? 77.0 : 143.0) + sign * voice.lane * 14,
        );
        Offset? best;
        var score = double.infinity;
        for (final dx in [0.0, -18.0, 18.0]) {
          for (final dy in [
            0,
            for (var n = 1; n <= 14; n++) ...[sign * n * 12, -sign * n * 12],
          ]) {
            final candidate = initial + Offset(dx, dy.toDouble());
            final bounds = inkBounds(token, candidate).inflate(3);
            if (bounds.top < 2 || bounds.bottom > 266) continue;
            if (heads.any(bounds.overlaps)) continue;
            var overlap = 0.0;
            for (final other in occupied) {
              if (bounds.overlaps(other)) {
                final intersection = bounds.intersect(other);
                overlap += intersection.width * intersection.height;
              }
            }
            if (overlap < score) {
              score = overlap;
              best = candidate;
            }
            if (score == 0) break;
          }
          if (score == 0) break;
        }
        // Even an exceptionally crowded column must keep rests off noteheads.
        // The bottom reserve is below the lowest supported drum pitch/rail.
        final origin = best ?? Offset(initial.dx, 240);
        result[token] = origin;
        occupied.add(inkBounds(token, origin).inflate(3));
      }
    }
    return result;
  }
}
