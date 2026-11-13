/// An exact position measured in legacy PPQ ticks.
///
/// Existing events still use integer [MusicalTime.ppq] ticks. This value type
/// is the lossless bridge for grace-note timing and other exact event positions.
/// Convert to an integer only at an explicitly chosen compatibility boundary.
final class MusicalPosition implements Comparable<MusicalPosition> {
  factory MusicalPosition(int numerator, int denominator) {
    if (denominator == 0) {
      throw ArgumentError.value(denominator, 'denominator');
    }
    return _fromBigInts(BigInt.from(numerator), BigInt.from(denominator));
  }

  const MusicalPosition._(this.numerator, this.denominator);

  factory MusicalPosition.fromTicks(int ticks) => MusicalPosition(ticks, 1);

  factory MusicalPosition.fromJson(Object? value) {
    if (value is! Map ||
        value['numerator'] is! int ||
        value['denominator'] is! int) {
      throw const FormatException('Invalid exact musical position.');
    }
    final int denominator = value['denominator'] as int;
    if (denominator <= 0) {
      throw const FormatException('Invalid exact musical denominator.');
    }
    try {
      return MusicalPosition(value['numerator'] as int, denominator);
    } on RangeError {
      throw const FormatException('Exact musical position is out of range.');
    } on ArgumentError {
      throw const FormatException('Invalid exact musical position.');
    }
  }

  final int numerator;
  final int denominator;

  bool get isWholeTick => denominator == 1;

  /// Throws instead of silently rounding a position that legacy consumers
  /// cannot represent.
  int get wholeTicks {
    if (!isWholeTick) {
      throw StateError('Position is between integer PPQ ticks.');
    }
    return numerator;
  }

  double get approximateTicks => numerator / denominator;

  Map<String, int> toJson() => <String, int>{
    'numerator': numerator,
    'denominator': denominator,
  };

  MusicalPosition operator +(MusicalPosition other) => _fromBigInts(
    BigInt.from(numerator) * BigInt.from(other.denominator) +
        BigInt.from(other.numerator) * BigInt.from(denominator),
    BigInt.from(denominator) * BigInt.from(other.denominator),
  );

  MusicalPosition operator -(MusicalPosition other) => _fromBigInts(
    BigInt.from(numerator) * BigInt.from(other.denominator) -
        BigInt.from(other.numerator) * BigInt.from(denominator),
    BigInt.from(denominator) * BigInt.from(other.denominator),
  );

  MusicalPosition operator *(int factor) => _fromBigInts(
    BigInt.from(numerator) * BigInt.from(factor),
    BigInt.from(denominator),
  );

  MusicalPosition dividedBy(int divisor) {
    if (divisor == 0) throw ArgumentError.value(divisor, 'divisor');
    return _fromBigInts(
      BigInt.from(numerator),
      BigInt.from(denominator) * BigInt.from(divisor),
    );
  }

  @override
  int compareTo(MusicalPosition other) =>
      (BigInt.from(numerator) * BigInt.from(other.denominator)).compareTo(
        BigInt.from(other.numerator) * BigInt.from(denominator),
      );

  @override
  bool operator ==(Object other) =>
      other is MusicalPosition &&
      numerator == other.numerator &&
      denominator == other.denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() =>
      denominator == 1 ? '$numerator ticks' : '$numerator/$denominator ticks';

  static MusicalPosition _fromBigInts(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      throw ArgumentError.value(denominator, 'denominator');
    }
    final BigInt divisor = numerator.abs().gcd(denominator.abs());
    final BigInt reducedNumerator = numerator ~/ divisor;
    final BigInt reducedDenominator = denominator ~/ divisor;
    final bool negative = reducedDenominator.isNegative;
    return MusicalPosition._(
      _checkedInt(negative ? -reducedNumerator : reducedNumerator),
      _checkedInt(reducedDenominator.abs()),
    );
  }

  static int _checkedInt(BigInt value) {
    const int maxSafeWebInteger = 9007199254740991;
    if (value < BigInt.from(-maxSafeWebInteger) ||
        value > BigInt.from(maxSafeWebInteger)) {
      throw RangeError('Exact musical time exceeds the safe integer range.');
    }
    return value.toInt();
  }
}
