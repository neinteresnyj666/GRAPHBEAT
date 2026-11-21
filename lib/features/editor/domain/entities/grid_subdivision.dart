import 'musical_time.dart';
import 'time_signature.dart';

/// Input grid used by the notation editor.
///
/// Subdivisions are expressed per quarter note, which makes triplet snapping
/// exact: one triplet eighth is 960 / 3 = 320 ticks. The tick grid is chosen so
/// every supported subdivision is an integer.
enum GridSubdivision {
  quarter(label: '1/4', divisionsPerQuarter: 1),
  quarterTriplet(
    label: '1/4T',
    divisionsPerQuarter: 1,
    tickStepOverride: 640,
    isTriplet: true,
  ),
  eighth(label: '1/8', divisionsPerQuarter: 2),
  eighthTriplet(label: '1/8T', divisionsPerQuarter: 3, isTriplet: true),
  sixteenth(label: '1/16', divisionsPerQuarter: 4),
  sixteenthTriplet(label: '1/16T', divisionsPerQuarter: 6, isTriplet: true),
  thirtySecond(label: '1/32', divisionsPerQuarter: 8),
  thirtySecondTriplet(label: '1/32T', divisionsPerQuarter: 12, isTriplet: true),
  sixtyFourth(label: '1/64', divisionsPerQuarter: 16),
  sixtyFourthTriplet(label: '1/64T', divisionsPerQuarter: 24, isTriplet: true),
  quarterDotted(label: '1/4D', divisionsPerQuarter: 1, isDotted: true),
  eighthDotted(label: '1/8D', divisionsPerQuarter: 2, isDotted: true),
  sixteenthDotted(label: '1/16D', divisionsPerQuarter: 4, isDotted: true),
  thirtySecondDotted(label: '1/32D', divisionsPerQuarter: 8, isDotted: true),
  sixtyFourthDotted(label: '1/64D', divisionsPerQuarter: 16, isDotted: true);

  const GridSubdivision({
    required this.label,
    required this.divisionsPerQuarter,
    this.tickStepOverride,
    this.isTriplet = false,
    this.isDotted = false,
  });

  final String label;
  final int divisionsPerQuarter;
  final int? tickStepOverride;
  final bool isTriplet;
  final bool isDotted;

  GridMode get mode => isTriplet
      ? GridMode.triplet
      : isDotted
      ? GridMode.dotted
      : GridMode.straight;

  int get tickStep {
    if (isDotted) return straightEquivalent.tickStep ~/ 2;
    if (tickStepOverride case final int override) return override;
    assert(
      MusicalTime.ticksPerQuarterNote % divisionsPerQuarter == 0,
      'The PPQ must be divisible by the selected grid.',
    );
    return MusicalTime.ticksPerQuarterNote ~/ divisionsPerQuarter;
  }

  List<int> points(int measureTicks) {
    if (!isDotted) {
      return <int>[
        for (var tick = 0; tick < measureTicks; tick += tickStep) tick,
      ];
    }
    final int baseStep = straightEquivalent.tickStep;
    final int longStep = (baseStep * 3) ~/ 2;
    final int shortStep = baseStep ~/ 2;
    final List<int> result = <int>[];
    var tick = 0;
    var long = true;
    while (tick < measureTicks) {
      result.add(tick);
      tick += long ? longStep : shortStep;
      long = !long;
    }
    return result;
  }

  int snapTick(int tick, int measureTicks) {
    final List<int> candidates = points(measureTicks);
    if (candidates.isEmpty) return 0;
    final int bounded = tick.clamp(0, measureTicks - 1);
    var low = 0;
    var high = candidates.length - 1;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      if (candidates[middle] < bounded) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low == 0) return candidates.first;
    if (bounded >= candidates.last) return candidates.last;
    final int previous = candidates[low - 1];
    final int current = candidates[low];
    return bounded - previous <= current - bounded ? previous : current;
  }

  int stepCount(TimeSignature timeSignature) =>
      points(timeSignature.measureTicks).length;

  GridSubdivision get straightEquivalent => switch (this) {
    quarter || quarterTriplet || quarterDotted => quarter,
    eighth || eighthTriplet || eighthDotted => eighth,
    sixteenth || sixteenthTriplet || sixteenthDotted => sixteenth,
    thirtySecond || thirtySecondTriplet || thirtySecondDotted => thirtySecond,
    sixtyFourth || sixtyFourthTriplet || sixtyFourthDotted => sixtyFourth,
  };

  GridSubdivision get tripletEquivalent => switch (this) {
    quarter || quarterTriplet || quarterDotted => quarterTriplet,
    eighth || eighthTriplet || eighthDotted => eighthTriplet,
    sixteenth || sixteenthTriplet || sixteenthDotted => sixteenthTriplet,
    thirtySecond ||
    thirtySecondTriplet ||
    thirtySecondDotted => thirtySecondTriplet,
    sixtyFourth ||
    sixtyFourthTriplet ||
    sixtyFourthDotted => sixtyFourthTriplet,
  };

  GridSubdivision get dottedEquivalent => switch (this) {
    quarter || quarterTriplet || quarterDotted => quarterDotted,
    eighth || eighthTriplet || eighthDotted => eighthDotted,
    sixteenth || sixteenthTriplet || sixteenthDotted => sixteenthDotted,
    thirtySecond ||
    thirtySecondTriplet ||
    thirtySecondDotted => thirtySecondDotted,
    sixtyFourth || sixtyFourthTriplet || sixtyFourthDotted => sixtyFourthDotted,
  };

  GridSubdivision withMode(GridMode mode) => switch (mode) {
    GridMode.straight => straightEquivalent,
    GridMode.triplet => tripletEquivalent,
    GridMode.dotted => dottedEquivalent,
  };

  @override
  String toString() => label;
}

enum GridMode { straight, triplet, dotted }
