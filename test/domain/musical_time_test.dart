import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/rhythm_calculator.dart';

void main() {
  group('TimeSignature', () {
    test('derives bar length from the denominator', () {
      expect(TimeSignature.fourFour.measureTicks, 3840);
      expect(TimeSignature.threeFour.measureTicks, 2880);
      expect(TimeSignature.sixEight.measureTicks, 2880);
      expect(TimeSignature.sevenEight.measureTicks, 3360);
    });

    test('uses felt pulses for simple and compound meters', () {
      expect(TimeSignature.fourFour.pulseCount, 4);
      expect(TimeSignature.fourFour.pulseTicks, 960);

      expect(TimeSignature.sixEight.isCompound, isTrue);
      expect(TimeSignature.sixEight.pulseCount, 2);
      expect(TimeSignature.sixEight.pulseTicks, 1440);

      expect(TimeSignature.sevenEight.isCompound, isFalse);
      expect(TimeSignature.sevenEight.pulseCount, 7);
      expect(TimeSignature.sevenEight.pulseTicks, 480);
    });
  });

  group('GridSubdivision', () {
    test('maps every subdivision onto whole ticks', () {
      expect(GridSubdivision.eighth.tickStep, 480);
      expect(GridSubdivision.eighthTriplet.tickStep, 320);
      expect(GridSubdivision.sixteenth.tickStep, 240);
      expect(GridSubdivision.sixteenthTriplet.tickStep, 160);
      expect(GridSubdivision.thirtySecond.tickStep, 120);
      expect(GridSubdivision.thirtySecondTriplet.tickStep, 80);
    });

    test('fits the grid inside the selected measure', () {
      expect(GridSubdivision.sixteenth.stepCount(TimeSignature.fourFour), 16);
      expect(GridSubdivision.sixteenth.stepCount(TimeSignature.sixEight), 12);
      expect(
        GridSubdivision.eighthTriplet.stepCount(TimeSignature.threeFour),
        9,
      );
    });
  });

  group('RhythmCalculator', () {
    test('snaps to the nearest cell and never lands on the barline', () {
      expect(
        RhythmCalculator.snapTick(
          tick: 250,
          grid: GridSubdivision.sixteenth,
          timeSignature: TimeSignature.fourFour,
        ),
        240,
      );
      expect(
        RhythmCalculator.snapTick(
          tick: 361,
          grid: GridSubdivision.sixteenth,
          timeSignature: TimeSignature.fourFour,
        ),
        480,
      );
      expect(
        RhythmCalculator.snapTick(
          tick: 3840,
          grid: GridSubdivision.sixteenth,
          timeSignature: TimeSignature.fourFour,
        ),
        3600,
      );
      expect(
        RhythmCalculator.snapTick(
          tick: -12,
          grid: GridSubdivision.sixteenth,
          timeSignature: TimeSignature.fourFour,
        ),
        0,
      );
    });

    test('describes ticks relative to the felt pulse', () {
      expect(
        RhythmCalculator.describeTick(
          tick: 0,
          timeSignature: TimeSignature.fourFour,
          grid: GridSubdivision.sixteenth,
        ),
        'Beat 1',
      );
      expect(
        RhythmCalculator.describeTick(
          tick: 720,
          timeSignature: TimeSignature.fourFour,
          grid: GridSubdivision.sixteenth,
        ),
        'Beat 1.3',
      );
      expect(
        RhythmCalculator.describeTick(
          tick: 1440,
          timeSignature: TimeSignature.sixEight,
          grid: GridSubdivision.sixteenth,
        ),
        'Beat 2',
      );
    });

    test('emits readable subdivision labels only when space permits', () {
      expect(
        RhythmCalculator.subdivisionLabels(
          timeSignature: TimeSignature.fourFour,
          grid: GridSubdivision.sixteenth,
          pixelsPerCell: 12,
        ),
        isEmpty,
      );
      final labels = RhythmCalculator.subdivisionLabels(
        timeSignature: TimeSignature.fourFour,
        grid: GridSubdivision.sixteenth,
        pixelsPerCell: 28,
      );
      expect(labels.take(4).map((label) => label.text), <String>[
        '1',
        'e',
        '&',
        'a',
      ]);
      expect(
        labels.where((label) => label.isPulse).map((label) => label.text),
        ['1', '2', '3', '4'],
      );
      expect(labels.first.isPulse, isTrue);
    });
  });
}
