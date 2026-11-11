/// A tempo-map segment starting at [startTick]. Its value remains active until
/// the next tempo segment; [endTick] tracks the segment's current chart extent.
final class TempoRegion {
  const TempoRegion({
    required this.startTick,
    required this.endTick,
    required this.bpm,
  }) : assert(startTick >= 0),
       assert(endTick > startTick),
       assert(bpm >= 30 && bpm <= 300);

  final int startTick;
  final int endTick;
  final int bpm;

  @override
  bool operator ==(Object other) =>
      other is TempoRegion &&
      other.startTick == startTick &&
      other.endTick == endTick &&
      other.bpm == bpm;

  @override
  int get hashCode => Object.hash(startTick, endTick, bpm);
}

/// A visible tempo change at an absolute tick.
final class TempoMark {
  const TempoMark({required this.tick, required this.bpm});

  final int tick;
  final int bpm;
}
