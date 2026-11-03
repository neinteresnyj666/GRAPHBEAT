import 'musical_time.dart';
import 'time_signature.dart';

/// Input grid used by the notation editor.
///
/// Subdivisions are expressed per quarter note, which makes triplet snapping
/// exact: one triplet eighth is 960 / 3 = 320 ticks. The tick grid is chosen so
/// every supported subdivision is an integer.
enum GridSubdivision {
  eighth(label: '1/8', divisionsPerQuarter: 2),
  eighthTriplet(label: '1/8T', divisionsPerQuarter: 3, isTriplet: true),
  sixteenth(label: '1/16', divisionsPerQuarter: 4),
  sixteenthTriplet(label: '1/16T', divisionsPerQuarter: 6, isTriplet: true),
  thirtySecond(label: '1/32', divisionsPerQuarter: 8),
  thirtySecondTriplet(label: '1/32T', divisionsPerQuarter: 12, isTriplet: true);

  const GridSubdivision({
    required this.label,
    required this.divisionsPerQuarter,
    this.isTriplet = false,
  });

  final String label;
  final int divisionsPerQuarter;
  final bool isTriplet;

  int get tickStep {
    assert(
      MusicalTime.ticksPerQuarterNote % divisionsPerQuarter == 0,
      'The PPQ must be divisible by the selected grid.',
    );
    return MusicalTime.ticksPerQuarterNote ~/ divisionsPerQuarter;
  }

  int stepCount(TimeSignature timeSignature) =>
      (timeSignature.measureTicks / tickStep).ceil();

  @override
  String toString() => label;
}
