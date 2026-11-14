import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';

void main() {
  group('RollSpec stroke timing', () {
    test('double-stroke rolls divide the exact note duration evenly', () {
      const RollSpec roll = RollSpec(
        kind: RollKind.doubleStroke,
        strokeCount: 3,
      );

      final List<double> offsets = roll.strokeOffsets(MusicalPosition(1000, 3));
      expect(offsets, hasLength(3));
      expect(offsets[0], 0);
      expect(offsets[1], closeTo(1000 / 9, 1e-10));
      expect(offsets[2], closeTo(2000 / 9, 1e-10));
    });
  });
}
