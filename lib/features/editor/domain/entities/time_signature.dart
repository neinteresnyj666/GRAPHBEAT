import 'musical_time.dart';

/// A data-driven time signature.
///
/// Ticks are derived from the denominator, so the editor is never hard-coded
/// around 4/4. For example, a 6/8 measure is six eighth notes (2,880 ticks).
final class TimeSignature {
  const TimeSignature(this.numerator, this.denominator)
    : assert(numerator > 0, 'A time signature needs at least one beat.'),
      assert(denominator > 0, 'The denominator must be positive.'),
      assert(
        denominator == 1 ||
            denominator == 2 ||
            denominator == 4 ||
            denominator == 8 ||
            denominator == 16 ||
            denominator == 32,
        'The denominator must be a power of two.',
      );

  final int numerator;
  final int denominator;

  static const TimeSignature twoFour = TimeSignature(2, 4);
  static const TimeSignature threeFour = TimeSignature(3, 4);
  static const TimeSignature fourFour = TimeSignature(4, 4);
  static const TimeSignature fiveFour = TimeSignature(5, 4);
  static const TimeSignature sixEight = TimeSignature(6, 8);
  static const TimeSignature sevenEight = TimeSignature(7, 8);
  static const TimeSignature nineEight = TimeSignature(9, 8);
  static const TimeSignature twelveEight = TimeSignature(12, 8);

  /// Selectable signatures in the first release. The model accepts any valid
  /// power-of-two denominator, so this list can grow without migration.
  static const List<TimeSignature> presets = <TimeSignature>[
    twoFour,
    threeFour,
    fourFour,
    fiveFour,
    sixEight,
    sevenEight,
    nineEight,
    twelveEight,
  ];

  int get measureTicks =>
      numerator * (MusicalTime.ticksPerWholeNote ~/ denominator);

  int get denominatorUnitTicks => MusicalTime.ticksPerWholeNote ~/ denominator;

  /// Compound meters (6/8, 9/8, 12/8) are felt in groups of three eighths.
  bool get isCompound =>
      (denominator == 8 || denominator == 16) &&
      numerator > 3 &&
      numerator % 3 == 0;

  /// Number of felt pulses used for beat accents and counts.
  int get pulseCount => isCompound ? numerator ~/ 3 : numerator;

  int get pulseTicks =>
      isCompound ? denominatorUnitTicks * 3 : denominatorUnitTicks;

  String get label => '$numerator/$denominator';

  @override
  bool operator ==(Object other) =>
      other is TimeSignature &&
      other.numerator == numerator &&
      other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => label;
}
