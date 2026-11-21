import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_ornament_layout.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';

void main() {
  test(
    'lower drag strokes point down; upper drags and ordinary flams stay up',
    () {
      GraceGroup group(String instrument, GraceGroupKind kind) => GraceGroup(
        kind: kind,
        hits: [
          for (var i = 1; i <= kind.strokeCount; i++)
            GraceHit(
              id: '$i',
              instrumentId: instrument,
              delayTicksBefore: 80 * i,
            ),
        ],
      );
      for (final instrument in ['kick', 'low-tom', 'pedal-hi-hat']) {
        expect(
          StaffOrnamentLayout.graceStemsUp(
            group(instrument, GraceGroupKind.drag),
          ),
          isFalse,
        );
        expect(
          StaffOrnamentLayout.graceStemsUp(
            group(instrument, GraceGroupKind.flam),
          ),
          isTrue,
        );
      }
      for (final instrument in ['hi-hat', 'snare', 'high-tom']) {
        expect(
          StaffOrnamentLayout.graceStemsUp(
            group(instrument, GraceGroupKind.drag),
          ),
          isTrue,
        );
      }
    },
  );

  test('rolls clear every rhythmic beam and retain solid parallel strokes', () {
    for (final up in [true, false]) {
      for (var beams = 0; beams <= 4; beams++) {
        for (var count = 1; count <= 3; count++) {
          final strokes = StaffOrnamentLayout.rollStrokes(
            stemX: 100,
            stemEnd: 50,
            stemsUp: up,
            beamCount: beams,
            strokeCount: count,
          );
          expect(strokes, hasLength(count));
          final lastBeam =
              (beams > 0 ? beams - 1 : 0) * StaffGlyphs.beamSeparation;
          for (final stroke in strokes) {
            final distances = stroke.map((p) => (p.dy - 50) * (up ? 1 : -1));
            expect(
              distances.every(
                (d) => d >= lastBeam + StaffGlyphs.beamThickness / 2 + 4,
              ),
              isTrue,
            );
            expect(stroke[1].dx - stroke[0].dx, 10);
            expect(stroke[2].dy - stroke[1].dy, 3);
            expect(stroke[1].dy, lessThan(stroke[0].dy));
          }
        }
      }
    }
  });
}
