import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/projects/data/practice_assignment.dart';

void main() {
  test('assignment round-trips the complete project and measure range', () {
    final pattern = createInitialPattern(now: DateTime.utc(2026, 11, 12));
    final assignment = PracticeAssignment(
      title: 'Verse groove',
      instructions: 'Keep the hi-hat even.',
      pattern: pattern,
      firstMeasure: 1,
      lastMeasure: 2,
      createdAt: DateTime.utc(2026, 11, 12),
      dueAt: DateTime.utc(2026, 11, 20),
    );

    final restored = PracticeAssignment.decode(assignment.encode());
    expect(restored.title, 'Verse groove');
    expect(restored.instructions, 'Keep the hi-hat even.');
    expect(restored.firstMeasure, 1);
    expect(restored.lastMeasure, 2);
    expect(restored.dueAt, DateTime.utc(2026, 11, 20));
    expect(restored.pattern.measureCount, pattern.measureCount);
    expect(restored.pattern.totalNotes, pattern.totalNotes);
    expect(
      restored.pattern.measures.map((measure) => measure.timeSignature),
      pattern.measures.map((measure) => measure.timeSignature),
    );
    expect(restored.pattern.tempo, pattern.tempo);
    expect(restored.pattern.grid, pattern.grid);
  });

  test('rejects a range outside the bundled project', () {
    final pattern = createInitialPattern();
    final assignment = PracticeAssignment(
      title: 'Invalid range',
      instructions: '',
      pattern: pattern,
      firstMeasure: 1,
      lastMeasure: pattern.measureCount + 1,
      createdAt: DateTime.utc(2026, 11, 12),
    );
    expect(
      () => PracticeAssignment.decode(assignment.encode()),
      throwsFormatException,
    );
  });
}
