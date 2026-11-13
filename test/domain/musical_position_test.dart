import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';

void main() {
  test('normalizes signed fractions and round-trips through JSON', () {
    final MusicalPosition value = MusicalPosition(12, -18);
    expect(value.numerator, -2);
    expect(value.denominator, 3);
    expect(MusicalPosition.fromJson(value.toJson()), value);
  });

  test('exact arithmetic compares and reduces without floating point', () {
    final MusicalPosition third = MusicalPosition(720, 3);
    final MusicalPosition quarter = MusicalPosition(240, 1);
    expect(third, quarter);
    expect(third + MusicalPosition(320, 3), MusicalPosition(1040, 3));
    expect(third - quarter, MusicalPosition.fromTicks(0));
    expect(third * 7, MusicalPosition(1680, 1));
    expect(MusicalPosition(10, 3).dividedBy(5), MusicalPosition(2, 3));
  });

  test('legacy integer conversion refuses lossy fractional positions', () {
    expect(MusicalPosition.fromTicks(240).wholeTicks, 240);
    expect(() => MusicalPosition(960, 7).wholeTicks, throwsStateError);
  });

  test('validates malformed denominator and zero division', () {
    expect(
      () => MusicalPosition.fromJson(<String, int>{
        'numerator': 1,
        'denominator': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => MusicalPosition.fromJson(<String, int>{
        'numerator': 9007199254740992,
        'denominator': 1,
      }),
      throwsFormatException,
    );
    expect(() => MusicalPosition(1, 3).dividedBy(0), throwsArgumentError);
    expect(() => MusicalPosition(1, 0), throwsArgumentError);
    expect(() => MusicalPosition(9007199254740992, 1), throwsRangeError);
    expect(() => MusicalPosition(1, 9007199254740992), throwsRangeError);
  });
}
