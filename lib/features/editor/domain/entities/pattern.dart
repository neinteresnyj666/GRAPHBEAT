import 'measure.dart';
import 'musical_time.dart';
import 'grid_subdivision.dart';
import 'tempo_region.dart';
import 'instrument.dart';
import 'note.dart';
import 'instrument_mix.dart';
import 'instrument_sample.dart';
import 'pattern_variation.dart';

/// A complete drum chart.
///
/// The pattern is the undo unit and the future persistence aggregate. Measures
/// are ordered by their position in [measures].
final class DrumPattern {
  DrumPattern({
    required this.id,
    required this.name,
    required this.tempo,
    this.grid = GridSubdivision.sixteenth,
    List<TempoRegion> tempoRegions = const <TempoRegion>[],
    List<String>? kitInstrumentIds,
    Map<String, InstrumentMixSettings> instrumentMix = const {},
    Map<String, InstrumentSample> instrumentSamples = const {},
    List<PatternVariation> variations = const <PatternVariation>[],
    this.activeVariationId,
    required List<Measure> measures,
    required this.createdAt,
    required this.modifiedAt,
  }) : assert(name.trim().isNotEmpty, 'A pattern needs a name.'),
       assert(
         tempo >= MusicalTime.minTempo && tempo <= MusicalTime.maxTempo,
         'Tempo must be between ${MusicalTime.minTempo} and ${MusicalTime.maxTempo} BPM.',
       ),
       assert(measures.isNotEmpty, 'A pattern needs at least one measure.'),
       measures = List<Measure>.unmodifiable(measures),
       kitInstrumentIds = List<String>.unmodifiable(
         _resolveKit(kitInstrumentIds, measures, variations),
       ),
       instrumentMix = Map<String, InstrumentMixSettings>.unmodifiable(
         instrumentMix,
       ),
       instrumentSamples = Map<String, InstrumentSample>.unmodifiable(
         instrumentSamples,
       ),
       variations = List<PatternVariation>.unmodifiable(variations),
       tempoRegions = List<TempoRegion>.unmodifiable(
         [...tempoRegions]..sort((a, b) => a.startTick.compareTo(b.startTick)),
       ) {
    assert(
      this.tempoRegions.every((region) => region.endTick <= totalTicks),
      'Tempo regions must fit inside the pattern.',
    );
    for (var index = 1; index < this.tempoRegions.length; index++) {
      assert(
        this.tempoRegions[index - 1].endTick <=
            this.tempoRegions[index].startTick,
        'Tempo regions cannot overlap.',
      );
    }
    final Set<String> variationIds = <String>{};
    final Set<String> variationNames = <String>{};
    final Set<String> measureIds = this.measures
        .map((Measure measure) => measure.id)
        .toSet();
    for (final PatternVariation variation in this.variations) {
      if (!variationIds.add(variation.id)) {
        throw ArgumentError('Variation IDs must be unique.');
      }
      if (!variationNames.add(variation.name.toLowerCase())) {
        throw ArgumentError('Variation names must be unique.');
      }
      if (variation.notesByMeasureId.keys
              .toSet()
              .difference(measureIds)
              .isNotEmpty ||
          variation.notesByMeasureId.length != measureIds.length) {
        throw ArgumentError('A variation must cover every project measure.');
      }
      for (final Measure measure in this.measures) {
        measure.copyWith(notes: variation.notesFor(measure));
      }
    }
    if (this.variations.isEmpty && activeVariationId != null) {
      throw ArgumentError('An active variation requires saved variations.');
    }
    if (this.variations.isNotEmpty &&
        !variationIds.contains(activeVariationId)) {
      throw ArgumentError('The active variation must exist in the project.');
    }
  }

  final String id;
  final String name;
  final int tempo;
  final GridSubdivision grid;

  /// Ordered project kit. View-only row visibility remains in EditorState.
  final List<String> kitInstrumentIds;
  final Map<String, InstrumentMixSettings> instrumentMix;
  final Map<String, InstrumentSample> instrumentSamples;
  final List<PatternVariation> variations;
  final String? activeVariationId;
  final List<TempoRegion> tempoRegions;
  final List<Measure> measures;
  final DateTime createdAt;
  final DateTime modifiedAt;

  int get measureCount => measures.length;

  /// Contiguous named/unnamed blocks used by the Sheet structure navigator.
  List<MeasureSection> get sections {
    final List<MeasureSection> result = <MeasureSection>[];
    var start = 0;
    while (start < measures.length) {
      final String? name = measures[start].sectionName;
      var end = start + 1;
      while (end < measures.length && measures[end].sectionName == name) {
        end++;
      }
      result.add(
        MeasureSection(
          firstMeasureId: measures[start].id,
          name: name,
          startIndex: start,
          endIndex: end,
        ),
      );
      start = end;
    }
    return List<MeasureSection>.unmodifiable(result);
  }

  int get totalTicks =>
      measures.fold<int>(0, (int total, Measure m) => total + m.lengthTicks);

  int get totalNotes =>
      measures.fold<int>(0, (int total, Measure m) => total + m.notes.length);

  /// Configured rows plus any instrument referenced by music edited through an
  /// older or lower-level path. Transfer and persistence boundaries use this
  /// complete immutable list so no note is ever orphaned from its kit.
  List<String> get effectiveKitInstrumentIds {
    final List<String> ids = <String>[...kitInstrumentIds];
    for (final Measure measure in measures) {
      for (final DrumNote note in measure.notes) {
        if (!ids.contains(note.instrumentId)) ids.add(note.instrumentId);
        for (final GraceHit grace
            in note.graceGroup?.hits ?? const <GraceHit>[]) {
          if (!ids.contains(grace.instrumentId)) ids.add(grace.instrumentId);
        }
      }
    }
    for (final PatternVariation variation in variations) {
      for (final List<DrumNote> notes in variation.notesByMeasureId.values) {
        for (final DrumNote note in notes) {
          if (!ids.contains(note.instrumentId)) ids.add(note.instrumentId);
          for (final GraceHit grace
              in note.graceGroup?.hits ?? const <GraceHit>[]) {
            if (!ids.contains(grace.instrumentId)) ids.add(grace.instrumentId);
          }
        }
      }
    }
    return List<String>.unmodifiable(ids);
  }

  InstrumentMixSettings mixForInstrument(String instrumentId) =>
      instrumentMix[instrumentId] ??
      instrumentMix[DrumKit.familyId(instrumentId)] ??
      InstrumentMixSettings.defaults;

  int tempoAtTick(int tick) {
    var activeTempo = tempo;
    for (final TempoRegion region in tempoRegions) {
      if (region.startTick > tick) break;
      activeTempo = region.bpm;
    }
    return activeTempo;
  }

  List<TempoMark> get tempoMarks {
    return <TempoMark>[
      TempoMark(tick: 0, bpm: tempoAtTick(0)),
      for (final TempoRegion region in tempoRegions)
        if (region.startTick > 0 &&
            region.startTick < totalTicks &&
            region.bpm != tempoAtTick(region.startTick - 1))
          TempoMark(tick: region.startTick, bpm: region.bpm),
    ];
  }

  /// Elapsed seconds from the start of the pattern to an absolute tick.
  double secondsAtTick(num targetTick) {
    final double target = targetTick.toDouble().clamp(0, totalTicks).toDouble();
    var cursor = 0.0;
    var seconds = 0.0;
    var activeTempo = tempoAtTick(0);
    for (final TempoRegion region in tempoRegions) {
      final double start = region.startTick.toDouble();
      if (start <= cursor) {
        activeTempo = region.bpm;
        continue;
      }
      if (start >= target) break;
      seconds += (start - cursor) * 60 / (activeTempo * 960);
      cursor = start;
      activeTempo = region.bpm;
    }
    if (cursor < target) {
      seconds += (target - cursor) * 60 / (activeTempo * 960);
    }
    return seconds;
  }

  /// Возвращает позицию такта в партитуре; -1 означает, что ID отсутствует.
  int indexOfMeasure(String measureId) =>
      measures.indexWhere((Measure m) => m.id == measureId);

  /// Ищет такт по стабильному ID, независимо от перестановки.
  Measure? measureById(String measureId) {
    for (final Measure measure in measures) {
      if (measure.id == measureId) return measure;
    }
    return null;
  }

  /// Копирует редактируемые поля, сохраняя ID и createdAt проекта.
  DrumPattern copyWith({
    String? name,
    int? tempo,
    GridSubdivision? grid,
    List<String>? kitInstrumentIds,
    Map<String, InstrumentMixSettings>? instrumentMix,
    Map<String, InstrumentSample>? instrumentSamples,
    List<PatternVariation>? variations,
    String? activeVariationId,
    bool clearActiveVariationId = false,
    List<TempoRegion>? tempoRegions,
    List<Measure>? measures,
    DateTime? modifiedAt,
  }) {
    return DrumPattern(
      id: id,
      name: name ?? this.name,
      tempo: tempo ?? this.tempo,
      grid: grid ?? this.grid,
      kitInstrumentIds: kitInstrumentIds ?? this.kitInstrumentIds,
      instrumentMix: instrumentMix ?? this.instrumentMix,
      instrumentSamples: instrumentSamples ?? this.instrumentSamples,
      variations: variations ?? this.variations,
      activeVariationId: clearActiveVariationId
          ? null
          : activeVariationId ?? this.activeVariationId,
      tempoRegions: tempoRegions ?? this.tempoRegions,
      measures: measures ?? this.measures,
      createdAt: createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
    );
  }

  @override
  String toString() =>
      'DrumPattern($id, "$name", $tempo BPM, $measureCount measures)';
}

final class MeasureSection {
  const MeasureSection({
    required this.firstMeasureId,
    required this.name,
    required this.startIndex,
    required this.endIndex,
  });

  final String firstMeasureId;
  final String? name;
  final int startIndex;
  final int endIndex;
  int get measureCount => endIndex - startIndex;
  String get displayName => name ?? 'Untitled section';
}

List<String> _resolveKit(
  List<String>? kit,
  List<Measure> measures,
  List<PatternVariation> variations,
) {
  final List<String> resolved;
  if (kit == null || kit.isEmpty) {
    resolved = <String>[...DrumKit.initialRowIds];
    for (final Measure measure in measures) {
      for (final DrumNote note in measure.notes) {
        if (!resolved.contains(note.instrumentId)) {
          resolved.add(note.instrumentId);
        }
        for (final GraceHit grace
            in note.graceGroup?.hits ?? const <GraceHit>[]) {
          if (!resolved.contains(grace.instrumentId)) {
            resolved.add(grace.instrumentId);
          }
        }
      }
    }
    for (final PatternVariation variation in variations) {
      for (final List<DrumNote> notes in variation.notesByMeasureId.values) {
        for (final DrumNote note in notes) {
          if (!resolved.contains(note.instrumentId)) {
            resolved.add(note.instrumentId);
          }
          for (final GraceHit grace
              in note.graceGroup?.hits ?? const <GraceHit>[]) {
            if (!resolved.contains(grace.instrumentId)) {
              resolved.add(grace.instrumentId);
            }
          }
        }
      }
    }
  } else {
    resolved = List<String>.of(kit);
  }
  if (resolved.isEmpty || resolved.toSet().length != resolved.length) {
    throw ArgumentError('The project kit must contain unique instruments.');
  }
  for (final String id in resolved) {
    if (DrumKit.byId(id) == null) {
      throw ArgumentError.value(id, 'kitInstrumentIds', 'Unknown instrument');
    }
  }
  final Set<String> configured = resolved.toSet();
  final Iterable<DrumNote> allNotes = <DrumNote>[
    for (final Measure measure in measures) ...measure.notes,
    for (final PatternVariation variation in variations)
      for (final List<DrumNote> notes in variation.notesByMeasureId.values)
        ...notes,
  ];
  for (final DrumNote note in allNotes) {
    for (final GraceHit grace in note.graceGroup?.hits ?? const <GraceHit>[]) {
      if (!configured.contains(grace.instrumentId)) {
        throw ArgumentError.value(
          grace.instrumentId,
          'kitInstrumentIds',
          'The kit must include every grace-note instrument.',
        );
      }
    }
  }
  return resolved;
}
