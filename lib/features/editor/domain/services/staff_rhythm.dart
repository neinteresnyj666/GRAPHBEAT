import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/note.dart';
import '../entities/instrument.dart';
import '../entities/staff_voicing.dart';
import '../entities/grid_subdivision.dart';
import '../entities/time_signature.dart';

/// One notated event or rest, measured in ticks from the start of a bar.
/// Notes are attached only to their exact attack tick; later tokens in the
/// same rhythmic gap are rests rather than hidden note continuations.
class StaffToken {
  const StaffToken(
    this.tick,
    this.duration,
    this.notes, {
    this.exactPosition,
    this.exactDuration,
  });
  final int tick;
  final int duration;
  final List<DrumNote> notes;
  final MusicalPosition? exactPosition;
  final MusicalPosition? exactDuration;
  double get positionTicks =>
      exactPosition?.approximateTicks ?? tick.toDouble();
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

/// Pure beam relationships for an already engraved token stream.
/// Geometry/renderers consume this plan so the score and PDF cannot disagree
/// about which notes connect or where a partial beam is required.
class StaffBeamLink {
  const StaffBeamLink({required this.forward, required this.backward});

  final int forward;
  final int backward;
}

/// Rhythm engraving for the editor's selectable drum voices.
abstract final class StaffRhythm {
  static final _engravingCache =
      Expando<Map<(StaffVoicing, int, GridSubdivision), List<StaffToken>>>();

  static const List<int> _notationValues = <int>[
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

  /// Turns each voice into a complete, measure-length notation stream.
  /// Attacks keep their exact ticks; rests fill genuine gaps. Sounding notes
  /// are capped at dotted-quarter duration, while longer values are reserved
  /// for rests so long gaps do not become whole/half notes on the drum part.
  static List<StaffToken> engraved(
    Measure bar,
    StaffVoicing mode,
    int voice, [
    GridSubdivision grid = GridSubdivision.sixteenth,
  ]) {
    final cache = _engravingCache[bar] ??= {};
    return cache.putIfAbsent((mode, voice, grid), () {
      final attacks = <MusicalPosition, List<DrumNote>>{};
      for (final note in bar.notes) {
        if (mode.voiceOf(DrumKit.requireById(note.instrumentId)) == voice) {
          attacks.putIfAbsent(note.musicalPosition, () => []).add(note);
        }
      }
      final List<
        (MusicalPosition position, List<DrumNote>? notes, StaffRest? rest)
      >
      events = <(MusicalPosition, List<DrumNote>?, StaffRest?)>[
        for (final MapEntry<MusicalPosition, List<DrumNote>> entry
            in attacks.entries)
          (entry.key, entry.value, null),
        for (final StaffRest rest in bar.rests)
          if (mode.voiceOf(DrumKit.requireById(rest.instrumentId)) == voice)
            (MusicalPosition.fromTicks(rest.tick), null, rest),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      final result = <StaffToken>[];
      var cursor = 0;
      for (var index = 0; index < events.length; index++) {
        final (
          MusicalPosition position,
          List<DrumNote>? notes,
          StaffRest? rest,
        ) = events[index];
        final int tick = position.approximateTicks.round().clamp(
          0,
          bar.lengthTicks - 1,
        );
        final int nextEventTick = index + 1 < events.length
            ? events[index + 1].$1.approximateTicks.round().clamp(
                tick + 1,
                bar.lengthTicks,
              )
            : bar.lengthTicks;
        if (tick > cursor) result.addAll(_rests(cursor, tick, bar, grid));

        if (rest != null) {
          // A hit wins if corrupted/imported data places both at one onset.
          if (attacks.containsKey(position)) continue;
          result.add(
            StaffToken(
              tick,
              rest.durationTicks,
              const <DrumNote>[],
              exactPosition: position,
              exactDuration: MusicalPosition.fromTicks(rest.durationTicks),
            ),
          );
          cursor = tick + rest.durationTicks;
          continue;
        }

        final List<DrumNote> chord = notes!;
        final int explicitDuration = chord.first.durationTicks;
        final bool hasExplicitCommonDuration = chord.every(
          (DrumNote note) =>
              note.durationIsExplicit && note.durationTicks == explicitDuration,
        );
        if (hasExplicitCommonDuration) {
          result.add(
            StaffToken(
              tick,
              explicitDuration,
              List<DrumNote>.unmodifiable(chord),
              exactPosition: position,
              exactDuration: chord.first.musicalDuration,
            ),
          );
          if (tick + explicitDuration > cursor) {
            cursor = tick + explicitDuration;
          }
          continue;
        }

        final int tripletUnit = grid.tripletEquivalent.tickStep;
        final int tripletSpan = tripletUnit * 3;
        final double tripletStart =
            ((position.approximateTicks / tripletSpan).floor() * tripletSpan)
                .toDouble();
        final int binaryStep = tripletSpan ~/ 2;
        final bool belongsToTriplet = attacks.keys.any((attackPosition) {
          final double attackTick = attackPosition.approximateTicks;
          return attackTick >= tripletStart &&
              attackTick < tripletStart + tripletSpan &&
              attackTick % binaryStep != 0;
        });
        final int boundary = nextEventTick < bar.lengthTicks
            ? nextEventTick
            : bar.lengthTicks;
        if (boundary > tick) {
          result.addAll(
            _attackAndRests(
              tick,
              boundary,
              List<DrumNote>.unmodifiable(chord),
              bar,
              grid,
              exactPosition: position,
              noteDuration: belongsToTriplet && tick % tripletUnit == 0
                  ? tripletUnit
                  : null,
            ),
          );
          cursor = boundary > cursor ? boundary : cursor;
        }
      }
      if (cursor < bar.lengthTicks) {
        result.addAll(_rests(cursor, bar.lengthTicks, bar, grid));
      }
      return List.unmodifiable(result);
    });
  }

  /// Returns each note's exclusive end in the exact rhythmic spelling used
  /// for the current staff voicing. A hit's notated value depends on the next
  /// onset in its rendered voice, so model duration alone is not sufficient.
  static Map<String, int> engravedNoteEndTicks(
    Measure bar,
    StaffVoicing mode, [
    GridSubdivision grid = GridSubdivision.sixteenth,
  ]) => <String, int>{
    for (final MapEntry<String, MusicalPosition> entry
        in engravedNoteEndPositions(bar, mode, grid).entries)
      entry.key: entry.value.approximateTicks.round(),
  };

  /// Exact exclusive note ends for loop calculation. The legacy tick API above
  /// remains available as an integer projection for older callers.
  static Map<String, MusicalPosition> engravedNoteEndPositions(
    Measure bar,
    StaffVoicing mode, [
    GridSubdivision grid = GridSubdivision.sixteenth,
  ]) {
    final Map<String, MusicalPosition> endPositions =
        <String, MusicalPosition>{};
    for (var voice = 0; voice < mode.voiceCount; voice++) {
      for (final StaffToken token in engraved(bar, mode, voice, grid)) {
        final MusicalPosition start =
            token.exactPosition ?? MusicalPosition.fromTicks(token.tick);
        final MusicalPosition duration =
            token.exactDuration ?? MusicalPosition.fromTicks(token.duration);
        for (final DrumNote note in token.notes) {
          endPositions[note.id] = start + duration;
        }
      }
    }
    return Map<String, MusicalPosition>.unmodifiable(endPositions);
  }

  /// A connected beam has one stem side. Conflicting overrides fall back to
  /// the voice direction; consistently flipped groups retain manual overrides.
  static List<bool> stemDirections(
    List<StaffToken> tokens,
    List<StaffBeamLink> links, {
    required bool defaultUp,
  }) {
    assert(tokens.length == links.length);
    final directions = List<bool>.filled(tokens.length, defaultUp);
    var start = 0;
    while (start < tokens.length) {
      var end = start;
      while (end + 1 < tokens.length && links[end].forward > 0) {
        end++;
      }
      final requested = <bool>{};
      for (var index = start; index <= end; index++) {
        final overrides = tokens[index].notes
            .map((note) => note.stemDirection)
            .where((direction) => direction != StemDirection.automatic)
            .toSet();
        requested.add(
          overrides.length == 1
              ? overrides.single == StemDirection.up
              : defaultUp,
        );
      }
      final up = requested.length == 1 ? requested.single : defaultUp;
      for (var index = start; index <= end; index++) {
        directions[index] = up;
      }
      start = end + 1;
    }
    return List<bool>.unmodifiable(directions);
  }

  /// Plans primary/secondary beam connections for one engraved voice.
  static List<StaffBeamLink> beamPlan(
    List<StaffToken> tokens,
    TimeSignature meter,
    GridSubdivision grid,
  ) {
    int connectionCount(StaffToken source, StaffToken? target) {
      if (target == null ||
          source.isRest ||
          target.isRest ||
          source.beams == 0 ||
          target.beams == 0) {
        return 0;
      }
      final Set<BeamDirective> directives = source.notes
          .map((DrumNote note) => note.beamDirective)
          .toSet();
      if (directives.contains(BeamDirective.breakBeam)) return 0;
      final bool forced = directives.contains(BeamDirective.connect);
      final bool automaticallyGrouped = source.triplet
          ? target.triplet &&
                target.positionTicks ~/ (grid.tripletEquivalent.tickStep * 3) ==
                    source.positionTicks ~/
                        (grid.tripletEquivalent.tickStep * 3)
          : meter.beamGroupIndexAt(target.tick) ==
                meter.beamGroupIndexAt(source.tick);
      if (!forced &&
          (!automaticallyGrouped || source.triplet != target.triplet)) {
        return 0;
      }
      final int count = source.beams < target.beams
          ? source.beams
          : target.beams;
      return directives.contains(BeamDirective.breakSecondary)
          ? (count < 1 ? count : 1)
          : count;
    }

    return List<StaffBeamLink>.unmodifiable(
      List<StaffBeamLink>.generate(tokens.length, (int index) {
        final StaffToken current = tokens[index];
        final StaffToken? previous = index > 0 ? tokens[index - 1] : null;
        final StaffToken? next = index + 1 < tokens.length
            ? tokens[index + 1]
            : null;
        return StaffBeamLink(
          forward: connectionCount(current, next),
          backward: previous == null ? 0 : connectionCount(previous, current),
        );
      }),
    );
  }

  static List<StaffToken> _rests(
    int start,
    int end,
    Measure bar,
    GridSubdivision grid,
  ) {
    if (end <= start) return const <StaffToken>[];
    final _Spelling spelling = _bestSpelling(
      start,
      end,
      bar.timeSignature,
      grid,
      allowLongNotes: true,
    );
    var tick = start;
    final result = <StaffToken>[];
    for (final int duration in spelling.durations) {
      result.add(StaffToken(tick, duration, const <DrumNote>[]));
      tick += duration;
    }
    return result;
  }

  static List<StaffToken> _attackAndRests(
    int start,
    int end,
    List<DrumNote> notes,
    Measure bar,
    GridSubdivision grid, {
    MusicalPosition? exactPosition,
    MusicalPosition? exactDuration,
    int? noteDuration,
  }) {
    if (end <= start) return const <StaffToken>[];
    if (noteDuration != null) {
      final int duration = end - start < noteDuration
          ? end - start
          : noteDuration;
      return <StaffToken>[
        StaffToken(
          start,
          duration,
          notes,
          exactPosition: exactPosition,
          exactDuration: duration == noteDuration
              ? exactDuration ?? MusicalPosition.fromTicks(duration)
              : MusicalPosition.fromTicks(duration),
        ),
        ..._rests(start + duration, end, bar, grid),
      ];
    }
    final _Spelling spelling = _bestSpelling(
      start,
      end,
      bar.timeSignature,
      grid,
      allowLongNotes: false,
    );
    var tick = start;
    final result = <StaffToken>[];
    for (var index = 0; index < spelling.durations.length; index++) {
      final int duration = spelling.durations[index];
      result.add(
        StaffToken(
          tick,
          duration,
          index == 0 ? notes : const <DrumNote>[],
          exactPosition: index == 0 ? exactPosition : null,
          exactDuration: index == 0
              ? MusicalPosition.fromTicks(duration)
              : null,
        ),
      );
      tick += duration;
    }
    return result;
  }

  static _Spelling _bestSpelling(
    int start,
    int end,
    TimeSignature meter,
    GridSubdivision grid, {
    required bool allowLongNotes,
  }) {
    final Map<int, _Spelling?> memo = <int, _Spelling?>{};

    _Spelling? restSuffix(int tick) {
      if (tick == end) return const _Spelling.empty();
      if (memo.containsKey(tick)) return memo[tick];
      _Spelling? best;
      for (final int value in _notationValues) {
        if (tick + value > end) continue;
        final _Spelling? tail = restSuffix(tick + value);
        if (tail == null) continue;
        final _Spelling candidate = tail.prepend(
          value,
          _cost(value, tick, meter, grid),
        );
        if (best == null || candidate.compareTo(best) < 0) best = candidate;
      }
      memo[tick] = best;
      return best;
    }

    _Spelling? best;
    for (final int value in _notationValues) {
      if (start + value > end || (!allowLongNotes && value > 1440)) continue;
      final _Spelling? tail = restSuffix(start + value);
      if (tail == null) continue;
      final _Spelling candidate = tail.prepend(
        value,
        _cost(value, start, meter, grid),
      );
      if (best == null || candidate.compareTo(best) < 0) best = candidate;
    }

    // Imported patterns can contain a tick interval finer than the current
    // engraving vocabulary. Preserve it exactly instead of moving an attack.
    if (best != null) return best;
    if (allowLongNotes) {
      return _Spelling(<int>[
        end - start,
      ], _cost(end - start, start, meter, grid));
    }
    final int noteDuration = end - start < 1440 ? end - start : 1440;
    final int restDuration = end - start - noteDuration;
    return _Spelling(
      <int>[
        if (noteDuration > 0) noteDuration,
        if (restDuration > 0) restDuration,
      ],
      _cost(noteDuration, start, meter, grid) +
          (restDuration > 0
              ? _cost(restDuration, start + noteDuration, meter, grid)
              : const _SpellingCost()),
    );
  }

  static _SpellingCost _cost(
    int duration,
    int start,
    TimeSignature meter,
    GridSubdivision grid,
  ) => _SpellingCost(
    symbols: 1,
    complexity:
        (StaffToken(start, duration, const <DrumNote>[]).dotted ? 1 : 0) +
        (StaffToken(start, duration, const <DrumNote>[]).triplet &&
                !grid.isTriplet
            ? 1
            : 0),
    groupCrossings: meter.beamGroupBoundariesCrossed(start, start + duration),
    offGroupStart: start == 0 || meter.isBeamGroupStart(start) ? 0 : 1,
  );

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

final class _Spelling {
  const _Spelling(this.durations, this.cost);

  const _Spelling.empty()
    : durations = const <int>[],
      cost = const _SpellingCost();

  final List<int> durations;
  final _SpellingCost cost;

  _Spelling prepend(int duration, _SpellingCost itemCost) =>
      _Spelling(<int>[duration, ...durations], itemCost + cost);

  int compareTo(_Spelling other) {
    final int costOrder = cost.compareTo(other.cost);
    if (costOrder != 0) return costOrder;
    return durations.length.compareTo(other.durations.length);
  }
}

final class _SpellingCost implements Comparable<_SpellingCost> {
  const _SpellingCost({
    this.symbols = 0,
    this.complexity = 0,
    this.groupCrossings = 0,
    this.offGroupStart = 0,
  });

  final int symbols;
  final int complexity;
  final int groupCrossings;
  final int offGroupStart;

  _SpellingCost operator +(_SpellingCost other) => _SpellingCost(
    symbols: symbols + other.symbols,
    complexity: complexity + other.complexity,
    groupCrossings: groupCrossings + other.groupCrossings,
    offGroupStart: offGroupStart + other.offGroupStart,
  );

  @override
  int compareTo(_SpellingCost other) {
    final List<int> left = <int>[
      symbols,
      complexity,
      groupCrossings,
      offGroupStart,
    ];
    final List<int> right = <int>[
      other.symbols,
      other.complexity,
      other.groupCrossings,
      other.offGroupStart,
    ];
    for (var index = 0; index < left.length; index++) {
      final int result = left[index].compareTo(right[index]);
      if (result != 0) return result;
    }
    return 0;
  }
}
