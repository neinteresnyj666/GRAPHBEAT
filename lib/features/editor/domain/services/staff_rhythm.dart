import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/musical_time.dart';
import '../entities/note.dart';
import '../entities/note_duration.dart';
import '../entities/instrument.dart';
import '../entities/staff_voicing.dart';
import '../entities/time_signature.dart';
import '../entities/notation_settings.dart';
import 'notation_meter.dart';

/// A written symbol with an exact position and a stable mapping to source hits.
class StaffToken {
  const StaffToken(
    this.tick,
    this.duration,
    this.notes, {
    this.exactPosition,
    this.exactDuration,
    this.tupletId,
    this.tupletBaseDuration,
    this.isContinuation = false,
    this.tieToNext = false,
    this.isMeasureRest = false,
    this.isSpacer = false,
    this.restSourceIds = const {},
    this.staffOffset = 0,
    this.sharedAcrossProfiles = false,
    this.automaticRestKeys = const {},
  });
  final int tick;
  final int duration;
  final List<DrumNote> notes;
  final MusicalPosition? exactPosition;
  final MusicalPosition? exactDuration;
  final String? tupletId;
  final int? tupletBaseDuration;
  final bool isContinuation;
  final bool tieToNext;
  final bool isMeasureRest;

  /// Time outside a local auxiliary voice; fills the plan without printed rests.
  final bool isSpacer;

  /// Explicitly entered rests are authored values, not inferred silent padding.
  final Set<String> restSourceIds;
  final int staffOffset;
  final bool sharedAcrossProfiles;

  /// Profile-scoped suppression keys represented by one common rest glyph.
  final Set<String> automaticRestKeys;
  MusicalPosition get position =>
      exactPosition ?? MusicalPosition.fromTicks(tick);
  MusicalPosition get length =>
      exactDuration ?? MusicalPosition.fromTicks(duration);
  double get positionTicks => position.approximateTicks;
  bool get isRest => notes.isEmpty;
  bool get triplet => tupletId != null;
  bool get dotted => NoteDuration.isDotted(
    tupletBaseDuration ?? (length.isWholeTick ? length.wholeTicks : -1),
  );
  int get baseDuration {
    final written = tupletBaseDuration ?? duration;
    return dotted ? written * 2 ~/ 3 : written;
  }

  int get beams => switch (baseDuration) {
    >= 960 => 0,
    >= 480 => 1,
    >= 240 => 2,
    >= 120 => 3,
    _ => 4,
  };
  Set<String> get sourceIds => notes.map((n) => n.id).toSet();
}

class StaffBeamLink {
  const StaffBeamLink({required this.forward, required this.backward});
  final int forward;
  final int backward;
}

final class NotationTuplet {
  const NotationTuplet({
    required this.id,
    required this.start,
    required this.end,
    required this.baseDuration,
    required this.sourceIds,
    this.actualCount = 3,
    this.normalCount = 2,
    this.independent = false,
  });
  final bool independent;
  final String id;
  final MusicalPosition start, end;
  final int baseDuration;
  final Set<String> sourceIds;
  final int actualCount, normalCount;
  MusicalPosition get unit =>
      MusicalPosition.fromTicks(baseDuration * normalCount)
          .dividedBy(actualCount);
}

final class NotationVoice {
  const NotationVoice({
    required this.index,
    required this.profileVoice,
    required this.tokens,
    required this.tuplets,
    required this.beams,
    this.lane = 0,
    this.resolvedDirections,
    this.engravingLevel = 0,
  });
  final int index, profileVoice;
  final int lane;
  final int engravingLevel;
  double get engravingOffset => engravingLevel * 9.0;
  final List<StaffToken> tokens;
  final List<NotationTuplet> tuplets;
  final List<StaffBeamLink> beams;
  final List<bool>? resolvedDirections;
  bool get defaultUp => profileVoice == 0;
  List<bool> get directions =>
      resolvedDirections ??
      StaffRhythm.stemDirections(tokens, beams, defaultUp: defaultUp);
  bool tupletUp(NotationTuplet group) {
    if (resolvedDirections == null) return defaultUp;
    final up = directions;
    final members = <bool>{
      for (var i = 0; i < tokens.length; i++)
        if (!tokens[i].isRest && tokens[i].tupletId == group.id) up[i],
    };
    return members.length == 1 ? members.single : defaultUp;
  }
}

final class NotationPlan {
  const NotationPlan({
    required this.meter,
    required this.voices,
    this.accents = const [],
    this.hairpins = const [],
  });
  final NotationMeter meter;
  final List<NotationVoice> voices;
  final List<({MusicalPosition position, bool marcato})> accents;
  final List<({MusicalPosition start, MusicalPosition end, bool crescendo})>
  hairpins;
}

/// Musical analysis. Input-grid settings never enter this layer.
abstract final class StaffRhythm {
  static final _plans = Expando<Map<StaffVoicing, NotationPlan>>();
  static final _zero = MusicalPosition.fromTicks(0);
  static final _binaryValues = [
    5760,
    3840,
    2880,
    1920,
    1440,
    960,
    720,
    480,
    360,
    240,
    180,
    120,
    90,
    60,
    30,
  ];
  static bool _multiple(MusicalPosition value, MusicalPosition unit) =>
      (BigInt.from(value.numerator) * BigInt.from(unit.denominator)) %
          (BigInt.from(value.denominator) * BigInt.from(unit.numerator)) ==
      BigInt.zero;
  static bool _hasSourceVoices(Measure bar) =>
      bar.notes.any((note) => note.importedVoice != null) ||
      bar.notation.importedRestVoices.isNotEmpty;
  static MusicalPosition _min(MusicalPosition a, MusicalPosition b) =>
      a.compareTo(b) < 0 ? a : b;

  static NotationPlan plan(
    Measure bar,
    StaffVoicing mode,
  ) => (_plans[bar] ??= {}).putIfAbsent(mode, () {
    final sources = <String, String>{};
    final result = _restoreRollSources(
      _buildPlan(_expandedRolls(bar, sources), mode),
      sources,
    );
    if (mode == StaffVoicing.linear && _hasSourceVoices(bar)) {
      return _suppressAutomaticRests(result, bar.notation);
    }
    final NotationPlan withSuppressedRests = _coalesceCommonRests(
      _suppressAutomaticRests(
        _alignRestSpelling(_suppressAutomaticRests(result, bar.notation)),
        bar.notation,
      ),
    );
    if (bar.notes.isNotEmpty) return withSuppressedRests;
    // A bar without attacks is a blank writing surface. Keep exact silent
    // coverage for consumers, but print only rests the user actually entered.
    return NotationPlan(
      meter: withSuppressedRests.meter,
      voices: List.unmodifiable([
        for (final voice in withSuppressedRests.voices)
          NotationVoice(
            index: voice.index,
            profileVoice: voice.profileVoice,
            lane: voice.lane,
            engravingLevel: voice.engravingLevel,
            resolvedDirections: voice.resolvedDirections,
            beams: voice.beams,
            tuplets: List.unmodifiable(
              voice.tuplets.where(
                (group) => voice.tokens.any(
                  (t) => t.restSourceIds.isNotEmpty && t.tupletId == group.id,
                ),
              ),
            ),
            tokens: List.unmodifiable([
              for (final token in voice.tokens)
                if (token.restSourceIds.isEmpty)
                  StaffToken(
                    token.tick,
                    token.duration,
                    const [],
                    exactPosition: token.position,
                    exactDuration: token.length,
                    isSpacer: true,
                  )
                else
                  token,
            ]),
          ),
      ]),
    );
  });

  static NotationPlan _suppressAutomaticRests(
    NotationPlan plan,
    NotationSettings settings,
  ) {
    if (settings.suppressedAutoRestKeys.isEmpty) return plan;
    final Set<String> suppressed = settings.suppressedAutoRestKeys.toSet();
    return NotationPlan(
      meter: plan.meter,
      voices: List.unmodifiable([
        for (final NotationVoice voice in plan.voices)
          NotationVoice(
            index: voice.index,
            profileVoice: voice.profileVoice,
            lane: voice.lane,
            engravingLevel: voice.engravingLevel,
            resolvedDirections: voice.resolvedDirections,
            beams: voice.beams,
            tuplets: voice.tuplets,
            tokens: List.unmodifiable([
              for (final StaffToken token in voice.tokens)
                if (token.isRest &&
                    !token.isSpacer &&
                    !token.isMeasureRest &&
                    token.restSourceIds.isEmpty &&
                    suppressed.contains(
                      NotationSettings.autoRestKey(
                        voice.profileVoice,
                        token.position,
                        token.length,
                      ),
                    ))
                  StaffToken(
                    token.tick,
                    token.duration,
                    const <DrumNote>[],
                    exactPosition: token.position,
                    exactDuration: token.length,
                    tupletId: token.tupletId,
                    tupletBaseDuration: token.tupletBaseDuration,
                    isSpacer: true,
                  )
                else
                  token,
            ]),
          ),
      ]),
      accents: plan.accents,
      hairpins: plan.hairpins,
    );
  }

  /// Align inferred silence to the rest boundaries of the other profiles.
  /// An authored value remains intact: only automatic padding is respelled.
  /// This lets a half rest share a quarter + eighth of common silence without
  /// hiding its remaining independent eighth alongside a sounding voice.
  static NotationPlan _alignRestSpelling(NotationPlan plan) {
    if (plan.voices.map((v) => v.profileVoice).toSet().length < 2) return plan;
    return NotationPlan(
      meter: plan.meter,
      accents: plan.accents,
      hairpins: plan.hairpins,
      voices: List.unmodifiable([
        for (final voice in plan.voices)
          () {
            final boundaries = <MusicalPosition>{
              for (final other in plan.voices)
                if (other.profileVoice != voice.profileVoice)
                  for (final token in other.tokens)
                    if (token.isRest &&
                        !token.isSpacer &&
                        !token.isMeasureRest) ...[
                      token.position,
                      token.position + token.length,
                    ],
            }.toList()..sort();
            final tokens = <StaffToken>[];
            final beams = <StaffBeamLink>[];
            final directions = <bool>[];
            for (var i = 0; i < voice.tokens.length; i++) {
              final token = voice.tokens[i];
              final end = token.position + token.length;
              final cuts =
                  token.isRest &&
                      !token.isSpacer &&
                      !token.isMeasureRest &&
                      token.restSourceIds.isEmpty
                  ? boundaries.where(
                      (p) =>
                          p.compareTo(token.position) > 0 &&
                          p.compareTo(end) < 0,
                    )
                  : const <MusicalPosition>[];
              var start = token.position;
              if (cuts.isEmpty) {
                tokens.add(token);
                beams.add(voice.beams[i]);
                if (voice.resolvedDirections != null) {
                  directions.add(voice.resolvedDirections![i]);
                }
                continue;
              }
              for (final finish in [...cuts, end]) {
                final parts = _spell(
                  start,
                  finish,
                  const [],
                  plan.meter,
                  voice.tuplets,
                );
                tokens.addAll(parts);
                beams.addAll(
                  parts.map(
                    (_) => const StaffBeamLink(forward: 0, backward: 0),
                  ),
                );
                if (voice.resolvedDirections != null) {
                  directions.addAll(
                    parts.map((_) => voice.resolvedDirections![i]),
                  );
                }
                start = finish;
              }
            }
            return NotationVoice(
              index: voice.index,
              profileVoice: voice.profileVoice,
              lane: voice.lane,
              engravingLevel: voice.engravingLevel,
              tokens: List.unmodifiable(tokens),
              beams: List.unmodifiable(beams),
              tuplets: voice.tuplets,
              resolvedDirections: voice.resolvedDirections == null
                  ? null
                  : List.unmodifiable(directions),
            );
          }(),
      ]),
    );
  }

  /// Draws the same silent interval once when both opposing score profiles
  /// contain an identical rest and no note sounds anywhere during that span.
  /// The single symbol keeps every authored source and automatic suppression
  /// key so removing it remains lossless in every voicing.
  static NotationPlan _coalesceCommonRests(NotationPlan plan) {
    final removals = List<Set<int>>.generate(
      plan.voices.length,
      (_) => <int>{},
    );
    final replacements = <(int, int), StaffToken>{};

    for (var voiceIndex = 0; voiceIndex < plan.voices.length; voiceIndex++) {
      final NotationVoice voice = plan.voices[voiceIndex];
      for (var tokenIndex = 0; tokenIndex < voice.tokens.length; tokenIndex++) {
        final StaffToken token = voice.tokens[tokenIndex];
        if (!token.isRest || token.isSpacer || token.isMeasureRest) continue;
        final MusicalPosition end = token.position + token.length;
        final matches = <(int, int)>[];
        for (
          var otherVoiceIndex = 0;
          otherVoiceIndex < plan.voices.length;
          otherVoiceIndex++
        ) {
          final NotationVoice otherVoice = plan.voices[otherVoiceIndex];
          if (otherVoice.profileVoice == voice.profileVoice) continue;
          for (
            var otherTokenIndex = 0;
            otherTokenIndex < otherVoice.tokens.length;
            otherTokenIndex++
          ) {
            final StaffToken other = otherVoice.tokens[otherTokenIndex];
            if (other.isRest &&
                !other.isSpacer &&
                !other.isMeasureRest &&
                other.position == token.position &&
                other.length == token.length &&
                other.baseDuration == token.baseDuration &&
                other.dotted == token.dotted &&
                other.triplet == token.triplet) {
              matches.add((otherVoiceIndex, otherTokenIndex));
            }
          }
        }
        if (matches.isEmpty) continue;

        final bool noteSoundsDuringSpan = plan.voices.any(
          (NotationVoice otherVoice) => otherVoice.tokens.any((StaffToken t) {
            if (t.notes.isEmpty) return false;
            final MusicalPosition noteEnd = t.position + t.length;
            return t.position.compareTo(end) < 0 &&
                noteEnd.compareTo(token.position) > 0;
          }),
        );
        if (noteSoundsDuringSpan) continue;

        final entries = <(int voiceIndex, int tokenIndex)>[
          (voiceIndex, tokenIndex),
          ...matches,
        ];
        final Map<int, (int voiceIndex, int tokenIndex)> firstPerProfile =
            <int, (int voiceIndex, int tokenIndex)>{};
        for (final (int otherVoiceIndex, int otherTokenIndex) in entries) {
          final int profile = plan.voices[otherVoiceIndex].profileVoice;
          firstPerProfile.putIfAbsent(
            profile,
            () => (otherVoiceIndex, otherTokenIndex),
          );
        }
        if (firstPerProfile.length < 2) continue;
        final selectedEntries = firstPerProfile.values.toList()
          ..sort((a, b) {
            final int profileOrder = plan.voices[a.$1].profileVoice.compareTo(
              plan.voices[b.$1].profileVoice,
            );
            return profileOrder != 0 ? profileOrder : a.$1.compareTo(b.$1);
          });
        final (int keepVoice, int keepToken) = selectedEntries.first;
        // This pair has already been processed from its earlier profile.
        if (removals[voiceIndex].contains(tokenIndex)) continue;

        final sources = <String>{};
        final automaticKeys = <String>{};
        for (final (int sourceVoice, int sourceToken) in selectedEntries) {
          final StaffToken source =
              plan.voices[sourceVoice].tokens[sourceToken];
          sources.addAll(source.restSourceIds);
          automaticKeys.addAll(source.automaticRestKeys);
          if (source.restSourceIds.isEmpty) {
            automaticKeys.add(
              NotationSettings.autoRestKey(
                plan.voices[sourceVoice].profileVoice,
                source.position,
                source.length,
              ),
            );
          }
          if (sourceVoice != keepVoice || sourceToken != keepToken) {
            removals[sourceVoice].add(sourceToken);
          }
        }
        replacements[(keepVoice, keepToken)] = StaffToken(
          token.tick,
          token.duration,
          const <DrumNote>[],
          exactPosition: token.position,
          exactDuration: token.length,
          tupletId: token.tupletId,
          tupletBaseDuration: token.tupletBaseDuration,
          isContinuation: token.isContinuation,
          tieToNext: token.tieToNext,
          restSourceIds: Set<String>.unmodifiable(sources),
          staffOffset: token.staffOffset,
          sharedAcrossProfiles: true,
          automaticRestKeys: Set<String>.unmodifiable(automaticKeys),
        );
      }
    }
    if (replacements.isEmpty) return plan;

    return NotationPlan(
      meter: plan.meter,
      accents: plan.accents,
      hairpins: plan.hairpins,
      voices: List<NotationVoice>.unmodifiable([
        for (var voiceIndex = 0; voiceIndex < plan.voices.length; voiceIndex++)
          () {
            final NotationVoice voice = plan.voices[voiceIndex];
            final List<int> retainedIndices = <int>[
              for (var i = 0; i < voice.tokens.length; i++) i,
            ];
            final List<StaffToken> tokens = <StaffToken>[
              for (final int i in retainedIndices)
                if (removals[voiceIndex].contains(i))
                  StaffToken(
                    voice.tokens[i].tick,
                    voice.tokens[i].duration,
                    const [],
                    exactPosition: voice.tokens[i].position,
                    exactDuration: voice.tokens[i].length,
                    isSpacer: true,
                  )
                else
                  replacements[(voiceIndex, i)] ?? voice.tokens[i],
            ];
            return NotationVoice(
              index: voice.index,
              profileVoice: voice.profileVoice,
              lane: voice.lane,
              engravingLevel: voice.engravingLevel,
              tokens: List<StaffToken>.unmodifiable(tokens),
              tuplets: List<NotationTuplet>.unmodifiable(
                voice.tuplets.where(
                  (NotationTuplet group) => tokens.any(
                    (StaffToken token) => token.tupletId == group.id,
                  ),
                ),
              ),
              beams: List<StaffBeamLink>.unmodifiable([
                for (final int i in retainedIndices) voice.beams[i],
              ]),
              resolvedDirections: voice.resolvedDirections == null
                  ? null
                  : List<bool>.unmodifiable([
                      for (final int i in retainedIndices)
                        voice.resolvedDirections![i],
                    ]),
            );
          }(),
      ]),
    );
  }

  /// Projection only: virtual columns keep their source ID for selection/loops.
  /// Playback, persistence and editing continue to consume the original note.
  static Measure _expandedRolls(Measure bar, Map<String, String> sources) {
    if (!bar.notes.any((n) => n.roll?.expanded == true)) return bar;
    final notes = <DrumNote>[];
    for (final note in bar.notes) {
      final roll = note.roll;
      if (roll == null || !roll.expanded || roll.kind == RollKind.buzz) {
        notes.add(note);
        continue;
      }
      final offsets = roll.strokePositions(note.musicalDuration);
      // Coincident same-instrument source hits cannot be represented as two
      // noteheads. Retain the lossless compact representation in that case.
      if (offsets.any(
        (offset) => bar.notes.any(
          (other) =>
              other.id != note.id &&
              other.instrumentId == note.instrumentId &&
              other.musicalPosition == note.musicalPosition + offset,
        ),
      )) {
        notes.add(note);
        continue;
      }
      for (var i = 0; i < offsets.length; i++) {
        final start = note.musicalPosition + offsets[i];
        final end = i + 1 < offsets.length
            ? note.musicalPosition + offsets[i + 1]
            : note.musicalEnd;
        final id = '${note.id}:roll:$i';
        sources[id] = note.id;
        notes.add(
          note.copyWith(
            id: id,
            tick: start.approximateTicks.round(),
            exactPosition: start,
            durationTicks: (end - start).approximateTicks.round(),
            exactDuration: end - start,
            durationIsExplicit: true,
            clearRoll: true,
            clearGraceGroup: i > 0,
            tieToNext: false,
          ),
        );
      }
    }
    return bar.copyWith(
      notes: notes,
      notation: bar.notation.copyWith(
        tuplets: [
          for (final group in bar.notation.tuplets)
            if (group.memberIds.isEmpty)
              group
            else
              group.copyWith(
                memberIds: [
                  for (final id in group.memberIds)
                    if (!sources.containsValue(id)) id,
                  for (final entry in sources.entries)
                    if (group.memberIds.contains(entry.value)) entry.key,
                ],
              ),
        ],
      ),
    );
  }

  static NotationPlan _restoreRollSources(
    NotationPlan plan,
    Map<String, String> sources,
  ) {
    if (sources.isEmpty) return plan;
    return NotationPlan(
      meter: plan.meter,
      accents: plan.accents,
      hairpins: plan.hairpins,
      voices: List.unmodifiable([
        for (final v in plan.voices)
          NotationVoice(
            index: v.index,
            profileVoice: v.profileVoice,
            lane: v.lane,
            engravingLevel: v.engravingLevel,
            beams: v.beams,
            resolvedDirections: v.resolvedDirections,
            tuplets: List.unmodifiable([
              for (final g in v.tuplets)
                NotationTuplet(
                  id: g.id,
                  start: g.start,
                  end: g.end,
                  baseDuration: g.baseDuration,
                  actualCount: g.actualCount,
                  normalCount: g.normalCount,
                  independent: g.independent,
                  sourceIds: {for (final id in g.sourceIds) sources[id] ?? id},
                ),
            ]),
            tokens: List.unmodifiable([
              for (final t in v.tokens)
                StaffToken(
                  t.tick,
                  t.duration,
                  [
                    for (final n in t.notes)
                      sources.containsKey(n.id)
                          ? n.copyWith(id: sources[n.id])
                          : n,
                  ],
                  exactPosition: t.exactPosition,
                  exactDuration: t.exactDuration,
                  tupletId: t.tupletId,
                  tupletBaseDuration: t.tupletBaseDuration,
                  isContinuation: t.isContinuation,
                  tieToNext: t.tieToNext,
                  isMeasureRest: t.isMeasureRest,
                  isSpacer: t.isSpacer,
                  restSourceIds: t.restSourceIds,
                ),
            ]),
          ),
      ]),
    );
  }

  /// Regional tuplets are musical spans, not permanent instrument voices.
  /// Sequential and aligned compatible groups can use the ordinary voice plan.
  /// Only concurrent incompatible material requires the separate-lane path.
  static bool _requiresIndependentLanes(Measure bar, StaffVoicing mode) {
    final groups = bar.notation.tuplets
        .where((g) => g.localGrid || g.independent)
        .toList();
    if (groups.isEmpty) return false;
    bool owns(TupletHint g, DrumNote n) =>
        g.includes(n) && g.contains(n.musicalPosition);
    for (var profile = 0; profile < mode.voiceCount; profile++) {
      final notes = bar.notes
          .where(
            (n) => mode.voiceOf(DrumKit.requireById(n.instrumentId)) == profile,
          )
          .toList();
      final relevant = groups
          .where((g) => notes.any((n) => owns(g, n)))
          .toList();
      for (var i = 0; i < relevant.length; i++) {
        final g = relevant[i];
        if (notes.any((n) => g.contains(n.musicalPosition) && !owns(g, n))) {
          // A compatible coincident group on another instrument is still the
          // same rhythmic layer; ordinary or differently grouped hits are not.
          final foreign = notes.where(
            (n) => g.contains(n.musicalPosition) && !owns(g, n),
          );
          if (foreign.any(
            (n) => !relevant.any(
              (h) =>
                  h.start == g.start &&
                  h.end == g.end &&
                  h.actualCount == g.actualCount &&
                  h.normalCount == g.normalCount &&
                  owns(h, n),
            ),
          )) {
            return true;
          }
        }
        for (final h in relevant.skip(i + 1)) {
          if (g.start.compareTo(h.end) < 0 &&
              g.end.compareTo(h.start) > 0 &&
              !(g.start == h.start &&
                  g.end == h.end &&
                  g.actualCount == h.actualCount &&
                  g.normalCount == h.normalCount)) {
            return true;
          }
        }
      }
    }
    // Empty legacy local groups still need their explicit rest plan.
    return bar.notes.isEmpty && groups.any((g) => g.localGrid);
  }

  static NotationPlan _buildPlan(
    Measure bar,
    StaffVoicing mode, {
    bool partition = true,
  }) {
    // Explicit local regions own only their instruments. Separate incompatible
    // scopes before voice allocation; legacy 3:2 analysis stays unchanged.
    final sourceVoices = mode == StaffVoicing.linear && _hasSourceVoices(bar);
    if (!sourceVoices && partition && _requiresIndependentLanes(bar, mode)) {
      final noteBuckets = <String, List<DrumNote>>{};
      final restBuckets = <String, List<StaffRest>>{};
      final instrumentBuckets = <String, Set<String>>{};
      String signature(String instrument, DrumNote? note) => [
        for (var i = 0; i < bar.notation.tuplets.length; i++)
          if ((bar.notation.tuplets[i].localGrid ||
                  bar.notation.tuplets[i].independent) &&
              (note != null
                  ? bar.notation.tuplets[i].includes(note)
                  : bar.notation.tuplets[i].memberIds.isEmpty &&
                        (bar.notation.tuplets[i].instruments.isEmpty ||
                            bar.notation.tuplets[i].instruments.contains(
                              instrument,
                            ))))
            i,
      ].join(',');
      final orderedNotes = [...bar.notes]
        ..sort((a, b) {
          final instrument = a.instrumentId.compareTo(b.instrumentId);
          return instrument != 0
              ? instrument
              : a.musicalPosition.compareTo(b.musicalPosition);
        });
      for (final note in orderedNotes) {
        final key = signature(note.instrumentId, note);
        (noteBuckets[key] ??= []).add(note);
        (instrumentBuckets[key] ??= {}).add(note.instrumentId);
      }
      for (final rest in bar.rests) {
        final key = signature(rest.instrumentId, null);
        (restBuckets[key] ??= []).add(rest);
        (instrumentBuckets[key] ??= {}).add(rest.instrumentId);
      }
      for (final group in bar.notation.tuplets.where((g) => g.localGrid)) {
        for (final id in group.instruments) {
          (instrumentBuckets[signature(id, null)] ??= {}).add(id);
        }
      }
      final plans = <NotationPlan>[];
      for (final entry in instrumentBuckets.entries) {
        final ids = entry.value;
        final indices = entry.key.isEmpty
            ? <int>{}
            : entry.key.split(',').map(int.parse).toSet();
        final hints = [
          for (var i = 0; i < bar.notation.tuplets.length; i++)
            if (indices.contains(i) ||
                (!(bar.notation.tuplets[i].localGrid ||
                        bar.notation.tuplets[i].independent) &&
                    (bar.notation.tuplets[i].instruments.isEmpty ||
                        bar.notation.tuplets[i].instruments.any(ids.contains))))
              bar.notation.tuplets[i],
        ];
        final notes = noteBuckets[entry.key] ?? <DrumNote>[];
        final rests = restBuckets[entry.key] ?? <StaffRest>[];
        if (notes.isEmpty && rests.isEmpty && hints.isEmpty) continue;
        plans.add(
          _buildPlan(
            bar.copyWith(
              notes: notes,
              rests: rests,
              notation: bar.notation.copyWith(tuplets: hints),
            ),
            mode,
            partition: false,
          ),
        );
      }
      final voices = <NotationVoice>[];
      for (var profile = 0; profile < mode.voiceCount; profile++) {
        for (final v
            in plans
                .expand((p) => p.voices)
                .where((v) => v.profileVoice == profile)) {
          final level = voices
              .where((old) => old.profileVoice == v.profileVoice)
              .length;
          final onsets = v.tokens.where((t) => !t.isRest).toList();
          final starts = [
            ...onsets.map((t) => t.position),
            ...v.tuplets.map((g) => g.start),
          ]..sort();
          final ends = [
            ...onsets.map((t) => t.position + t.length),
            ...v.tuplets.map((g) => g.end),
          ]..sort();
          final tokens = level == 0 || starts.isEmpty
              ? v.tokens
              : <StaffToken>[
                  for (final t in v.tokens)
                    if (t.isRest &&
                        t.restSourceIds.isEmpty &&
                        ((t.position + t.length).compareTo(starts.first) <= 0 ||
                            t.position.compareTo(ends.last) >= 0))
                      StaffToken(
                        t.tick,
                        t.duration,
                        t.notes,
                        exactPosition: t.position,
                        exactDuration: t.length,
                        tupletId: t.tupletId,
                        tupletBaseDuration: t.tupletBaseDuration,
                        isSpacer: true,
                      )
                    else
                      t,
                ];
          voices.add(
            NotationVoice(
              index: voices.length,
              profileVoice: v.profileVoice,
              lane: level,
              engravingLevel: level,
              tokens: List.unmodifiable(tokens),
              tuplets: v.tuplets,
              beams: v.beams,
              resolvedDirections: v.resolvedDirections,
            ),
          );
        }
      }
      if (voices.isNotEmpty) {
        return NotationPlan(
          meter: NotationMeter(bar.timeSignature, bar.notation),
          voices: List.unmodifiable(voices),
          accents: [for (final p in plans) ...p.accents],
          hairpins: [for (final p in plans) ...p.hairpins],
        );
      }
    }
    final meter = NotationMeter(bar.timeSignature, bar.notation);
    final voices = <NotationVoice>[];
    final syncopatedTripletEnding = _hasFirstBeatTripletEnding(bar);
    int noteVoice(DrumNote note) => sourceVoices
        ? note.importedVoice ?? 0
        : mode.voiceOf(DrumKit.requireById(note.instrumentId));
    int restVoice(StaffRest rest) => sourceVoices
        ? bar.notation.importedRestVoices[NotationSettings.enteredRestKey(
                rest.instrumentId,
                rest.tick,
                rest.durationTicks,
              )] ??
              0
        : mode.voiceOf(DrumKit.requireById(rest.instrumentId));
    final profiles = sourceVoices ? 4 : mode.voiceCount;
    for (var profile = 0; profile < profiles; profile++) {
      final notes = bar.notes.where((n) => noteVoice(n) == profile).toList()
        ..sort((a, b) {
          final time = a.musicalPosition.compareTo(b.musicalPosition);
          if (time != 0) return time;
          final instrument = a.instrumentId.compareTo(b.instrumentId);
          return instrument != 0 ? instrument : a.id.compareTo(b.id);
        });
      final rests = bar.rests.where((r) => restVoice(r) == profile).toList();
      final emptyHints = bar.notation.tuplets
          .where(
            (g) =>
                g.localGrid &&
                !bar.notes.any(
                  (n) =>
                      g.instruments.isEmpty ||
                      g.instruments.contains(n.instrumentId),
                ) &&
                (g.instruments.isEmpty
                    ? profile == 0
                    : mode.voiceOf(DrumKit.requireById(g.instruments.first)) ==
                          profile),
          )
          .toList();
      if (notes.isEmpty && rests.isEmpty && emptyHints.isEmpty) continue;
      final tuplets = _tuplets(
        bar,
        notes,
        rests,
        profile,
        emptyHints: emptyHints,
      );
      final attacks = <MusicalPosition, List<DrumNote>>{};
      for (final n in notes) {
        (attacks[n.musicalPosition] ??= []).add(n);
      }
      final onsets = attacks.keys.toList()..sort();
      final events = <_NotationEvent>[];
      for (var i = 0; i < onsets.length; i++) {
        final onset = onsets[i];
        var next = i + 1 < onsets.length
            ? onsets[i + 1]
            : MusicalPosition.fromTicks(bar.lengthTicks);
        // An entered rest is musical intent, not an inferred gap to fill.
        for (final rest in bar.rests) {
          final restStart = MusicalPosition.fromTicks(rest.tick);
          // A common attack must not acquire different automatic lengths just
          // because the next authored rest belongs to one of its profiles.
          // Unrelated voices and explicit note/roll values remain independent.
          if (!rests.contains(rest) &&
              !bar.notes.any(
                (n) =>
                    n.musicalPosition == onset &&
                    noteVoice(n) == restVoice(rest),
              )) {
            continue;
          }
          if (restStart.compareTo(onset) > 0) next = _min(next, restStart);
        }
        var inferredEnd = _inferredEnd(
          onset,
          next,
          meter,
          tuplets,
          syncopatedTripletEnding: syncopatedTripletEnding,
        );
        // Explicit regions preserve the rhythm entered on their local grid.
        // Read stored musical gates, never the current grid subdivision.
        if (_groupAt(onset, tuplets)?.independent == true) {
          for (final n in attacks[onset]!) {
            inferredEnd = _min(inferredEnd, onset + n.musicalDuration);
          }
        }
        // An inferred percussion value can follow a shorter explicit chord
        // member. It must not manufacture a second, oppositely stemmed voice
        // solely because the other member was edited in the duration dock.
        // Longer or mutually different fixed values still need separate lanes.
        for (final n in attacks[onset]!) {
          if (n.durationIsExplicit || n.roll != null) {
            inferredEnd = _min(inferredEnd, onset + n.musicalDuration);
          }
        }
        final groups =
            <
              ({MusicalPosition end, int rollDensity, RollKind? rollKind}),
              List<DrumNote>
            >{};
        for (final n in attacks[onset]!) {
          final explicit = n.durationIsExplicit || n.roll != null;
          final end = explicit ? onset + n.musicalDuration : inferredEnd;
          // A shared stem would imply the same tremolo for every chord member.
          // Keep different densities (including a single ordinary hit) separate.
          (groups[(
                    end: end,
                    rollDensity: n.roll?.slashes ?? 0,
                    rollKind: n.roll?.kind,
                  )] ??=
                  [])
              .add(n);
        }
        for (final entry in groups.entries) {
          events.add(
            _NotationEvent(
              onset,
              entry.key.end,
              List.unmodifiable(entry.value),
              sustained: entry.value.any(
                (n) => n.durationIsExplicit || n.roll != null,
              ),
            ),
          );
        }
      }
      for (final rest in rests) {
        // Old/imported files can contain a rest and an attack on the same
        // instrument. Notes own their occupied interval. Preserve the silent
        // pieces, the original data, and rests belonging to other instruments.
        var spans = [
          (
            MusicalPosition.fromTicks(rest.tick),
            MusicalPosition.fromTicks(rest.tick + rest.durationTicks),
          ),
        ];
        for (final event in events.where(
          (e) => e.notes.any((n) => n.instrumentId == rest.instrumentId),
        )) {
          // Returning a hit to inferred writing must not resurrect a stale
          // rest inside its stored event interval (nt.ost: kick 0..720,
          // overlapping saved rest 0..480, even in Linear's shorter spelling).
          final occupiedEnd = event.notes
              .where((n) => n.instrumentId == rest.instrumentId)
              .map((n) => n.musicalEnd)
              .fold(event.end, (a, b) => a.compareTo(b) >= 0 ? a : b);
          final next = <(MusicalPosition, MusicalPosition)>[];
          for (final (start, end) in spans) {
            if (occupiedEnd.compareTo(start) <= 0 ||
                event.start.compareTo(end) >= 0) {
              next.add((start, end));
              continue;
            }
            if (start.compareTo(event.start) < 0) {
              next.add((start, event.start));
            }
            if (occupiedEnd.compareTo(end) < 0) next.add((occupiedEnd, end));
          }
          spans = next;
        }
        for (final (start, end) in spans) {
          final duplicate = events.indexWhere(
            (event) =>
                event.notes.isEmpty && event.start == start && event.end == end,
          );
          if (duplicate < 0) {
            events.add(
              _NotationEvent(
                start,
                end,
                const [],
                sustained: true,
                restSourceIds: {rest.id},
              ),
            );
          } else {
            final old = events[duplicate];
            events[duplicate] = _NotationEvent(
              start,
              end,
              const [],
              sustained: true,
              restSourceIds: {...old.restSourceIds, rest.id},
            );
          }
        }
      }
      events.sort((a, b) {
        final c = a.start.compareTo(b.start);
        return c != 0 ? c : b.end.compareTo(a.end);
      });
      final lanes = <List<_NotationEvent>>[];
      if (events.isEmpty && emptyHints.isNotEmpty) lanes.add([]);
      for (final event in events) {
        final lane = lanes.indexWhere(
          (l) => l.last.end.compareTo(event.start) <= 0,
        );
        if (lane < 0) {
          lanes.add([event]);
        } else {
          lanes[lane].add(event);
        }
      }
      for (var lane = 0; lane < lanes.length; lane++) {
        final tokens = <StaffToken>[];
        var cursor = _zero;
        for (final event in lanes[lane]) {
          if (cursor.compareTo(event.start) < 0) {
            if (lane > 0 && tokens.isEmpty) {
              tokens.add(
                StaffToken(
                  cursor.approximateTicks.round(),
                  (event.start - cursor).approximateTicks.round(),
                  const [],
                  exactPosition: cursor,
                  exactDuration: event.start - cursor,
                  isSpacer: true,
                ),
              );
            } else {
              tokens.addAll(
                _spell(cursor, event.start, const [], meter, tuplets),
              );
            }
          }
          tokens.addAll(
            _spell(
              event.start,
              event.end,
              event.notes,
              meter,
              tuplets,
              sustained: event.sustained,
              restSourceIds: event.restSourceIds,
              restStaffOffset:
                  rests
                      .where((rest) => event.restSourceIds.contains(rest.id))
                      .map(
                        (rest) =>
                            bar
                                .notation
                                .enteredRestStaffOffsets[NotationSettings.enteredRestKey(
                              rest.instrumentId,
                              rest.tick,
                              rest.durationTicks,
                            )] ??
                            0,
                      )
                      .firstOrNull ??
                  0,
            ),
          );
          cursor = event.end;
        }
        final end = MusicalPosition.fromTicks(bar.lengthTicks);
        if (cursor.compareTo(end) < 0) {
          if (lane > 0) {
            tokens.add(
              StaffToken(
                cursor.approximateTicks.round(),
                (end - cursor).approximateTicks.round(),
                const [],
                exactPosition: cursor,
                exactDuration: end - cursor,
                isSpacer: true,
              ),
            );
          } else {
            tokens.addAll(_spell(cursor, end, const [], meter, tuplets));
          }
        }
        // Entered rests and inferred silence can meet at an arbitrary editor
        // boundary. Spell the continuous silent span once, without changing
        // the saved rests or moving either neighbouring attack.
        final compact = <StaffToken>[];
        for (var i = 0; i < tokens.length; i++) {
          final first = tokens[i];
          if (!first.isRest ||
              first.isSpacer ||
              first.restSourceIds.isNotEmpty) {
            compact.add(first);
            continue;
          }
          var restEnd = first.position + first.length;
          var last = i;
          while (last + 1 < tokens.length &&
              tokens[last + 1].isRest &&
              !tokens[last + 1].isSpacer &&
              tokens[last + 1].restSourceIds.isEmpty &&
              tokens[last + 1].position == restEnd) {
            last++;
            restEnd = tokens[last].position + tokens[last].length;
          }
          compact.addAll(
            last == i
                ? [first]
                : _spell(first.position, restEnd, const [], meter, tuplets),
          );
          i = last;
        }
        final activeTuplets = tuplets
            .where((g) => tokens.any((t) => t.tupletId == g.id))
            .toList();
        final links = beamPlan(compact, bar.timeSignature, meter: meter);
        final manualLinear =
            mode == StaffVoicing.linear &&
            compact.any(
              (t) => t.notes.any((n) => n.linearStemDirection != null),
            );
        final splitImported =
            mode != StaffVoicing.linear &&
            notes.any((note) => note.importedVoice != null);
        final baseline = manualLinear || splitImported
            ? stemDirections(
                compact,
                links,
                defaultUp: profile == 0,
                useImportedDirections: !splitImported,
              )
            : null;
        final directions = baseline == null
            ? null
            : <bool>[
                for (var i = 0; i < compact.length; i++)
                  manualLinear
                      ? _linearDirection(compact[i], baseline[i], profile == 0)
                      : baseline[i],
              ];
        // Only manual Linear engraving partitions existing beams. Musical
        // tokens, spelling, rests, ties and the other voicings stay unchanged.
        final drawnLinks = directions == null
            ? links
            : <StaffBeamLink>[
                for (var i = 0; i < compact.length; i++)
                  StaffBeamLink(
                    backward: i > 0 && directions[i] == directions[i - 1]
                        ? links[i].backward
                        : 0,
                    forward:
                        i + 1 < compact.length &&
                            directions[i] == directions[i + 1]
                        ? links[i].forward
                        : 0,
                  ),
              ];
        voices.add(
          NotationVoice(
            index: voices.length,
            profileVoice: profile,
            lane: lane,
            tokens: List.unmodifiable(compact),
            tuplets: List.unmodifiable(activeTuplets),
            beams: List.unmodifiable(drawnLinks),
            resolvedDirections: directions == null
                ? null
                : List.unmodifiable(directions),
          ),
        );
      }
    }
    if (voices.isEmpty) {
      voices.add(
        NotationVoice(
          index: 0,
          profileVoice: 0,
          tokens: [
            StaffToken(0, bar.lengthTicks, const [], isMeasureRest: true),
          ],
          tuplets: const [],
          beams: const [StaffBeamLink(forward: 0, backward: 0)],
        ),
      );
    }
    final accented = <MusicalPosition, List<DrumNote>>{};
    for (final note in bar.notes) {
      if (note.articulation == NoteArticulation.accent &&
          DrumKit.requireById(note.instrumentId).supportsAccent) {
        (accented[note.musicalPosition] ??= []).add(note);
      }
    }
    final hairpins =
        <({MusicalPosition start, MusicalPosition end, bool crescendo})>[];
    final Map<String, List<DrumNote>> dynamicGroups =
        <String, List<DrumNote>>{};
    for (final DrumNote note in bar.notes) {
      if (note.dynamicMark == DynamicMark.none) continue;
      final String key = note.dynamicGroupId == null
          ? 'legacy:${note.dynamicMark.name}'
          : 'group:${note.dynamicGroupId}';
      dynamicGroups.putIfAbsent(key, () => <DrumNote>[]).add(note);
    }
    for (final List<DrumNote> marked in dynamicGroups.values) {
      marked.sort((a, b) => a.musicalPosition.compareTo(b.musicalPosition));
      if (marked.length > 1) {
        hairpins.add((
          start: marked.first.musicalPosition,
          end: marked.last.musicalPosition,
          crescendo: marked.first.dynamicMark == DynamicMark.crescendo,
        ));
      }
    }
    return NotationPlan(
      meter: meter,
      voices: List.unmodifiable(voices),
      accents: List.unmodifiable([
        for (final e in accented.entries)
          (position: e.key, marcato: e.value.any((n) => n.velocity >= 127)),
      ]),
      hairpins: List.unmodifiable(hairpins),
    );
  }

  static List<NotationTuplet> _tuplets(
    Measure bar,
    List<DrumNote> notes,
    List<StaffRest> rests,
    int voice, {
    List<TupletHint> emptyHints = const [],
  }) {
    final result = <NotationTuplet>[];
    void add(
      MusicalPosition start,
      int base, {
      int actual = 3,
      int normal = 2,
      bool independent = false,
    }) {
      final end = start + MusicalPosition.fromTicks(base * normal);
      // Different instrument scopes can describe one aligned rhythmic group.
      if (result.any(
        (g) =>
            g.start == start &&
            g.end == end &&
            g.baseDuration == base &&
            g.actualCount == actual &&
            g.normalCount == normal,
      )) {
        return;
      }
      result.add(
        NotationTuplet(
          id: '$voice:${start.numerator}/${start.denominator}:$base${actual == 3 && normal == 2 ? '' : ':$actual:$normal'}',
          start: start,
          end: end,
          baseDuration: base,
          actualCount: actual,
          normalCount: normal,
          independent: independent,
          sourceIds: Set.unmodifiable(
            notes
                .where(
                  (n) =>
                      n.musicalPosition.compareTo(start) >= 0 &&
                      n.musicalPosition.compareTo(end) < 0,
                )
                .map((n) => n.id),
          ),
        ),
      );
    }

    for (final hint in bar.notation.tuplets) {
      if ((hint.instruments.isNotEmpty || hint.memberIds.isNotEmpty) &&
          !notes.any(
            (n) => hint.contains(n.musicalPosition) && hint.includes(n),
          ) &&
          !emptyHints.contains(hint)) {
        continue;
      }
      add(
        hint.start,
        hint.baseDuration,
        actual: hint.actualCount,
        normal: hint.normalCount,
        independent: hint.localGrid || hint.independent,
      );
    }
    if (bar.notation.detectTuplets) {
      final positions = {
        ...notes.map((n) => n.musicalPosition),
        ...rests.map((r) => MusicalPosition.fromTicks(r.tick)),
      };
      final exactBoundaries = <MusicalPosition>{
        ...positions,
        ...notes.where((n) => n.durationIsExplicit).map((n) => n.musicalEnd),
        ...rests.map(
          (r) => MusicalPosition.fromTicks(r.tick + r.durationTicks),
        ),
      };
      // A fixed triplet value is evidence even without three triplet attacks.
      // Legacy files can contain e.g. an explicit 160-tick hit at zero followed
      // by straight attacks at 240. Binary spelling must not turn that hit into
      // tied 120+30+10 fragments. Use the smallest compatible local 3:2 span;
      // retain exact timing and leave explicit hints in control.
      void addFixedValueGroups() {
        for (final note in notes.where((n) => n.durationIsExplicit)) {
          final duration = note.musicalDuration;
          final written = (duration * 3).dividedBy(2);
          if ((duration.isWholeTick &&
                  NoteDuration.isSupported(duration.wholeTicks)) ||
              !written.isWholeTick ||
              !NoteDuration.isSupported(written.wholeTicks)) {
            continue;
          }
          for (final base in [60, 120, 240, 480, 960]) {
            final span = MusicalPosition.fromTicks(base * 2);
            final spanIndex =
                (BigInt.from(note.musicalPosition.numerator) ~/
                        (BigInt.from(note.musicalPosition.denominator) *
                            BigInt.from(base * 2)))
                    .toInt();
            final start = span * spanIndex;
            final end = start + span;
            final unit = span.dividedBy(3);
            if (note.musicalEnd.compareTo(end) > 0 ||
                end.compareTo(MusicalPosition.fromTicks(bar.lengthTicks)) > 0 ||
                !_multiple(note.musicalPosition - start, unit) ||
                !_multiple(duration, unit) ||
                result.any(
                  (g) =>
                      g.start.compareTo(end) < 0 && g.end.compareTo(start) > 0,
                )) {
              continue;
            }
            final boundaries = exactBoundaries.where(
              (p) => p.compareTo(start) >= 0 && p.compareTo(end) < 0,
            );
            if (boundaries.any((p) => !_multiple(p - start, unit))) continue;
            add(start, base);
            break;
          }
        }
      }

      for (final base in [960, 480, 240, 120, 60]) {
        final span = base * 2;
        final unit = MusicalPosition.fromTicks(span).dividedBy(3);
        final binary = MusicalPosition.fromTicks(base);
        for (var start = 0; start + span <= bar.lengthTicks; start += span) {
          final a = MusicalPosition.fromTicks(start),
              b = MusicalPosition.fromTicks(start + span);
          if (result.any(
            (g) => g.start.compareTo(b) < 0 && g.end.compareTo(a) > 0,
          )) {
            continue;
          }
          final inside = positions
              .where((p) => p.compareTo(a) >= 0 && p.compareTo(b) < 0)
              .toList();
          final uniform = inside.every((p) => _multiple(p - a, unit));
          final halfUnit = unit.dividedBy(2);
          // A triplet beat can itself be divided into two written values.
          // Prefer the broader group only when all three primary beats are
          // represented and some, but not all, are subdivided. Six uniform
          // eighth triplets must remain two groups, not one oversized tuplet.
          final dividedBeats = [
            for (var beat = 0; beat < 3; beat++)
              inside.contains(a + unit * beat + halfUnit),
          ];
          final mixed =
              inside.every((p) => _multiple(p - a, halfUnit)) &&
              [for (var beat = 0; beat < 3; beat++) a + unit * beat]
                  .every(inside.contains) &&
              dividedBeats.contains(true) &&
              dividedBeats.contains(false);
          if (inside.isEmpty ||
              (!uniform && !mixed) ||
              !inside.any((p) => !_multiple(p - a, binary))) {
            continue;
          }
          // Explicit binary durations are evidence against automatic triplets.
          if (notes.any(
            (n) =>
                n.durationIsExplicit &&
                inside.contains(n.musicalPosition) &&
                !_multiple(n.musicalDuration, mixed ? halfUnit : unit),
          )) {
            continue;
          }
          add(a, base);
        }
      }
      // Recognised attack groups take precedence over a sparse fixed value.
      // Three explicit 160-tick hits must remain one ordinary 480-tick triplet.
      addFixedValueGroups();
    }
    return result..sort((a, b) => a.start.compareTo(b.start));
  }

  static NotationTuplet? _groupAt(
    MusicalPosition p,
    List<NotationTuplet> groups,
  ) => groups
      .where((g) => p.compareTo(g.start) >= 0 && p.compareTo(g.end) < 0)
      .firstOrNull;
  static bool _hasFirstBeatTripletEnding(Measure bar) {
    if (bar.timeSignature.numerator != 4 ||
        bar.timeSignature.denominator != 4) {
      return false;
    }
    const eighth = MusicalTime.ticksPerQuarterNote ~/ 2;
    const triplet = eighth ~/ 3;
    const ticks = [0, triplet, 2 * triplet, eighth];
    final parts = <String, Set<int>>{};
    for (final note in bar.notes) {
      final p = note.musicalPosition;
      if (p.isWholeTick && ticks.contains(p.wholeTicks)) {
        (parts[note.instrumentId] ??= {}).add(p.wholeTicks);
      }
    }
    return parts.entries.any(
      (entry) =>
          entry.value.length == ticks.length &&
          (bar.notation.detectTuplets ||
              bar.notation.tuplets.any(
                (hint) =>
                    hint.start == _zero &&
                    hint.baseDuration == eighth ~/ 2 &&
                    hint.actualCount == 3 &&
                    hint.normalCount == 2 &&
                    (hint.instruments.isEmpty ||
                        hint.instruments.contains(entry.key)),
              )),
    );
  }

  static MusicalPosition _inferredEnd(
    MusicalPosition start,
    MusicalPosition next,
    NotationMeter meter,
    List<NotationTuplet> groups, {
    required bool syncopatedTripletEnding,
  }) {
    final limit = _limit(start, next, meter, groups);
    final group = _groupAt(start, groups);
    if (group != null) return start + _min(group.unit, limit - start);
    // In common time, a sixteenth triplet on the first half-beat can
    // resolve into a syncopated quarter and an eighth rest before beat three.
    const quarter = MusicalTime.ticksPerQuarterNote;
    if (syncopatedTripletEnding &&
        start == MusicalPosition.fromTicks(quarter ~/ 2) &&
        limit.compareTo(MusicalPosition.fromTicks(2 * quarter)) >= 0) {
      return start + MusicalPosition.fromTicks(quarter);
    }
    return start + _value(start, limit - start, meter, groups, isRest: false);
  }

  static MusicalPosition _limit(
    MusicalPosition p,
    MusicalPosition end,
    NotationMeter meter,
    List<NotationTuplet> groups,
  ) {
    final g = _groupAt(p, groups);
    if (g != null) return _min(end, g.end);
    var limit = end;
    for (final group in groups) {
      if (group.start.compareTo(p) > 0) limit = _min(limit, group.start);
    }
    return limit;
  }

  static MusicalPosition _value(
    MusicalPosition start,
    MusicalPosition remaining,
    NotationMeter meter,
    List<NotationTuplet> groups, {
    required bool isRest,
    bool allowLongNotes = false,
    bool allowDottedCrossings = false,
  }) {
    final g = _groupAt(start, groups);
    if (g != null) {
      // One explicit group, including its silent slots, owns tuplet spelling.
      for (final multiple
          in (g.actualCount == 3 && g.normalCount == 2 ? [3, 2, 1] : <int>[])) {
        final value = g.unit * multiple;
        if (value.compareTo(remaining) <= 0 &&
            _multiple(start - g.start, value)) {
          return value;
        }
      }
      // Finer local subdivisions keep the same ratio, with ordinary written
      // values. Never round a septuplet interval into binary notation crumbs.
      for (final written in _binaryValues) {
        final value = MusicalPosition.fromTicks(written * g.normalCount)
            .dividedBy(g.actualCount);
        if (value.compareTo(remaining) <= 0 &&
            _multiple(start - g.start, isRest ? value : value.dividedBy(2))) {
          return value;
        }
      }
      return remaining;
    }
    for (final value in _binaryValues) {
      if (!isRest &&
          !allowLongNotes &&
          (value > 1440 ||
              (value == 1440 &&
                  remaining.compareTo(MusicalPosition.fromTicks(1440)) > 0))) {
        continue;
      }
      final v = MusicalPosition.fromTicks(value);
      if (v.compareTo(remaining) > 0) continue;
      final dotted = NoteDuration.isDotted(value);
      final base = MusicalPosition.fromTicks(dotted ? value * 2 ~/ 3 : value);
      final groupStart = meter.boundaries[meter.groupAt(start)];
      // Notes may begin halfway through their written base value: an eighth
      // on the second sixteenth is a normal syncopation, not a dotted
      // sixteenth followed by a rest. Metric crossings are still checked
      // below. Undotted rests can also span a weak subdivision within a group:
      // two sixteenth rests need not be separate symbols for one eighth of silence.
      final alignment = isRest && dotted ? base : base.dividedBy(2);
      if (!_multiple(start - groupStart, alignment)) continue;
      // A dotted rest on an odd subdivision can leave a smaller odd tail,
      // which greedily repeats down to 64ths/128ths. Use the parent pulse
      // for dotted rests (e.g. 32nd + 16th instead of dotted 32nd + crumbs).
      if (isRest && dotted && !_multiple(start - groupStart, base * 2)) {
        continue;
      }
      final end = start + v;
      final crosses = meter.boundaries.any(
        (b) => b.compareTo(start) > 0 && b.compareTo(end) < 0,
      );
      // Long aligned rests are readable; off-beat attacks expose the beat.
      if (isRest && dotted && crosses) continue;
      if (crosses &&
          !((isRest || allowLongNotes) && !dotted && _multiple(start, v)) &&
          !(allowDottedCrossings &&
              dotted &&
              v == remaining &&
              _multiple(start, base)) &&
          !(meter.isBoundary(start) && value <= 1440)) {
        continue;
      }
      return v;
    }
    final boundary = meter.nextBoundary(start);
    return _min(remaining, boundary - start);
  }

  /// Minimise a complete binary silent interval rather than greedily choosing
  /// its next symbol. Offbeat alignment is a preference; crossing a saved
  /// metric group remains constrained. The result is cached with NotationPlan.
  static List<int>? _compactRestValues(
    MusicalPosition start,
    MusicalPosition end,
    NotationMeter meter,
  ) {
    if (!start.isWholeTick || !end.isWholeTick) return null;
    final from = start.wholeTicks, length = end.wholeTicks - from;
    if (length <= 0 || length % 30 != 0) return null;
    final steps = length ~/ 30;
    final count = List<int>.filled(steps + 1, 1 << 30);
    final penalty = List<int>.filled(steps + 1, 1 << 30);
    final dots = List<int>.filled(steps + 1, 1 << 30);
    final choice = List<int>.filled(steps, 0);
    final boundaries = meter.boundaries.map((p) => p.wholeTicks).toList();
    count[steps] = penalty[steps] = dots[steps] = 0;
    int splitPenalty(int tick) {
      if (tick == end.wholeTicks || boundaries.contains(tick)) return 0;
      final groupStart = boundaries.lastWhere((b) => b <= tick);
      final offset = tick - groupStart;
      var unit = meter.signature.denominatorUnitTicks;
      for (var depth = 0; depth < 8; depth++, unit = unit ~/ 2) {
        if (unit > 0 && offset % unit == 0) return depth;
      }
      return 8;
    }

    for (var i = steps - 1; i >= 0; i--) {
      final tick = from + i * 30;
      for (final value in _binaryValues) {
        final next = i + value ~/ 30;
        if (next > steps || count[next] == 1 << 30) continue;
        final finish = tick + value;
        final dotted = NoteDuration.isDotted(value);
        final crosses = boundaries.any((b) => b > tick && b < finish);
        if (crosses && (dotted || tick % value != 0)) continue;
        final candidateCount = count[next] + 1;
        final candidatePenalty = penalty[next] + splitPenalty(finish);
        final candidateDots = dots[next] + (dotted ? 1 : 0);
        if (candidateCount < count[i] ||
            (candidateCount == count[i] &&
                (candidatePenalty < penalty[i] ||
                    (candidatePenalty == penalty[i] &&
                        candidateDots < dots[i])))) {
          count[i] = candidateCount;
          penalty[i] = candidatePenalty;
          dots[i] = candidateDots;
          choice[i] = value;
        }
      }
    }
    if (choice[0] == 0) return null;
    final result = <int>[];
    for (var i = 0; i < steps;) {
      final value = choice[i];
      result.add(value);
      i += value ~/ 30;
    }
    return result;
  }

  static List<StaffToken> _spell(
    MusicalPosition start,
    MusicalPosition end,
    List<DrumNote> notes,
    NotationMeter meter,
    List<NotationTuplet> groups, {
    bool sustained = false,
    Set<String> restSourceIds = const {},
    int restStaffOffset = 0,
  }) {
    if (restSourceIds.isNotEmpty || notes.isNotEmpty) {
      final group = _groupAt(start, groups);
      final length = end - start;
      final written = group == null
          ? length
          : (length * group.actualCount).dividedBy(group.normalCount);
      final sameContext = group != null
          ? end.compareTo(group.end) <= 0
          : !groups.any(
              (g) => g.start.compareTo(end) < 0 && g.end.compareTo(start) > 0,
            );
      if (sameContext &&
          written.isWholeTick &&
          NoteDuration.isSupported(written.wholeTicks)) {
        return [
          StaffToken(
            start.approximateTicks.round(),
            length.approximateTicks.round(),
            notes,
            exactPosition: start,
            exactDuration: length,
            tupletId: group?.id,
            tupletBaseDuration: group == null ? null : written.wholeTicks,
            restSourceIds: Set.unmodifiable(restSourceIds),
            staffOffset: restStaffOffset,
          ),
        ];
      }
    }
    final result = <StaffToken>[];
    var p = start;
    while (p.compareTo(end) < 0) {
      final limit = _limit(p, end, meter, groups);
      if (notes.isEmpty && _groupAt(p, groups) == null) {
        final compact = _compactRestValues(p, limit, meter);
        if (compact != null) {
          for (final ticks in compact) {
            final value = MusicalPosition.fromTicks(ticks);
            result.add(
              StaffToken(
                p.wholeTicks,
                ticks,
                const [],
                exactPosition: p,
                exactDuration: value,
                restSourceIds: restSourceIds,
                staffOffset: restStaffOffset,
              ),
            );
            p = p + value;
          }
          continue;
        }
      }
      final value = _value(
        p,
        limit - p,
        meter,
        groups,
        isRest: notes.isEmpty,
        allowLongNotes: sustained,
        allowDottedCrossings:
            sustained &&
            p == start &&
            (end - start).isWholeTick &&
            NoteDuration.isDotted((end - start).wholeTicks),
      );
      final g = _groupAt(p, groups);
      final next = p + value;
      final isFirst = p == start;
      final writtenBase = g == null
          ? null
          : (value * g.actualCount)
                .dividedBy(g.normalCount)
                .approximateTicks
                .round();
      result.add(
        StaffToken(
          p.approximateTicks.round(),
          value.approximateTicks.round(),
          notes,
          exactPosition: p,
          exactDuration: value,
          restSourceIds: restSourceIds,
          staffOffset: restStaffOffset,
          tupletId: g?.id,
          tupletBaseDuration: writtenBase,
          isContinuation: notes.isNotEmpty && !isFirst,
          tieToNext: notes.isNotEmpty && sustained && next.compareTo(end) < 0,
        ),
      );
      p = next;
    }
    return result;
  }

  static List<StaffToken> engraved(Measure bar, StaffVoicing mode, int voice) {
    final matching = plan(
      bar,
      mode,
    ).voices.where((v) => v.profileVoice == voice).toList();
    if (matching.isEmpty) {
      return [StaffToken(0, bar.lengthTicks, const [], isMeasureRest: true)];
    }
    return matching.first.tokens;
  }

  static Map<String, MusicalPosition> engravedNoteEndPositions(
    Measure bar,
    StaffVoicing mode,
  ) {
    final ends = <String, MusicalPosition>{};
    for (final voice in plan(bar, mode).voices) {
      for (final t in voice.tokens) {
        for (final n in t.notes) {
          final end = t.position + t.length;
          if (ends[n.id] == null || end.compareTo(ends[n.id]!) > 0) {
            ends[n.id] = end;
          }
        }
      }
    }
    return Map.unmodifiable(ends);
  }

  static Map<String, int> engravedNoteEndTicks(
    Measure bar,
    StaffVoicing mode,
  ) => {
    for (final e in engravedNoteEndPositions(bar, mode).entries)
      e.key: e.value.approximateTicks.round(),
  };

  static bool _linearDirection(
    StaffToken token,
    bool baseline,
    bool defaultUp,
  ) {
    final overrides = token.notes
        .map((n) => n.linearStemDirection)
        .whereType<StemDirection>()
        .toSet();
    if (overrides.isEmpty) return baseline;
    if (overrides.length != 1 || overrides.single == StemDirection.automatic) {
      return defaultUp;
    }
    return overrides.single == StemDirection.up;
  }

  /// Direction of an unmatched beamlet inside an existing primary beam.
  /// Explicit secondary breaks retain a hook on each side of the cut, even
  /// when the primary beam continues through the receiving stem.
  static int? beamletDirection(
    List<StaffToken> tokens,
    List<StaffBeamLink> links,
    int index, {
    int beamLevel = 0,
  }) {
    final link = links[index];
    if (link.backward > 0 &&
        index > 0 &&
        tokens[index - 1].notes.any(
          (n) => n.beamDirective == BeamDirective.breakSecondary,
        )) {
      return -1;
    }
    if (link.forward > 0 &&
        tokens[index].notes.any(
          (n) => n.beamDirective == BeamDirective.breakSecondary,
        )) {
      return 1;
    }
    if (link.forward > 0 && link.backward > 0) {
      return _tupletBeamletDirection(tokens, index, beamLevel);
    }
    if (link.forward == 0 &&
        link.backward == 0 &&
        tokens[index].tupletId != null &&
        beamLevel > 0) {
      return _tupletBeamletDirection(tokens, index, beamLevel);
    }
    return link.forward > 0 ? 1 : -1;
  }

  static int? _tupletBeamletDirection(
    List<StaffToken> tokens,
    int index,
    int beamLevel,
  ) {
    final String? tupletId = tokens[index].tupletId;
    if (tupletId == null) return null;

    // When the lower beam levels continue on both sides, an unmatched deeper
    // level (for example the 32nd beam in a 16th-note triplet) is a beamlet,
    // not another flag. Point it toward a neighboring note that uses that
    // level; otherwise point it toward the center of the tuplet group.
    final bool hasPreviousAtLevel =
        index > 0 &&
        tokens[index - 1].tupletId == tupletId &&
        tokens[index - 1].notes.isNotEmpty &&
        tokens[index - 1].beams > beamLevel;
    final bool hasNextAtLevel =
        index + 1 < tokens.length &&
        tokens[index + 1].tupletId == tupletId &&
        tokens[index + 1].notes.isNotEmpty &&
        tokens[index + 1].beams > beamLevel;
    if (hasPreviousAtLevel != hasNextAtLevel) {
      return hasPreviousAtLevel ? -1 : 1;
    }

    var first = index;
    var last = index;
    while (first > 0 && tokens[first - 1].tupletId == tupletId) {
      first--;
    }
    while (last + 1 < tokens.length && tokens[last + 1].tupletId == tupletId) {
      last++;
    }
    final MusicalPosition groupStart = tokens[first].position;
    final MusicalPosition groupEnd =
        tokens[last].position + tokens[last].length;
    final MusicalPosition center =
        groupStart + (groupEnd - groupStart).dividedBy(2);
    final int side = tokens[index].position.compareTo(center);
    if (side < 0) return 1;
    if (side > 0) return -1;
    return index < last ? 1 : -1;
  }

  static List<bool> stemDirections(
    List<StaffToken> tokens,
    List<StaffBeamLink> links, {
    required bool defaultUp,
    bool useImportedDirections = true,
  }) {
    final result = List<bool>.filled(tokens.length, defaultUp);
    var start = 0;
    while (start < tokens.length) {
      var end = start;
      while (end + 1 < tokens.length && links[end].forward > 0) {
        end++;
      }
      final requested = <bool>{};
      for (var i = start; i <= end; i++) {
        final overrides = tokens[i].notes
            .where((n) => useImportedDirections || n.importedVoice == null)
            .map((n) => n.stemDirection)
            .where((d) => d != StemDirection.automatic)
            .toSet();
        requested.add(
          overrides.length == 1
              ? overrides.single == StemDirection.up
              : defaultUp,
        );
      }
      final up = requested.length == 1 ? requested.single : defaultUp;
      for (var i = start; i <= end; i++) {
        result[i] = up;
      }
      start = end + 1;
    }
    return List.unmodifiable(result);
  }

  static List<StaffBeamLink> beamPlan(
    List<StaffToken> tokens,
    TimeSignature signature, {
    NotationMeter? meter,
  }) {
    final metric = meter ?? NotationMeter(signature, const NotationSettings());
    int connect(StaffToken a, StaffToken? b) {
      if (b == null ||
          a.isRest ||
          b.isRest ||
          a.beams == 0 ||
          b.beams == 0 ||
          a.position + a.length != b.position) {
        return 0;
      }
      final directives = a.notes.map((n) => n.beamDirective).toSet();
      if (directives.contains(BeamDirective.breakBeam)) return 0;
      final forced = directives.contains(BeamDirective.connect);
      final sameGroup = a.tupletId != null
          ? a.tupletId == b.tupletId
          : b.tupletId == null &&
                metric.groupAt(a.position) == metric.groupAt(b.position);
      if (!forced && !sameGroup) return 0;
      final count = a.beams < b.beams ? a.beams : b.beams;
      return directives.contains(BeamDirective.breakSecondary) ? 1 : count;
    }

    return List.unmodifiable([
      for (var i = 0; i < tokens.length; i++)
        StaffBeamLink(
          forward: connect(
            tokens[i],
            i + 1 < tokens.length ? tokens[i + 1] : null,
          ),
          backward: i == 0 ? 0 : connect(tokens[i - 1], tokens[i]),
        ),
    ]);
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
            tupletId: [640, 320, 160, 80, 40].contains(duration)
                ? 'legacy'
                : null,
            tupletBaseDuration: [640, 320, 160, 80, 40].contains(duration)
                ? duration * 3 ~/ 2
                : null,
          ),
        );
        tick += duration;
      }
    }
    return result;
  }

  // Half-space offsets from the top (F5) staff line. Cymbals sit above drums.
  static int notePosition(DrumNote note) => position(note.instrumentId);

  static int position(String id) => switch (const {
        'pedal-hi-hat',
        'hi-hat-splash',
        'crash-2',
        'crash-2-choked',
        'kick-f',
      }.contains(id)
      ? id
      : DrumKit.familyId(id)) {
    'hi-hat' || 'closed-hi-hat' || 'open-hi-hat' => -1,
    'china' => -4,
    'crash' || 'splash' => -2,
    'crash-2' || 'crash-2-choked' => -1,
    'stack' => -3,
    'ride' || 'ride-bell' => 0,
    'ride-2' => 1,
    'cowbell' => -1,
    'high-tom' => 2,
    'mid-tom' => 4,
    'snare' => 3,
    'low-tom' => 5,
    'very-low-tom' => 6,
    // Kick R (kick) sits on the lower staff position; Kick L (kick-f)
    // sits one step above it.
    'kick-f' => 8,
    'kick' => 7,
    'pedal-hi-hat' || 'hi-hat-splash' => 9,
    _ => 3,
  };
}

final class _NotationEvent {
  const _NotationEvent(
    this.start,
    this.end,
    this.notes, {
    required this.sustained,
    this.restSourceIds = const {},
  });
  final MusicalPosition start, end;
  final List<DrumNote> notes;
  final bool sustained;
  final Set<String> restSourceIds;
}
