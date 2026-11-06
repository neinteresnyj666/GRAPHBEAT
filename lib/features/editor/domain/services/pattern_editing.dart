import '../entities/measure.dart';
import '../entities/note.dart';
import '../entities/pattern.dart';
import '../entities/time_signature.dart';

/// Immutable pattern transformations used by the editor controller.
///
/// Keeping these operations in the domain makes them trivially unit-testable
/// and ensures presentation code never hand-builds inconsistent measures.
abstract final class PatternEditing {
  /// Добавляет/заменяет удар на том же инструменте/onset; обрезает пересечения длительностей.
  static DrumPattern addNote({
    required DrumPattern pattern,
    required String measureId,
    required DrumNote note,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, measureId);
    final List<Measure> measures = pattern.measures
        .map((Measure measure) {
          if (measure.id != measureId) return measure;
          final List<DrumNote> notes = <DrumNote>[
            ...measure.notes.where(
              (DrumNote existing) =>
                  !(existing.instrumentId == note.instrumentId &&
                      existing.tick == note.tick),
            ),
            note,
          ];
          return measure.copyWith(notes: _trimOverlaps(notes));
        })
        .toList(growable: false);
    return pattern.copyWith(measures: measures, modifiedAt: now);
  }

  /// Создаёт новую партию без noteId в указанном такте. Чужой measureId отклоняется.
  static DrumPattern removeNote({
    required DrumPattern pattern,
    required String measureId,
    required String noteId,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, measureId);
    final List<Measure> measures = pattern.measures
        .map((Measure measure) {
          if (measure.id != measureId) return measure;
          return measure.copyWith(
            notes: measure.notes
                .where((DrumNote note) => note.id != noteId)
                .toList(growable: false),
          );
        })
        .toList(growable: false);
    return pattern.copyWith(measures: measures, modifiedAt: now);
  }

  /// Заменяет ноту по ID; отсутствие ID в такте — ошибка. Нормализует пересекающиеся длительности.
  static DrumPattern replaceNote({
    required DrumPattern pattern,
    required String measureId,
    required DrumNote note,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, measureId);
    final List<Measure> measures = pattern.measures
        .map((Measure measure) {
          if (measure.id != measureId) return measure;
          final int index = measure.notes.indexWhere(
            (DrumNote existing) => existing.id == note.id,
          );
          if (index < 0) {
            throw ArgumentError.value(
              note.id,
              'note',
              'Note does not belong to measure $measureId',
            );
          }
          final List<DrumNote> notes = List<DrumNote>.of(measure.notes);
          notes[index] = note;
          return measure.copyWith(notes: _trimOverlaps(notes));
        })
        .toList(growable: false);
    return pattern.copyWith(measures: measures, modifiedAt: now);
  }

  /// Перемещает ноту между позициями, сохраняя её ID и артикуляцию.
  static DrumPattern moveNote({
    required DrumPattern pattern,
    required String sourceMeasureId,
    required String destinationMeasureId,
    required DrumNote note,
    required String instrumentId,
    required int tick,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, sourceMeasureId);
    _ensureMeasureExists(pattern, destinationMeasureId);
    final DrumNote moved = note.copyWith(
      instrumentId: instrumentId,
      tick: tick,
    );
    final List<Measure> measures = pattern.measures
        .map((Measure measure) {
          if (sourceMeasureId == destinationMeasureId &&
              measure.id == sourceMeasureId) {
            return measure.copyWith(
              notes: _trimOverlaps(<DrumNote>[
                ...measure.notes.where((DrumNote item) => item.id != note.id),
                moved,
              ]),
            );
          }
          if (measure.id == sourceMeasureId) {
            return measure.copyWith(
              notes: measure.notes
                  .where((DrumNote item) => item.id != note.id)
                  .toList(growable: false),
            );
          }
          if (measure.id == destinationMeasureId) {
            return measure.copyWith(
              notes: _trimOverlaps(<DrumNote>[...measure.notes, moved]),
            );
          }
          return measure;
        })
        .toList(growable: false);
    return pattern.copyWith(measures: measures, modifiedAt: now);
  }

  /// Копирует партию с темпом и modifiedAt; диапазон проверяет вызывающий controller.
  static DrumPattern setTempo({
    required DrumPattern pattern,
    required int tempo,
    required DateTime now,
  }) {
    return pattern.copyWith(tempo: tempo, modifiedAt: now);
  }

  /// Applies a new signature to one measure and drops notes that cannot fit.
  /// The UI asks for confirmation before calling this when notes would be lost.
  static DrumPattern setTimeSignature({
    required DrumPattern pattern,
    required String measureId,
    required TimeSignature timeSignature,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, measureId);
    final List<Measure> measures = pattern.measures
        .map((Measure measure) {
          if (measure.id != measureId) return measure;
          final int nextLength = timeSignature.measureTicks;
          final List<DrumNote> fitting = measure.notes
              .where(
                (DrumNote note) =>
                    note.tick < nextLength && note.endTick <= nextLength,
              )
              .toList(growable: false);
          return Measure(
            id: measure.id,
            timeSignature: timeSignature,
            notes: fitting,
          );
        })
        .toList(growable: false);
    return pattern.copyWith(measures: measures, modifiedAt: now);
  }

  /// Добавляет такт в конец, сохраняя порядок остальных и обновляя modifiedAt.
  static DrumPattern appendMeasure({
    required DrumPattern pattern,
    required Measure measure,
    required DateTime now,
  }) {
    return pattern.copyWith(
      measures: <Measure>[...pattern.measures, measure],
      modifiedAt: now,
    );
  }

  /// A new attack ends the preceding notated hit of the same instrument.
  static List<DrumNote> _trimOverlaps(List<DrumNote> notes) => [
    for (final n in notes)
      n.copyWith(
        durationTicks: notes
            .where(
              (other) =>
                  other.instrumentId == n.instrumentId &&
                  other.tick > n.tick &&
                  other.tick < n.endTick,
            )
            .fold<int>(
              n.durationTicks,
              (duration, other) => other.tick - n.tick < duration
                  ? other.tick - n.tick
                  : duration,
            ),
      ),
  ];

  static void _ensureMeasureExists(DrumPattern pattern, String measureId) {
    if (pattern.measureById(measureId) == null) {
      throw ArgumentError.value(
        measureId,
        'measureId',
        'Measure does not belong to the pattern',
      );
    }
  }
}
