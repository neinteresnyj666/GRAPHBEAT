import '../../domain/services/staff_rhythm.dart';

/// Shared screen/PDF/rest-collision placement for independent simultaneous groups.
abstract final class TupletBracketLayout {
  static Map<NotationTuplet, ({double y, bool visible})> positions(
    NotationPlan plan, {
    double staffTop = 88,
  }) {
    final result = <NotationTuplet, ({double y, bool visible})>{};
    final placed = <({NotationTuplet group, bool up, int level})>[];
    for (final voice in plan.voices) {
      for (final group in voice.tuplets) {
        final up = voice.tupletUp(group);
        final duplicate = placed
            .where(
              (v) =>
                  v.up == up &&
                  v.group.start == group.start &&
                  v.group.end == group.end &&
                  v.group.actualCount == group.actualCount &&
                  v.group.normalCount == group.normalCount,
            )
            .firstOrNull;
        var level = duplicate?.level ?? 0;
        if (duplicate == null) {
          while (placed.any(
            (v) =>
                v.up == up &&
                v.level == level &&
                v.group.start.compareTo(group.end) < 0 &&
                v.group.end.compareTo(group.start) > 0,
          )) {
            level++;
          }
          placed.add((group: group, up: up, level: level));
        }
        result[group] = (
          y: up ? staffTop - 54 - level * 22 : staffTop + 40 + 54 + level * 22,
          visible: duplicate == null,
        );
      }
    }
    return result;
  }
}
