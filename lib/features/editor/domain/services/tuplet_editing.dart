import '../entities/note_duration.dart';
import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/note.dart';
import '../entities/notation_settings.dart';
import 'pattern_editing.dart';
import 'tuplet_grid.dart';

/// Atomic musical transformations. Coordinates and the global editing grid are
/// deliberately absent; callers supply an exact selected time range if present.
abstract final class TupletEditing {
  static const bases = [3840, 1920, 960, 480, 240, 120, 60];
  static Measure apply(
    Measure bar, {
    required int actual,
    required int normal,
    required Set<String> selectedIds,
    required List<String> instruments,
    MusicalPosition? start,
    MusicalPosition? end,
  }) {
    if (actual < 2 || actual > 32 || normal < 1 || normal > 32) {
      throw ArgumentError(
        'Use 2–32 parts in the time of 1–32 ordinary values.',
      );
    }
    final chosen = bar.notes
        .where(
          (n) =>
              selectedIds.contains(n.id) &&
              (instruments.isEmpty || instruments.contains(n.instrumentId)) &&
              (start == null ||
                  end == null ||
                  (n.musicalPosition.compareTo(start) >= 0 &&
                      n.musicalPosition.compareTo(end) < 0)),
        )
        .toList();
    final positions = chosen.map((n) => n.musicalPosition).toSet().toList()
      ..sort();
    final area = start != null && end != null;
    if (!area && positions.isEmpty) {
      throw ArgumentError('Select notes or a time area first.');
    }
    if (!area && positions.length < 2) {
      throw ArgumentError('Select two or more attacks, or a time area.');
    }
    final hints = <TupletHint>[];
    final updates = <String, DrumNote>{};
    final existing = !area && positions.isNotEmpty
        ? bar.notation.tuplets
              .where(
                (g) =>
                    g.localGrid &&
                    g.contains(positions.first) &&
                    positions.every(g.contains) &&
                    g.instruments.any(instruments.contains),
              )
              .firstOrNull
        : null;
    if (existing != null) {
      start = existing.start;
      end = existing.end;
    }
    final fixed = start != null && end != null;
    final size = fixed
        ? positions.length
        : (positions.length < actual ? positions.length : actual);
    if (!fixed && positions.length > actual && positions.length % actual != 0) {
      throw ArgumentError(
        'Select complete groups, or fewer attacks for a group with rests.',
      );
    }
    final iterations = fixed ? 1 : (positions.length / size).ceil();
    for (var groupIndex = 0; groupIndex < iterations; groupIndex++) {
      final offset = groupIndex * size;
      final groupPositions = fixed
          ? positions
          : positions.sublist(offset, offset + size);
      final from = fixed ? start : groupPositions.first;
      final MusicalPosition base;
      if (fixed) {
        base = (end - from).dividedBy(normal);
      } else if (groupPositions.length > 1) {
        base = groupPositions[1] - groupPositions[0];
      } else {
        base = chosen.single.musicalDuration;
      }
      if (!base.isWholeTick || !bases.contains(base.wholeTicks)) {
        throw ArgumentError(
          'Choose a range equal to $normal ordinary note values (whole through 64th).',
        );
      }
      if (!fixed &&
          groupPositions.asMap().entries.any(
            (e) => e.value != from + base * e.key,
          )) {
        throw ArgumentError(
          'Choose equally spaced attacks, or use a time area to snap an uneven rhythm.',
        );
      }
      final hint = TupletHint(
        start: from,
        baseDuration: base.wholeTicks,
        actualCount: actual,
        normalCount: normal,
        instruments: instruments,
        localGrid: true,
        independent: true,
        memberIds: area
            ? const []
            : [
                for (final note in chosen)
                  if (groupPositions.contains(note.musicalPosition)) note.id,
              ],
      );
      if (hint.end.compareTo(MusicalPosition.fromTicks(bar.lengthTicks)) > 0 ||
          hint.step.approximateTicks < 1) {
        throw ArgumentError('The group must fit inside the measure.');
      }
      for (final n in chosen.where(
        (n) => groupPositions.contains(n.musicalPosition),
      )) {
        final p = fixed
            ? TupletGrid.snapIn(hint, n.musicalPosition)
            : from + hint.unit * groupPositions.indexOf(n.musicalPosition);
        final length = hint.unit;
        if (n.roll != null || n.tieToNext || n.graceGroup?.pair != null) {
          throw ArgumentError(
            'Remove measured rolls, ties or paired grace groups before moving these attacks.',
          );
        }
        updates[n.id] = n.copyWith(
          tick: p.approximateTicks.round(),
          exactPosition: p,
          durationTicks: length.approximateTicks.round(),
          exactDuration: length,
          durationIsExplicit: true,
        );
      }
      for (final old in bar.notation.tuplets) {
        if (old.start.compareTo(hint.end) >= 0 ||
            old.end.compareTo(from) <= 0 ||
            (old.instruments.isNotEmpty &&
                !old.instruments.any(instruments.contains))) {
          continue;
        }
        if (old.instruments.isEmpty &&
            bar.notes.any(
              (n) =>
                  old.contains(n.musicalPosition) &&
                  !instruments.contains(n.instrumentId),
            )) {
          throw ArgumentError(
            'This existing group also contains unselected instruments.',
          );
        }
        if (old.start != from ||
            old.end != hint.end ||
            old.instruments.any((id) => !instruments.contains(id))) {
          throw ArgumentError(
            'Groups on the same instruments cannot overlap or nest.',
          );
        }
      }
      // Unselected material must remain musically compatible, not be silently
      // quantized or hidden behind a newly forced tuplet interpretation.
      for (final n in bar.notes.where(
        (n) =>
            !selectedIds.contains(n.id) &&
            instruments.contains(n.instrumentId) &&
            hint.contains(n.musicalPosition),
      )) {
        final written = (n.musicalDuration * actual).dividedBy(normal);
        if (!written.isWholeTick ||
            !NoteDuration.isSupported(written.wholeTicks)) {
          throw ArgumentError(
            'An unselected note duration does not fit this tuplet.',
          );
        }
        if (TupletGrid.snapIn(hint, n.musicalPosition) != n.musicalPosition) {
          throw ArgumentError(
            'An unselected note does not fit this local grid.',
          );
        }
      }
      if (!fixed &&
          groupPositions.length < actual &&
          bar.notes.any(
            (n) =>
                !selectedIds.contains(n.id) &&
                instruments.contains(n.instrumentId) &&
                n.musicalPosition.compareTo(hint.end) < 0 &&
                n.musicalEnd.compareTo(
                      from + hint.unit * groupPositions.length,
                    ) >
                    0,
          )) {
        throw ArgumentError(
          'The remaining tuplet rests would overlap an unselected note.',
        );
      }
      hints.add(hint);
    }
    final notes = [for (final n in bar.notes) updates[n.id] ?? n];
    final occupied = <String>{};
    for (final n in notes) {
      if (!occupied.add('${n.instrumentId}:${n.musicalPosition}')) {
        throw ArgumentError(
          'Two notes would occupy the same local grid point.',
        );
      }
      if (updates.containsKey(n.id) &&
          notes.any(
            (other) =>
                other.id != n.id &&
                other.instrumentId == n.instrumentId &&
                !updates.containsKey(other.id) &&
                (other.durationIsExplicit || other.roll != null) &&
                other.musicalPosition.compareTo(n.musicalEnd) < 0 &&
                other.musicalEnd.compareTo(n.musicalPosition) > 0,
          )) {
        throw ArgumentError('The group would overlap an unselected note.');
      }
    }
    return bar.copyWith(
      notes: notes,
      rests: PatternEditing.restsAfterNotes(bar.rests, updates.values),
      notation: bar.notation.copyWith(
        tuplets: [
          for (final old in bar.notation.tuplets)
            if (!hints.any(
              (h) =>
                  h.start == old.start &&
                  h.end == old.end &&
                  (old.instruments.isEmpty ||
                      old.instruments.any(instruments.contains)),
            ))
              old,
          ...hints,
        ],
      ),
    );
  }
}
