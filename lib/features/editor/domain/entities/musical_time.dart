/// Musical time is stored in integer ticks, never in pixels.
///
/// A 960 PPQ grid was chosen because it divides cleanly by 2, 3, 4, 5, 6, 8,
/// 10, 12 and 16 while remaining small enough to keep arithmetic cheap.
abstract final class MusicalTime {
  /// Pulses per quarter note. This is the application's internal resolution.
  static const int ppq = 960;

  static const int ticksPerWholeNote = ppq * 4;
  static const int ticksPerHalfNote = ppq * 2;
  static const int ticksPerQuarterNote = ppq;
  static const int ticksPerEighthNote = ppq ~/ 2;
  static const int ticksPerSixteenthNote = ppq ~/ 4;
  static const int ticksPerThirtySecondNote = ppq ~/ 8;

  static const int minTempo = 30;
  static const int maxTempo = 300;
  static const int defaultTempo = 90;

  static int clampTempo(int bpm) => bpm.clamp(minTempo, maxTempo);
}
