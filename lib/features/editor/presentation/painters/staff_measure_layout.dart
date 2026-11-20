import 'dart:math' as math;

import '../../domain/entities/measure.dart';

/// Shared engraving geometry. Grace spacing is visual space, never an audio
/// delay projected onto the staff. Screen, export and hit-testing use this map.
final class StaffMeasureLayout {
  StaffMeasureLayout(this.measure, this.width);
  final Measure measure;
  final double width;
  static const double standardStartInset = 42;
  static const double trailingInset = 18;
  static const double graceLead = 22;
  static const double dragGraceLead = 16;
  static const double graceSeparation = 14;

  /// Leave room for the meter, a clear gap, and up to 9 units of chord-head
  /// displacement. Later grace groups reserve space only if they reach this
  /// opening area; the rest of the bar keeps its normal mapping.
  late final double leadingPadding = () {
    var needed = 0.0;
    for (final note in measure.notes) {
      final count = note.graceGroup?.hits.length ?? 0;
      if (count == 0) continue;
      final fraction =
          note.musicalPosition.approximateTicks / measure.lengthTicks;
      final required =
          51 +
          graceSeparation * (count - 1) -
          fraction * (width - standardStartInset - trailingInset);
      if (required > 0) needed = math.max(needed, required / (1 - fraction));
    }
    return needed;
  }();
  double get startInset => standardStartInset + leadingPadding;
  double get usable => math.max(1, width - startInset - trailingInset);
  double x(num tick) => startInset + tick / measure.lengthTicks * usable;
  static double graceX(
    double principalX,
    int index, {
    double lead = graceLead,
  }) => principalX - lead - index * graceSeparation;
}
