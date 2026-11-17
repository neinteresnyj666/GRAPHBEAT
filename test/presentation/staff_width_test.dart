import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';

DrumPattern patternWith(TimeSignature meter, List<DrumNote> notes) {
  final DateTime now = DateTime.utc(2026);
  return DrumPattern(
    id: 'width-test',
    name: 'Width test',
    tempo: 100,
    measures: [Measure(id: 'm', timeSignature: meter, notes: notes)],
    createdAt: now,
    modifiedAt: now,
  );
}

StaffPainter painterFor(DrumPattern pattern, GridSubdivision grid) =>
    StaffPainter(
      pattern: pattern,
      palette: StudioPalette.dark,
      voicing: StaffVoicing.linear,
    );

void main() {
  test('one short note at a bar end does not stretch the measure', () {
    for (final TimeSignature meter in TimeSignature.presets) {
      final DrumPattern empty = patternWith(meter, const []);
      final double baseWidth = painterFor(
        empty,
        GridSubdivision.sixteenth,
      ).barWidth(0);
      final DrumNote finalThirtySecond = DrumNote(
        id: 'last-32nd',
        instrumentId: 'kick',
        tick: meter.measureTicks - 120,
        durationTicks: 120,
      );

      for (final GridSubdivision grid in GridSubdivision.values) {
        final double width = painterFor(
          patternWith(meter, [finalThirtySecond]),
          grid,
        ).barWidth(0);
        expect(width, baseWidth, reason: '${meter.label}, ${grid.label}');
      }
    }
  });

  test('width expands for genuinely dense consecutive attacks', () {
    final DrumPattern singleAttack = patternWith(TimeSignature.fourFour, [
      const DrumNote(
        id: 'one',
        instrumentId: 'kick',
        tick: 3600,
        durationTicks: 120,
      ),
    ]);
    final DrumPattern denseAttacks = patternWith(TimeSignature.fourFour, [
      const DrumNote(
        id: 'one',
        instrumentId: 'kick',
        tick: 3600,
        durationTicks: 120,
      ),
      const DrumNote(
        id: 'two',
        instrumentId: 'snare',
        tick: 3720,
        durationTicks: 120,
      ),
    ]);
    final double singleWidth = painterFor(
      singleAttack,
      GridSubdivision.thirtySecond,
    ).barWidth(0);
    final double denseWidth = painterFor(
      denseAttacks,
      GridSubdivision.thirtySecond,
    ).barWidth(0);

    expect(denseWidth, greaterThan(singleWidth));
    expect(denseWidth, lessThan(singleWidth * 1.1));
  });
  test(
    'input-grid changes neither repaint notation nor change score geometry',
    () {
      final original = patternWith(TimeSignature.fourFour, [
        const DrumNote(
          id: 'n',
          instrumentId: 'snare',
          tick: 320,
          durationTicks: 40,
        ),
      ]);
      final before = painterFor(original, GridSubdivision.sixteenth);
      for (final grid in GridSubdivision.values) {
        final after = painterFor(original.copyWith(grid: grid), grid);
        expect(after.shouldRepaint(before), isFalse);
        expect(after.barWidth(0), before.barWidth(0));
        expect(after.xForTimelineTick(320), before.xForTimelineTick(320));
      }
    },
  );
}
