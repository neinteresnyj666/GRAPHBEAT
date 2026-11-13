import '../entities/grid_subdivision.dart';
import '../entities/time_signature.dart';

/// Pure musical calculations shared by editing, painting, and future audio.
abstract final class RhythmCalculator {
  /// Rounds [tick] to the nearest grid line, then clamps it to a valid onset.
  ///
  /// The final onset is the last grid multiple strictly before the barline.
  /// A partial final cell is allowed when a triplet grid does not divide a bar.
  static int snapTick({
    required int tick,
    required GridSubdivision grid,
    required TimeSignature timeSignature,
  }) {
    final int step = grid.tickStep;
    final int measureTicks = timeSignature.measureTicks;
    final int maxOnset = ((measureTicks - 1) ~/ step) * step;
    final int nonNegative = tick < 0 ? 0 : tick;
    final int snapped = ((nonNegative + step ~/ 2) ~/ step) * step;
    return snapped > maxOnset ? maxOnset : snapped;
  }

  static int stepIndexForTick({
    required int tick,
    required GridSubdivision grid,
    required int measureTicks,
  }) {
    final int index = tick ~/ grid.tickStep;
    final int last = (measureTicks - 1) ~/ grid.tickStep;
    return index.clamp(0, last);
  }

  static int tickForStepIndex({
    required int index,
    required GridSubdivision grid,
    required int measureTicks,
  }) {
    final int step = grid.tickStep;
    final int last = (measureTicks - 1) ~/ step;
    return index.clamp(0, last) * step;
  }

  /// Start ticks of the felt pulses: quarter notes in 4/4, dotted quarters in
  /// 6/8, eighth notes in 7/8. These drive both accents and labels.
  static List<int> pulseStartTicks(TimeSignature timeSignature) {
    return <int>[
      for (
        var tick = 0;
        tick < timeSignature.measureTicks;
        tick += timeSignature.pulseTicks
      )
        tick,
    ];
  }

  /// True when [tick] falls exactly on a felt pulse.
  static bool isPulseStart(int tick, TimeSignature timeSignature) {
    return tick % timeSignature.pulseTicks == 0;
  }

  /// Number of grid cells in a measure for the current signature.
  static int cellCount(TimeSignature timeSignature, GridSubdivision grid) {
    return (timeSignature.measureTicks / grid.tickStep).ceil();
  }

  /// Format a grid-cell position as readable musical time, used in the
  /// selection inspector and accessible labels.
  static String describeTick({
    required int tick,
    required TimeSignature timeSignature,
    required GridSubdivision grid,
  }) {
    final int pulseTicks = timeSignature.pulseTicks;
    final int pulse = tick ~/ pulseTicks;
    final int withinPulse = tick % pulseTicks;
    final int subdivisionsPerPulse = pulseTicks ~/ grid.tickStep;
    if (withinPulse == 0) return 'Beat ${pulse + 1}';
    if (subdivisionsPerPulse <= 0) return 'Tick $tick';
    final int subdivision = withinPulse ~/ grid.tickStep;
    return 'Beat ${pulse + 1}.$subdivision';
  }

  /// Subdivision labels shown above the grid, e.g. 1 e & a.
  ///
  /// Labels are only emitted while there is enough horizontal room for them;
  /// the caller decides the minimum pixel width. This keeps dense grids
  /// readable rather than filling them with overlapping text.
  static List<SubdivisionLabel> subdivisionLabels({
    required TimeSignature timeSignature,
    required GridSubdivision grid,
    required double pixelsPerCell,
  }) {
    if (pixelsPerCell < 18) return const <SubdivisionLabel>[];
    final int step = grid.tickStep;
    final int pulseTicks = timeSignature.pulseTicks;
    final int cellsPerPulse = pulseTicks ~/ step;
    if (cellsPerPulse <= 0) return const <SubdivisionLabel>[];

    final List<SubdivisionLabel> labels = <SubdivisionLabel>[];
    final List<int> pulses = pulseStartTicks(timeSignature);
    for (var pulseIndex = 0; pulseIndex < pulses.length; pulseIndex++) {
      final int pulseStart = pulses[pulseIndex];
      for (var cell = 0; cell < cellsPerPulse; cell++) {
        final int tick = pulseStart + cell * step;
        if (tick >= timeSignature.measureTicks) break;
        final String label;
        if (grid.isTriplet && cellsPerPulse == 3) {
          label = cell == 0
              ? '${pulseIndex + 1}'
              : (cell == 1 ? 'trip' : 'let');
        } else if (grid.isTriplet && cellsPerPulse == 6) {
          const List<String> triplet = <String>[
            '1',
            'trip',
            'let',
            '2',
            'trip',
            'let',
          ];
          label = triplet[cell % 6];
        } else {
          label = switch (cellsPerPulse) {
            1 => '${pulseIndex + 1}',
            2 => cell == 0 ? '${pulseIndex + 1}' : '&',
            3 => cell == 0 ? '${pulseIndex + 1}' : (cell == 1 ? '&' : 'a'),
            4 =>
              cell == 0
                  ? '${pulseIndex + 1}'
                  : const <String>['', 'e', '&', 'a'][cell],
            6 =>
              cell == 0
                  ? '${pulseIndex + 1}'
                  : (cell == 1 ? '&' : (cell == 2 ? 'a' : '')),
            8 => cell == 0 ? '${pulseIndex + 1}' : '',
            _ => cell == 0 ? '${pulseIndex + 1}' : '',
          };
        }
        if (label.isNotEmpty) {
          labels.add(
            SubdivisionLabel(tick: tick, text: label, isPulse: cell == 0),
          );
        }
      }
    }
    return labels;
  }
}

final class SubdivisionLabel {
  const SubdivisionLabel({
    required this.tick,
    required this.text,
    required this.isPulse,
  });

  final int tick;
  final String text;
  final bool isPulse;
}
