import '../entities/measure.dart';
import '../entities/note.dart';
import '../entities/instrument.dart';
import '../entities/staff_voicing.dart';
import '../entities/grid_subdivision.dart';

/// Один непрерывный отрезок голоса, выраженный в тиках от начала такта.
/// Пустой [notes] означает паузу. Если onset ноты раньше [tick], renderer
/// рисует продолжение с лигой, а не дополнительный удар.
class StaffToken {
  const StaffToken(this.tick, this.duration, this.notes);
  final int tick;
  final int duration;
  final List<DrumNote> notes;
  bool get isRest => notes.isEmpty;
  bool get triplet => [640, 320, 160, 80, 40].contains(duration);
  bool get dotted => [2880, 1440, 720, 360, 180, 90].contains(duration);
  int get baseDuration => triplet
      ? duration * 3 ~/ 2
      : dotted
      ? duration * 2 ~/ 3
      : duration;
  int get beams => switch (baseDuration) {
    >= 960 => 0,
    >= 480 => 1,
    >= 240 => 2,
    >= 120 => 3,
    _ => 4,
  };
}

/// Two complete rhythmic voices. Boundaries include every onset and release;
/// sustained heads are tied, so a shorter simultaneous note is not lengthened.
abstract final class StaffRhythm {
  static final _engravingCache =
      Expando<Map<(StaffVoicing, int, GridSubdivision), List<StaffToken>>>();

  /// Percussion engraving follows attacks, not the playback gate length.
  /// Each chord lasts to the next attack in this voice, or the barline.
  /// Source notes are retained so selection and ties still refer to real hits.
  static List<StaffToken> engraved(
    Measure bar,
    StaffVoicing mode,
    int voice, [
    GridSubdivision grid = GridSubdivision.sixteenth,
  ]) {
    final cache = _engravingCache[bar] ??= {};
    return cache.putIfAbsent((mode, voice, grid), () {
      final attacks = <int, List<DrumNote>>{};
      for (final note in bar.notes) {
        if (mode.voiceOf(DrumKit.requireById(note.instrumentId)) == voice) {
          attacks.putIfAbsent(note.tick, () => []).add(note);
        }
      }
      final boundarySet = <int>{0, ...attacks.keys, bar.lengthTicks};
      if (grid.isTriplet) {
        final int unit = grid.tickStep;
        final int groupSpan = unit * 3;
        final int binaryStep = groupSpan ~/ 2;
        for (
          var groupStart = 0;
          groupStart < bar.lengthTicks;
          groupStart += groupSpan
        ) {
          final int groupEnd = groupStart + groupSpan;
          final bool containsTupletAttack = attacks.keys.any(
            (tick) =>
                tick >= groupStart && tick < groupEnd && tick % binaryStep != 0,
          );
          if (!containsTupletAttack) continue;
          for (var tick = groupStart + unit; tick < groupEnd; tick += unit) {
            boundarySet.add(tick);
          }
        }
      }
      final boundaries = boundarySet.toList()..sort();
      final result = <StaffToken>[];
      const values = [
        3840,
        2880,
        1920,
        1440,
        960,
        720,
        640,
        480,
        360,
        320,
        240,
        180,
        160,
        120,
        90,
        80,
        60,
        40,
      ];
      for (var i = 0; i < boundaries.length - 1; i++) {
        var tick = boundaries[i];
        final end = boundaries[i + 1];
        final notes = List<DrumNote>.unmodifiable(attacks[tick] ?? []);
        while (tick < end) {
          final duration = values.firstWhere((v) {
            if (v > end - tick) return false;
            final token = StaffToken(tick, v, notes);
            // Attack spacing is authoritative, including syncopated dots.
            // Do not recursively split an offbeat dotted quarter into
            // dotted eighths/sixteenths merely to align it to the bar start.
            if (v == end - tick) return true;
            final ternarySpan = (end - tick) % 60 != 0;
            return ternarySpan ? token.triplet : !token.triplet;
          }, orElse: () => end - tick);
          result.add(StaffToken(tick, duration, notes));
          tick += duration;
        }
      }
      return List.unmodifiable(result);
    });
  }

  static final _cache = Expando<Map<DrumVoice, List<StaffToken>>>();

  /// Полная последовательность без временных пробелов: сумма duration равна
  /// длине такта. Кэш привязан к immutable Measure и освобождается вместе с ним.
  static List<StaffToken> voice(Measure bar, DrumVoice voice) {
    final voices = _cache[bar] ??= {};
    return voices.putIfAbsent(
      voice,
      () => List.unmodifiable(_buildVoice(bar, voice)),
    );
  }

  static List<StaffToken> _buildVoice(Measure bar, DrumVoice voice) {
    final notes = bar.notes
        .where((n) => DrumKit.requireById(n.instrumentId).voice == voice)
        .toList();
    final boundaries = <int>{
      0,
      bar.lengthTicks,
      for (final n in notes) ...[n.tick, n.endTick],
      for (
        var t = bar.timeSignature.pulseTicks;
        t < bar.lengthTicks;
        t += bar.timeSignature.pulseTicks
      )
        t,
    }.toList()..sort();
    final result = <StaffToken>[];
    const values = [
      1440,
      960,
      720,
      640,
      480,
      360,
      320,
      240,
      180,
      160,
      120,
      80,
      60,
      40,
    ];
    for (var i = 0; i < boundaries.length - 1; i++) {
      var tick = boundaries[i];
      final end = boundaries[i + 1];
      while (tick < end) {
        final remaining = end - tick;
        final duration = values.firstWhere(
          (v) => v <= remaining && tick % v == 0,
          orElse: () => remaining,
        );
        result.add(
          StaffToken(
            tick,
            duration,
            notes.where((n) => n.tick <= tick && n.endTick > tick).toList(),
          ),
        );
        tick += duration;
      }
    }
    return result;
  }

  // Half-space offsets from the top (F5) staff line. Cymbals sit above drums.
  static int position(String id) => switch (id) {
    'hi-hat' || 'closed-hi-hat' || 'open-hi-hat' => -2,
    'crash' || 'splash' => -4,
    'china' || 'stack' => -3,
    'ride' || 'ride-bell' => 0,
    'cowbell' => -1,
    'high-tom' => 1,
    'mid-tom' => 2,
    'snare' => 3,
    'low-tom' => 5,
    'kick' => 7,
    'pedal-hi-hat' => 9,
    _ => 3,
  };
}
