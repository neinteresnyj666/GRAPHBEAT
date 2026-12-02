import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/note.dart';
import '../entities/pattern.dart';
import '../entities/staff_voicing.dart';
import '../entities/triplet_feel.dart';
import 'staff_rhythm.dart';

final class ManualTie {
  const ManualTie(this.fromBar, this.from, this.toBar, this.to);
  final Measure fromBar, toBar;
  final DrumNote from, to;
}

/// Cached exact tie resolution and lightweight piecewise performance timing.
/// Both real-time Web Audio and offline export consume the same interpretation.
final class RhythmicPerformance {
  factory RhythmicPerformance(DrumPattern p) =>
      _cache[p] ??= RhythmicPerformance._(p);
  static final _cache = Expando<RhythmicPerformance>();
  RhythmicPerformance._(DrumPattern pattern) {
    var offset = 0;
    var feel = TripletFeel.none;
    final byInstrument =
        <String, List<({Measure bar, DrumNote note, MusicalPosition start})>>{};
    for (final bar in pattern.measures) {
      feel = bar.notation.tripletFeel ?? feel;
      final excluded = <({double start, double end})>[];
      if (feel != TripletFeel.none) {
        for (final voice in StaffRhythm.plan(
          bar,
          StaffVoicing.handsFeet,
        ).voices) {
          for (final group in voice.tuplets) {
            excluded.add((
              start: group.start.approximateTicks,
              end: group.end.approximateTicks,
            ));
          }
        }
      }
      bars.add((
        offset: offset,
        length: bar.lengthTicks,
        feel: feel,
        excluded: excluded,
      ));
      for (final note in bar.notes) {
        byInstrument.putIfAbsent(note.instrumentId, () => []).add((
          bar: bar,
          note: note,
          start: MusicalPosition.fromTicks(offset) + note.musicalPosition,
        ));
      }
      offset += bar.lengthTicks;
    }
    for (final notes in byInstrument.values) {
      notes.sort((a, b) => a.start.compareTo(b.start));
      for (var i = 0; i + 1 < notes.length; i++) {
        final a = notes[i], b = notes[i + 1];
        if (a.note.tieToNext &&
            a.start + a.note.musicalDuration == b.start &&
            b.note.graceGroup == null &&
            b.note.roll == null &&
            a.note.roll == null) {
          ties.add(ManualTie(a.bar, a.note, b.bar, b.note));
          continuations.add((measureId: b.bar.id, noteId: b.note.id));
        }
      }
    }
    _tempo.add((tick: 0, seconds: 0, bpm: pattern.tempoAtTick(0)));
    for (final region in pattern.tempoRegions) {
      if (region.startTick == 0) continue;
      final previous = _tempo.last;
      final tick = region.startTick.toDouble();
      _tempo.add((
        tick: tick,
        seconds:
            previous.seconds +
            (performedTick(tick) - performedTick(previous.tick)) *
                60 /
                (previous.bpm * 960),
        bpm: region.bpm,
      ));
    }
  }
  final _tempo = <({double tick, double seconds, int bpm})>[];
  final bars =
      <
        ({
          int offset,
          int length,
          TripletFeel feel,
          List<({double start, double end})> excluded,
        })
      >[];
  final ties = <ManualTie>[];
  final continuations = <({String measureId, String noteId})>{};
  late final bool hasFeel = bars.any((b) => b.feel != TripletFeel.none);

  TripletFeel feelAtMeasure(int index) => bars[index].feel;
  bool isContinuation(String measureId, String noteId) =>
      continuations.contains((measureId: measureId, noteId: noteId));

  double performedTick(num tick) => _map(tick.toDouble(), false);
  double scoreTick(num tick) => _map(tick.toDouble(), true);
  double secondsAt(DrumPattern pattern, num tick) {
    final segment = _tempo[_tempoSegment((entry) => entry.tick <= tick)];
    return segment.seconds +
        (performedTick(tick) - performedTick(segment.tick)) *
            60 /
            (segment.bpm * 960);
  }

  double tickAtSeconds(double seconds) {
    final segment = _tempo[_tempoSegment((entry) => entry.seconds <= seconds)];
    return scoreTick(
      performedTick(segment.tick) +
          (seconds - segment.seconds) * segment.bpm * 960 / 60,
    );
  }

  int _tempoSegment(
    bool Function(({double tick, double seconds, int bpm})) startsBefore,
  ) {
    var low = 1, high = _tempo.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (startsBefore(_tempo[middle])) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low - 1;
  }

  double _map(double tick, bool inverse) {
    if (!hasFeel) return tick;
    if (!hasFeel || bars.isEmpty || tick < 0) return tick;
    var low = 0, high = bars.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (bars[middle].offset <= tick) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low == 0) return tick;
    final bar = bars[low - 1];
    if (tick < bar.offset + bar.length) {
      if (bar.feel == TripletFeel.none) return tick;
      final local = tick - bar.offset;
      final pair = bar.feel.unit * 2;
      final start = (local / pair).floor() * pair;
      if (start + pair > bar.length ||
          bar.excluded.any((r) => r.start < start + pair && r.end > start)) {
        return tick;
      }
      final split = bar.feel.division;
      final sourceSplit = inverse ? split : bar.feel.unit.toDouble();
      final targetSplit = inverse ? bar.feel.unit.toDouble() : split;
      final x = local - start;
      return bar.offset +
          start +
          (x <= sourceSplit
              ? x * targetSplit / sourceSplit
              : targetSplit +
                    (x - sourceSplit) *
                        (pair - targetSplit) /
                        (pair - sourceSplit));
    }
    return tick;
  }
}
