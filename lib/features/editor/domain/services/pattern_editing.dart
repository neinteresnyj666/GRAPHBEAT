import '../entities/measure.dart';
import '../entities/musical_position.dart';
import '../entities/note.dart';
import '../entities/pattern.dart';
import '../entities/time_signature.dart';
import '../entities/tempo_region.dart';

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
                      existing.musicalPosition == note.musicalPosition),
            ),
            note,
          ];
          return measure.copyWith(
            notes: _trimOverlaps(notes),
            rests: _trimRestsForNote(measure.rests, note),
          );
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
          return measure.copyWith(
            notes: _trimOverlaps(notes),
            rests: _trimRestsForNote(measure.rests, note),
          );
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
              rests: _trimRestsForNote(measure.rests, moved),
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
              rests: _trimRestsForNote(measure.rests, moved),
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

  /// Sets a tempo change at the start of the selected score range. The change
  /// remains active through the rest of the chart and appended measures inherit
  /// it, like a conventional tempo marking in a score.
  static DrumPattern setTempoRange({
    required DrumPattern pattern,
    required int startTick,
    required int endTick,
    required int tempo,
    required DateTime now,
  }) {
    final int start = startTick.clamp(0, pattern.totalTicks - 1).toInt();
    final int selectedEnd = endTick
        .clamp(start + 1, pattern.totalTicks)
        .toInt();
    if (selectedEnd <= start) return pattern;
    final int end = pattern.totalTicks;
    final int bpm = tempo.clamp(30, 300).toInt();
    final int tempoBeforeChange = start == 0
        ? pattern.tempo
        : pattern.tempoAtTick(start - 1);
    final List<TempoRegion> prefix = pattern.tempoRegions
        .where((TempoRegion region) => region.startTick < start)
        .toList(growable: true);
    final List<TempoRegion> next = <TempoRegion>[];
    for (var index = 0; index < prefix.length; index++) {
      final TempoRegion region = prefix[index];
      final bool isLast = index == prefix.length - 1;
      final int regionEnd = isLast
          ? (bpm == tempoBeforeChange ? end : start)
          : region.endTick;
      if (regionEnd > region.startTick) {
        next.add(
          TempoRegion(
            startTick: region.startTick,
            endTick: regionEnd,
            bpm: region.bpm,
          ),
        );
      }
    }
    if (bpm != tempoBeforeChange) {
      next.add(TempoRegion(startTick: start, endTick: end, bpm: bpm));
    }
    next.sort((a, b) => a.startTick.compareTo(b.startTick));
    final List<TempoRegion> merged = <TempoRegion>[];
    for (final TempoRegion region in next) {
      if (merged.isNotEmpty &&
          merged.last.endTick == region.startTick &&
          merged.last.bpm == region.bpm) {
        final TempoRegion previous = merged.removeLast();
        merged.add(
          TempoRegion(
            startTick: previous.startTick,
            endTick: region.endTick,
            bpm: previous.bpm,
          ),
        );
      } else {
        merged.add(region);
      }
    }
    if (_sameTempoRegions(pattern.tempoRegions, merged)) return pattern;
    return pattern.copyWith(tempoRegions: merged, modifiedAt: now);
  }

  /// Applies a tempo only for [startTick]..[endTick], then restores the tempo
  /// that was active after the range. Used for local measure editing.
  static DrumPattern setTempoSpan({
    required DrumPattern pattern,
    required int startTick,
    required int endTick,
    required int tempo,
    required DateTime now,
  }) {
    final int total = pattern.totalTicks;
    if (total <= 0) return pattern;
    final int start = startTick.clamp(0, total - 1).toInt();
    final int end = endTick.clamp(start + 1, total).toInt();
    final int bpm = tempo.clamp(30, 300).toInt();
    final Set<int> boundaries = <int>{0, start, end, total};
    for (final TempoRegion region in pattern.tempoRegions) {
      if (region.startTick > 0 && region.startTick < total) {
        boundaries.add(region.startTick);
      }
    }
    final List<int> ticks = boundaries.toList()..sort();
    final List<(int, int)> changes = <(int, int)>[];
    int previousBpm = pattern.tempo;
    for (var index = 0; index < ticks.length - 1; index++) {
      final int segmentStart = ticks[index];
      final int segmentEnd = ticks[index + 1];
      if (segmentEnd <= segmentStart) continue;
      final int segmentBpm = segmentStart >= start && segmentStart < end
          ? bpm
          : pattern.tempoAtTick(segmentStart);
      if (segmentBpm != previousBpm) {
        changes.add((segmentStart, segmentBpm));
        previousBpm = segmentBpm;
      }
    }
    final List<TempoRegion> regions = <TempoRegion>[
      for (var index = 0; index < changes.length; index++)
        TempoRegion(
          startTick: changes[index].$1,
          endTick: index + 1 < changes.length ? changes[index + 1].$1 : total,
          bpm: changes[index].$2,
        ),
    ];
    if (_sameTempoRegions(pattern.tempoRegions, regions)) return pattern;
    return pattern.copyWith(tempoRegions: regions, modifiedAt: now);
  }

  static bool _sameTempoRegions(List<TempoRegion> a, List<TempoRegion> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  /// Applies a signature and lets following measures inherit it until an
  /// existing different signature marks the next intentional meter change.
  /// The UI asks for confirmation before calling this when notes would be lost.
  static DrumPattern setTimeSignature({
    required DrumPattern pattern,
    required String measureId,
    required TimeSignature timeSignature,
    required DateTime now,
  }) {
    _ensureMeasureExists(pattern, measureId);
    final int targetIndex = pattern.indexOfMeasure(measureId);
    final TimeSignature inheritedSignature =
        pattern.measures[targetIndex].timeSignature;
    final List<Measure> originalMeasures = pattern.measures;
    final List<Measure> measures = List<Measure>.of(pattern.measures);
    final Measure target = measures[targetIndex];
    final MusicalPosition end = MusicalPosition.fromTicks(
      timeSignature.measureTicks,
    );
    final List<DrumNote> fitting = target.notes
        .where(
          (DrumNote note) =>
              note.musicalPosition.compareTo(end) < 0 &&
              note.musicalEnd.compareTo(end) <= 0,
        )
        .toList(growable: false);
    measures[targetIndex] = target.copyWith(
      timeSignature: timeSignature,
      notation: target.notation.forMeter(timeSignature),
      rests: target.rests
          .where((r) => r.tick + r.durationTicks <= timeSignature.measureTicks)
          .toList(),
      notes: fitting,
    );
    for (var index = targetIndex + 1; index < measures.length; index++) {
      final Measure following = measures[index];
      if (following.timeSignature != inheritedSignature) break;
      final List<DrumNote> followingFitting = following.notes
          .where(
            (DrumNote note) =>
                note.musicalPosition.compareTo(end) < 0 &&
                note.musicalEnd.compareTo(end) <= 0,
          )
          .toList(growable: false);
      measures[index] = following.copyWith(
        timeSignature: timeSignature,
        notation: following.notation.forMeter(timeSignature),
        rests: following.rests
            .where(
              (r) => r.tick + r.durationTicks <= timeSignature.measureTicks,
            )
            .toList(),
        notes: followingFitting,
      );
    }
    final List<TempoRegion> tempoRegions = _remapTempoRegionsToMeasures(
      pattern: pattern,
      oldMeasures: originalMeasures,
      newMeasures: measures,
    );
    return pattern.copyWith(
      measures: measures,
      tempoRegions: tempoRegions,
      modifiedAt: now,
    );
  }

  /// Keeps tempo events attached to their measure and local tick when meter
  /// changes alter the absolute tick offset of following measures. This keeps
  /// bar-start tempo markings above the same measure and preserves mid-bar
  /// changes at their original position within that measure.
  static List<TempoRegion> _remapTempoRegionsToMeasures({
    required DrumPattern pattern,
    required List<Measure> oldMeasures,
    required List<Measure> newMeasures,
  }) {
    final List<int> oldStarts = _measureStartTicks(oldMeasures);
    final List<int> newStarts = _measureStartTicks(newMeasures);
    final int newTotal = newMeasures.fold<int>(
      0,
      (int sum, Measure measure) => sum + measure.lengthTicks,
    );
    final List<(int, int, int)> mapped = <(int, int, int)>[];

    for (final TempoRegion region in pattern.tempoRegions) {
      var measureIndex = oldMeasures.length - 1;
      for (var index = 0; index < oldMeasures.length; index++) {
        final int measureEnd =
            oldStarts[index] + oldMeasures[index].lengthTicks;
        if (region.startTick < measureEnd) {
          measureIndex = index;
          break;
        }
      }
      final int oldLocalTick = region.startTick - oldStarts[measureIndex];
      final int newLocalTick = oldLocalTick
          .clamp(0, newMeasures[measureIndex].lengthTicks)
          .toInt();
      final int newTick = newStarts[measureIndex] + newLocalTick;
      if (newTick < newTotal) {
        mapped.add((newTick, region.startTick, region.bpm));
      }
    }

    mapped.sort((a, b) {
      final int byTick = a.$1.compareTo(b.$1);
      return byTick != 0 ? byTick : a.$2.compareTo(b.$2);
    });
    final List<(int, int)> changes = <(int, int)>[];
    var activeTempo = pattern.tempo;
    for (var index = 0; index < mapped.length;) {
      final int tick = mapped[index].$1;
      var bpm = mapped[index].$3;
      var next = index + 1;
      while (next < mapped.length && mapped[next].$1 == tick) {
        bpm = mapped[next].$3;
        next++;
      }
      if (bpm != activeTempo) {
        changes.add((tick, bpm));
        activeTempo = bpm;
      }
      index = next;
    }

    return <TempoRegion>[
      for (var index = 0; index < changes.length; index++)
        TempoRegion(
          startTick: changes[index].$1,
          endTick: index + 1 < changes.length
              ? changes[index + 1].$1
              : newTotal,
          bpm: changes[index].$2,
        ),
    ];
  }

  static List<int> _measureStartTicks(List<Measure> measures) {
    final List<int> starts = <int>[];
    var tick = 0;
    for (final Measure measure in measures) {
      starts.add(tick);
      tick += measure.lengthTicks;
    }
    return starts;
  }

  /// Добавляет такт в конец, сохраняя порядок остальных и обновляя modifiedAt.
  static DrumPattern appendMeasure({
    required DrumPattern pattern,
    required Measure measure,
    required DateTime now,
  }) {
    final int previousEndTick = pattern.totalTicks;
    final int nextEndTick = previousEndTick + measure.lengthTicks;
    final List<TempoRegion> tempoRegions = <TempoRegion>[
      for (final TempoRegion region in pattern.tempoRegions)
        if (region.endTick == previousEndTick)
          TempoRegion(
            startTick: region.startTick,
            endTick: nextEndTick,
            bpm: region.bpm,
          )
        else
          region,
    ];
    return pattern.copyWith(
      measures: <Measure>[...pattern.measures, measure],
      tempoRegions: tempoRegions,
      modifiedAt: now,
    );
  }

  /// A written hit replaces the overlapping silence on its own instrument.
  static List<StaffRest> restsAfterNotes(
    List<StaffRest> rests,
    Iterable<DrumNote> notes,
  ) {
    var result = rests;
    for (final note in notes) {
      result = _trimRestsForNote(result, note);
    }
    return result;
  }

  static List<StaffRest> _trimRestsForNote(
    List<StaffRest> rests,
    DrumNote note,
  ) {
    // StaffRest stores integer ticks. Fractional legacy conflicts are resolved
    // exactly by the notation plan, without rounding or rewriting source data.
    if (!note.musicalPosition.isWholeTick || !note.musicalEnd.isWholeTick) {
      return rests;
    }
    final start = note.musicalPosition.wholeTicks,
        end = note.musicalEnd.wholeTicks;
    final result = <StaffRest>[];
    final ids = rests.map((r) => r.id).toSet();
    for (final rest in rests) {
      final restEnd = rest.tick + rest.durationTicks;
      if (rest.instrumentId != note.instrumentId ||
          end <= rest.tick ||
          start >= restEnd) {
        result.add(rest);
        continue;
      }
      if (rest.tick < start) {
        result.add(
          StaffRest(
            id: rest.id,
            instrumentId: rest.instrumentId,
            tick: rest.tick,
            durationTicks: start - rest.tick,
          ),
        );
      }
      if (end < restEnd) {
        var id = rest.tick < start ? '${rest.id}-${note.id}-tail' : rest.id;
        var suffix = 0;
        while (id != rest.id && ids.contains(id)) {
          id = '${rest.id}-${note.id}-tail-${++suffix}';
        }
        ids.add(id);
        result.add(
          StaffRest(
            id: id,
            instrumentId: rest.instrumentId,
            tick: end,
            durationTicks: restEnd - end,
          ),
        );
      }
    }
    return result;
  }

  /// A new attack ends the preceding notated hit of the same instrument.
  static List<DrumNote> _trimOverlaps(List<DrumNote> notes) => [
    for (final DrumNote note in notes) _trimDurationAtNextOnset(note, notes),
  ];

  static DrumNote _trimDurationAtNextOnset(
    DrumNote note,
    List<DrumNote> notes,
  ) {
    DrumNote? next;
    for (final DrumNote other in notes) {
      if (other.instrumentId != note.instrumentId ||
          other.musicalPosition.compareTo(note.musicalPosition) <= 0 ||
          other.musicalPosition.compareTo(note.musicalEnd) >= 0) {
        continue;
      }
      if (next == null ||
          other.musicalPosition.compareTo(next.musicalPosition) < 0) {
        next = other;
      }
    }
    if (next == null) return note;
    final MusicalPosition exactDuration =
        next.musicalPosition - note.musicalPosition;
    final int durationTicks = exactDuration.approximateTicks.round().clamp(
      1,
      0x7fffffff,
    );
    if (exactDuration == note.musicalDuration) return note;
    return note.copyWith(
      durationTicks: durationTicks,
      exactDuration: exactDuration,
    );
  }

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
