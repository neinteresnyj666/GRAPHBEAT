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

  /// Default engraving groups used to keep beams aligned with the meter.
  /// Additive meters use a stable house style until custom groupings are added:
  /// 5/8 = 3+2, 7/8 = 2+2+3 and 11/8 = 3+3+3+2.
  List<int> get beamGroupLengths {
    final int unit = denominatorUnitTicks;
    if (isCompound) {
      return List<int>.filled(numerator ~/ 3, unit * 3);
    }
    if (denominator == 8 && numerator == 5) {
      return <int>[unit * 3, unit * 2];
    }
    if (denominator == 8 && numerator == 7) {
      return <int>[unit * 2, unit * 2, unit * 3];
    }
    if (denominator == 8 && numerator == 8) {
      return <int>[unit * 3, unit * 3, unit * 2];
    }
    if (denominator == 8 && numerator == 11) {
      return <int>[unit * 3, unit * 3, unit * 3, unit * 2];
    }
    return List<int>.filled(numerator, unit);
  }

  int beamGroupIndexAt(int tick) {
    var groupStart = 0;
    final List<int> groups = beamGroupLengths;
    for (var index = 0; index < groups.length; index++) {
      final int groupEnd = groupStart + groups[index];
      if (tick < groupEnd || index == groups.length - 1) return index;
      groupStart = groupEnd;
    }
    return groups.length - 1;
  }

  bool isBeamGroupStart(int tick) {
    var groupStart = 0;
    for (final int length in beamGroupLengths) {
      if (tick == groupStart) return true;
      groupStart += length;
    }
    return false;
  }

  int beamGroupBoundariesCrossed(int start, int end) {
    var groupStart = 0;
    var crossed = 0;
    for (final int length in beamGroupLengths) {
      groupStart += length;
      if (groupStart > start && groupStart < end) crossed++;
    }
    return crossed;
  }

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
