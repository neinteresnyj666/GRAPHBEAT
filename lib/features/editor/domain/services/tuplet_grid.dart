import '../entities/grid_subdivision.dart';
import '../entities/instrument.dart';
import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/notation_settings.dart';

/// Shared, exact local entry grid. Painting, hit testing and edits use the same
/// points. A global Grid/Mode change cannot change a saved tuplet region.
abstract final class TupletGrid {
  static Iterable<TupletHint> groups(Measure bar) => [
    ...bar.notation.inputGrids,
    ...bar.notation.tuplets.where((g) => g.localGrid),
  ];
  static TupletHint? groupAt(
    Measure bar,
    String instrument,
    MusicalPosition p,
  ) => groups(bar)
      .where(
        (g) =>
            g.localGrid &&
            g.contains(p) &&
            (g.instruments.isEmpty || g.instruments.contains(instrument)),
      )
      .firstOrNull;

  static bool appliesToRow(TupletHint g, String row, Iterable<String> rows) =>
      g.instruments.isEmpty ||
      g.instruments.contains(row) ||
      (!rows.any(
            (id) => id != row && DrumKit.familyId(id) == DrumKit.familyId(row),
          ) &&
          g.instruments.any(
            (id) => DrumKit.familyId(id) == DrumKit.familyId(row),
          ));

  static MusicalPosition snapIn(TupletHint g, MusicalPosition p) {
    final ratio = (p - g.start).approximateTicks / g.step.approximateTicks;
    final index = ratio.round().clamp(0, g.actualCount * g.subdivision - 1);
    return g.start + g.step * index;
  }

  static MusicalPosition snap(
    Measure bar,
    String instrument,
    MusicalPosition p,
    GridSubdivision grid,
  ) {
    final g = groupAt(bar, instrument, p);
    if (g != null) return snapIn(g, p);
    final step = grid.tickStep;
    var tick = (p.approximateTicks / step).round() * step;
    tick = tick.clamp(0, ((bar.lengthTicks - 1) ~/ step) * step);
    var result = MusicalPosition.fromTicks(tick);
    // A point outside a group must not be rounded into its private grid.
    final entered = groupAt(bar, instrument, result);
    if (entered != null) result = snapIn(entered, result);
    return result;
  }

  static List<MusicalPosition> points(
    Measure bar,
    String row,
    Iterable<String> rows,
    GridSubdivision grid,
  ) {
    final groups = TupletGrid.groups(bar)
        .where((g) => g.localGrid && appliesToRow(g, row, rows))
        .toList();
    final result = <MusicalPosition>{
      for (var tick = 0; tick < bar.lengthTicks; tick += grid.tickStep)
        if (!groups.any((g) => g.contains(MusicalPosition.fromTicks(tick))))
          MusicalPosition.fromTicks(tick),
      for (final g in groups)
        for (var i = 0; i < g.actualCount * g.subdivision; i++)
          g.start + g.step * i,
    }.toList()..sort();
    return result;
  }
}
