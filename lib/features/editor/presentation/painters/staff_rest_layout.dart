import 'tuplet_bracket_layout.dart';

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../domain/entities/note.dart';
import '../../domain/services/staff_rhythm.dart';
import 'staff_glyphs.dart';
import 'staff_measure_layout.dart';

/// Shared screen/PDF placement. Rests in independent voices are valid, but
/// their ink must not cover noteheads, stems, beams or another rest.
abstract final class StaffRestLayout {
  static double preferredY({
    required int baseDuration,
    required bool defaultUp,
    required bool multipleVoices,
    double staffTop = 88,
    int lane = 0,
  }) {
    final sign = defaultUp ? -1 : 1;
    final shift = multipleVoices ? sign * 10.0 : 0.0;
    return switch (baseDuration) {
      >= 3840 => staffTop + 30 + shift,
      >= 1920 => staffTop + 20 + shift,
      _ =>
        (multipleVoices
                ? (defaultUp ? 77.0 : 143.0) + staffTop - 88
                : staffTop + 20) +
            sign * lane * 14,
    };
  }

  static String glyphForDuration(int durationTicks) => switch (durationTicks) {
    >= 3840 => '\uE4E3',
    >= 1920 => '\uE4E4',
    >= 960 => '\uE4E5',
    >= 480 => '\uE4E6',
    >= 240 => '\uE4E7',
    >= 120 => '\uE4E8',
    _ => '\uE4E9',
  };

  /// Bounds the ink as it is actually painted: whole and half rests are
  /// baseline-anchored, while shorter rests use the centered text helper.
  static Rect hitBounds(StaffToken token, Offset origin) {
    if (token.baseDuration >= 1920) return inkBounds(token, origin);
    final TextPainter text = TextPainter(
      text: TextSpan(
        text: glyphForDuration(token.baseDuration),
        style: const TextStyle(fontFamily: 'Bravura', fontSize: 31),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final Rect bounds = Rect.fromCenter(
      center: origin,
      width: text.width,
      height: text.height,
    );
    text.dispose();
    return token.dotted
        ? bounds.expandToInclude(
            Rect.fromCircle(center: origin + const Offset(11, -1), radius: 1.6),
          )
        : bounds;
  }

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
    List<Rect> exclusions = const [],
  }) {
    final occupied = <Rect>[...exclusions];
    final heads = <Rect>[];
    for (final voice in plan.voices) {
      final directions = voice.directions;
      for (var i = 0; i < voice.tokens.length; i++) {
        final token = voice.tokens[i];
        if (token.isRest) continue;
        final xx = x(token.positionTicks) + voice.engravingOffset,
            rail =
                (directions[i] ? 47.0 : 169.0) +
                staffTop -
                88 +
                (directions[i] ? -1 : 1) * voice.engravingLevel * 18;
        for (final note in token.notes) {
          final yy = staffTop + StaffRhythm.position(note.instrumentId) * 5;
          final clustered = token.notes.any(
            (other) =>
                other.id != note.id &&
                (StaffRhythm.position(other.instrumentId) -
                            StaffRhythm.position(note.instrumentId))
                        .abs() <=
                    1,
          );
          final head = Rect.fromCenter(
            center: Offset(xx, yy),
            // Only adjacent chord heads need the extra displacement envelope.
            width: clustered ? 40 : 20,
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
            if (token.beams > 0 &&
                voice.beams[i].forward == 0 &&
                voice.beams[i].backward == 0) {
              final overhang = token.beams >= 3
                  ? (token.beams - 2) * StaffGlyphs.beamSeparation
                  : 1.0;
              occupied.add(
                Rect.fromLTRB(
                  stemX - 1,
                  rail - (directions[i] ? overhang : 34) - 1,
                  stemX + 14,
                  rail + (directions[i] ? 34 : overhang) + 1,
                ),
              );
            }
          }
          final grace = note.graceGroup;
          if (grace != null) {
            for (var j = 0; j < grace.hits.length; j++) {
              occupied.add(
                Rect.fromCenter(
                  center: Offset(
                    StaffMeasureLayout.graceX(
                      xx,
                      j,
                      lead: grace.kind == GraceGroupKind.drag
                          ? StaffMeasureLayout.dragGraceLead
                          : StaffMeasureLayout.graceLead,
                    ),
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
          final last =
              rail +
              (directions[i] ? 1 : -1) *
                  (token.beams - 1) *
                  StaffGlyphs.beamSeparation;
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
        final y = TupletBracketLayout.positions(
          plan,
          staffTop: staffTop,
        )[group]!.y;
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
      final rests = voice.tokens
          .where((t) => t.isRest && !t.isMeasureRest && !t.isSpacer)
          .toList();
      if (rests.isEmpty) continue;
      final multipleVoices =
          plan.voices.any((v) => v.tokens.any((t) => !t.isRest)) &&
          plan.voices.map((v) => v.profileVoice).toSet().length > 1;
      bool isLongRest(StaffToken token) => token.baseDuration >= 1920;
      final minY = rests
          .map((t) => 5.1 - inkBounds(t, Offset.zero).top)
          .reduce(math.max);
      final maxY = rests
          .map((t) => 262.9 - inkBounds(t, Offset.zero).bottom)
          .reduce(math.min);
      Map<StaffToken, Offset>? best;
      var bestOverlap = double.infinity, bestMovement = double.infinity;
      // Choose ONE row for the entire voice. A collision must never move a
      // single rest onto a different vertical level from its neighbours.
      for (final dy in [
        0,
        for (var n = 1; n <= 5; n++) ...[sign * n * 2, -sign * n * 2],
        for (var n = 1; n <= 14; n++) ...[sign * n * 12, -sign * n * 12],
      ]) {
        final row = <StaffToken, Offset>{};
        final rowInk = <Rect>[];
        var rowOverlap = 0.0, movement = 0.0;
        var previousX = double.negativeInfinity;
        for (final token in rests) {
          final double targetY =
              preferredY(
                baseDuration: token.baseDuration,
                defaultUp:
                    token.sharedAcrossProfiles || token.restSourceIds.isNotEmpty
                    ? false
                    : voice.defaultUp,
                multipleVoices:
                    token.sharedAcrossProfiles || token.restSourceIds.isNotEmpty
                    ? false
                    : multipleVoices,
                staffTop: staffTop,
                lane:
                    token.sharedAcrossProfiles || token.restSourceIds.isNotEmpty
                    ? 0
                    : voice.lane,
              ) +
              (token.restSourceIds.isNotEmpty ? token.staffOffset * 5.0 : 0);
          final double y = isLongRest(token)
              ? targetY
              : (targetY + dy).clamp(minY, maxY);
          final xx = x(token.positionTicks);
          Offset? placed;
          var overlapScore = double.infinity, moveScore = double.infinity;
          // Use actual obstacle edges: a small valid horizontal gap must not
          // be missed because it lies between arbitrary search-grid steps.
          final relative = inkBounds(token, Offset(0, y)).inflate(3);
          final offsets = <double>{0};
          for (final obstacle in [...occupied, ...rowInk]) {
            if (relative.top >= obstacle.bottom ||
                relative.bottom <= obstacle.top) {
              continue;
            }
            final dx = obstacle.right - relative.left + .1 - xx;
            if (dx > 0 && dx <= 36) offsets.add(dx);
          }
          // Never pull a rest behind the onset preceding its silent interval.
          for (final dx in offsets.toList()..sort()) {
            final candidate = Offset(xx + dx, y);
            final bounds = inkBounds(token, candidate).inflate(3);
            if (candidate.dx <= previousX ||
                heads.any(bounds.overlaps) ||
                rowInk.any(bounds.overlaps)) {
              continue;
            }
            var overlap = 0.0;
            for (final other in occupied) {
              if (bounds.overlaps(other)) {
                final intersection = bounds.intersect(other);
                overlap += intersection.width * intersection.height;
              }
            }
            if (overlap < overlapScore ||
                (overlap == overlapScore && dx.abs() < moveScore)) {
              overlapScore = overlap;
              moveScore = dx.abs();
              placed = candidate;
            }
          }
          if (placed == null) {
            row.clear();
            break;
          }
          row[token] = placed;
          rowInk.add(inkBounds(token, placed).inflate(3));
          previousX = placed.dx;
          rowOverlap += overlapScore;
          movement += (y - targetY).abs();
          movement += moveScore * .2;
        }
        if (row.length != rests.length) continue;
        if (rowOverlap < bestOverlap ||
            (rowOverlap == bestOverlap && movement < bestMovement)) {
          bestOverlap = rowOverlap;
          bestMovement = movement;
          best = row;
        }
        if (bestOverlap == 0 && bestMovement == 0) break;
      }
      // A dense reserve row also stays horizontal. Pack left-to-right rather
      // than stacking individual signs vertically or reversing their order.
      if (best == null) {
        best = <StaffToken, Offset>{};
        var right = double.negativeInfinity;
        final y = 240.0.clamp(minY, maxY);
        for (final token in rests) {
          final relative = inkBounds(token, Offset.zero).inflate(3);
          final xx = math.max(
            x(token.positionTicks),
            right - relative.left + 1,
          );
          final origin = Offset(xx, y);
          best[token] = origin;
          right = inkBounds(token, origin).inflate(3).right;
        }
      }
      result.addAll(best);
      occupied.addAll(
        best.entries.map((e) => inkBounds(e.key, e.value).inflate(3)),
      );
    }
    return result;
  }
}
