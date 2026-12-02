import '../../domain/entities/musical_position.dart';
import '../../domain/services/staff_rhythm.dart';

/// Shared screen/PDF/rest-collision placement for independent simultaneous groups.
abstract final class TupletBracketLayout {
  static String _positionKey(MusicalPosition position) =>
      '${position.numerator}/${position.denominator}';

  static String _shapeKey(NotationTuplet group, bool up) =>
      '$up:${group.actualCount}:${group.normalCount}:'
      '${_positionKey(group.start)}:${_positionKey(group.end)}';

  static Map<
    NotationTuplet,
    ({double y, bool visible, MusicalPosition start, MusicalPosition end})
  >
  positions(NotationPlan plan, {double staffTop = 88}) {
    final entries = <({NotationTuplet group, bool up})>[
      for (final voice in plan.voices)
        for (final group in voice.tuplets)
          (group: group, up: voice.tupletUp(group)),
    ];
    final exactShapes = <String, List<({NotationTuplet group, bool up})>>{};
    for (final entry in entries) {
      (exactShapes[_shapeKey(entry.group, entry.up)] ??= []).add(entry);
    }

    // A finer 3:2 subdivision belongs under its existing broader tuplet label.
    // The groups can be in different voices, so compare exact musical spans
    // across the complete plan rather than relying on voice-scoped IDs.
    final ownerByShape = <String, String>{};
    for (final entry in exactShapes.values.map((items) => items.first)) {
      final group = entry.group;
      if (group.independent) continue;
      final parents =
          exactShapes.values
              .map((items) => items.first)
              .where(
                (candidate) =>
                    candidate.up == entry.up &&
                    !candidate.group.independent &&
                    candidate.group.actualCount == group.actualCount &&
                    candidate.group.normalCount == group.normalCount &&
                    candidate.group.baseDuration > group.baseDuration &&
                    candidate.group.start.compareTo(group.start) <= 0 &&
                    candidate.group.end.compareTo(group.end) >= 0,
              )
              .toList()
            ..sort(
              (a, b) => (a.group.end - a.group.start).compareTo(
                b.group.end - b.group.start,
              ),
            );
      if (parents.isNotEmpty) {
        ownerByShape[_shapeKey(group, entry.up)] = _shapeKey(
          parents.first.group,
          parents.first.up,
        );
      }
    }

    // If the score contains only the smaller groups, combine distinct 16th
    // (or finer) 3:2 groups that lie in the same quarter-triplet span. This
    // keeps the single parent indication even when that parent voice has no
    // attack at every subdivision.
    const parentTripletSpanTicks = 1920;
    final siblingBuckets = <String, List<String>>{};
    for (final entry in exactShapes.values.map((items) => items.first)) {
      final group = entry.group;
      if (group.independent ||
          group.baseDuration > 240 ||
          ownerByShape.containsKey(_shapeKey(group, entry.up))) {
        continue;
      }
      final bucket = (group.start.approximateTicks ~/ parentTripletSpanTicks)
          .toInt();
      if (group.end.approximateTicks > (bucket + 1) * parentTripletSpanTicks) {
        continue;
      }
      final key =
          '${entry.up}:${group.actualCount}:${group.normalCount}:$bucket';
      (siblingBuckets[key] ??= []).add(_shapeKey(group, entry.up));
    }
    final siblingOwner = <String, String>{};
    for (final shapes in siblingBuckets.values) {
      final distinct = shapes.toSet().toList();
      if (distinct.length < 2) continue;
      distinct.sort((a, b) {
        final left = exactShapes[a]!.first.group.start;
        final right = exactShapes[b]!.first.group.start;
        return left.compareTo(right);
      });
      final owner = distinct.first;
      for (final shape in distinct) {
        siblingOwner[shape] = owner;
      }
    }

    final membersByOwner = <String, List<({NotationTuplet group, bool up})>>{};
    for (final entry in exactShapes.values.map((items) => items.first)) {
      final shape = _shapeKey(entry.group, entry.up);
      final owner = ownerByShape[shape] ?? siblingOwner[shape] ?? shape;
      (membersByOwner[owner] ??= []).addAll(exactShapes[shape]!);
    }

    final components =
        <
          ({
            String owner,
            bool up,
            int count,
            MusicalPosition start,
            MusicalPosition end,
            int level,
          })
        >[];
    for (final entry in membersByOwner.entries) {
      final members = entry.value;
      var start = members.first.group.start;
      var end = members.first.group.end - members.first.group.unit;
      for (final member in members.skip(1)) {
        if (member.group.start.compareTo(start) < 0) {
          start = member.group.start;
        }
        final lastOnset = member.group.end - member.group.unit;
        if (lastOnset.compareTo(end) > 0) end = lastOnset;
      }
      components.add((
        owner: entry.key,
        up: members.first.up,
        count: members.first.group.actualCount,
        start: start,
        end: end,
        level: 0,
      ));
    }
    components.sort((a, b) => a.start.compareTo(b.start));

    final placed =
        <({bool up, int level, MusicalPosition start, MusicalPosition end})>[];
    final resolved =
        <
          String,
          ({double y, bool visible, MusicalPosition start, MusicalPosition end})
        >{};
    for (final component in components) {
      var level = 0;
      while (placed.any(
        (other) =>
            other.up == component.up &&
            other.level == level &&
            other.start.compareTo(component.end) <= 0 &&
            other.end.compareTo(component.start) >= 0,
      )) {
        level++;
      }
      placed.add((
        up: component.up,
        level: level,
        start: component.start,
        end: component.end,
      ));
      resolved[component.owner] = (
        y: component.up
            ? staffTop - 54 - level * 22
            : staffTop + 40 + 54 + level * 22,
        visible: true,
        start: component.start,
        end: component.end,
      );
    }

    final result =
        <
          NotationTuplet,
          ({double y, bool visible, MusicalPosition start, MusicalPosition end})
        >{};
    for (final entry in entries) {
      final shape = _shapeKey(entry.group, entry.up);
      final owner = ownerByShape[shape] ?? siblingOwner[shape] ?? shape;
      final position = resolved[owner]!;
      result[entry.group] = position;
    }
    return result;
  }
}
