import '../entities/musical_position.dart';
import '../entities/time_signature.dart';
import '../entities/notation_settings.dart';

/// Metric hierarchy: measure -> additive groups -> denominator beats.
final class NotationMeter {
  NotationMeter(this.signature, NotationSettings settings)
    : groups = List.unmodifiable(
        settings.beatGroups.isEmpty
            ? signature.beamGroupLengths
            : settings.beatGroups.map(
                (n) => n * signature.denominatorUnitTicks,
              ),
      );
  final TimeSignature signature;
  final List<int> groups;
  List<MusicalPosition> get boundaries {
    var tick = 0;
    return [
      MusicalPosition.fromTicks(0),
      for (final length in groups) MusicalPosition.fromTicks(tick += length),
    ];
  }

  int groupAt(MusicalPosition position) {
    final b = boundaries;
    for (var i = 1; i < b.length; i++) {
      if (position.compareTo(b[i]) < 0) return i - 1;
    }
    return groups.length - 1;
  }

  MusicalPosition nextBoundary(MusicalPosition position) =>
      boundaries.firstWhere(
        (p) => p.compareTo(position) > 0,
        orElse: () => MusicalPosition.fromTicks(signature.measureTicks),
      );
  bool isBoundary(MusicalPosition p) => boundaries.contains(p);
}
