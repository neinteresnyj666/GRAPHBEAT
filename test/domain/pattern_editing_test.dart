import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/pattern_editing.dart';

void main() {
  final DateTime timestamp = DateTime.utc(2026, 1, 1);

  DrumPattern basePattern() => createInitialPattern(now: timestamp);

  test('addNote writes an immutable replacement and updates the timestamp', () {
    final DrumPattern original = basePattern();
    final DrumNote note = DrumNote(
      id: 'new-kick',
      instrumentId: DrumKit.kick.id,
      tick: 240,
      durationTicks: 240,
    );

    final DrumPattern updated = PatternEditing.addNote(
      pattern: original,
      measureId: 'measure-1',
      note: note,
      now: timestamp.add(const Duration(minutes: 1)),
    );

    expect(original.measureById('measure-1')!.noteAt('kick', 240), isNull);
    expect(
      updated.measureById('measure-1')!.noteAt('kick', 240)?.id,
      'new-kick',
    );
    expect(updated.measureCount, original.measureCount);
    expect(updated.modifiedAt.isAfter(original.modifiedAt), isTrue);
  });

  test('addNote replaces an existing hit at the same instrument position', () {
    final DrumPattern original = basePattern();
    final DrumNote first = DrumNote(
      id: 'first',
      instrumentId: DrumKit.snare.id,
      tick: 240,
      durationTicks: 240,
    );
    final DrumPattern once = PatternEditing.addNote(
      pattern: original,
      measureId: 'measure-1',
      note: first,
      now: timestamp,
    );
    final DrumNote second = DrumNote(
      id: 'second',
      instrumentId: DrumKit.snare.id,
      tick: 240,
      durationTicks: 240,
    );
    final DrumPattern twice = PatternEditing.addNote(
      pattern: once,
      measureId: 'measure-1',
      note: second,
      now: timestamp,
    );

    final Measure measure = twice.measureById('measure-1')!;
    expect(measure.noteAt('snare', 240)?.id, 'second');
    expect(
      measure.notes.where(
        (note) => note.tick == 240 && note.instrumentId == 'snare',
      ),
      hasLength(1),
    );
  });

  test('removeNote deletes only the requested hit', () {
    final DrumPattern original = basePattern();
    final DrumPattern updated = PatternEditing.removeNote(
      pattern: original,
      measureId: 'measure-1',
      noteId: 'note-snare-1-1',
      now: timestamp,
    );

    expect(
      updated.measureById('measure-1')!.noteById('note-snare-1-1'),
      isNull,
    );
    expect(updated.totalNotes, original.totalNotes - 1);
  });

  test('setTimeSignature keeps only hits that fit the new bar', () {
    final DrumPattern original = basePattern();
    final DrumPattern updated = PatternEditing.setTimeSignature(
      pattern: original,
      measureId: 'measure-2',
      timeSignature: TimeSignature.twoFour,
      now: timestamp,
    );

    final Measure measure = updated.measureById('measure-2')!;
    expect(measure.timeSignature, TimeSignature.twoFour);
    expect(measure.lengthTicks, 1920);
    expect(measure.notes.every((note) => note.endTick <= 1920), isTrue);
    expect(measure.notes.any((note) => note.tick >= 1920), isFalse);
  });

  test('setTimeSignature keeps tempo changes attached to their measures', () {
    final DrumPattern initial = basePattern();
    final DrumPattern original = initial.copyWith(
      measures: <Measure>[
        ...initial.measures,
        Measure(id: 'measure-3', timeSignature: TimeSignature.fourFour),
      ],
      tempoRegions: const <TempoRegion>[
        TempoRegion(startTick: 3840, endTick: 7680, bpm: 80),
        TempoRegion(startTick: 7680, endTick: 11520, bpm: 90),
      ],
    );

    final DrumPattern updated = PatternEditing.setTimeSignature(
      pattern: original,
      measureId: 'measure-1',
      timeSignature: TimeSignature.threeFour,
      now: timestamp,
    );

    expect(
      updated.tempoMarks.map((mark) => (mark.tick, mark.bpm)),
      <(int, int)>[(0, 90), (2880, 80), (5760, 90)],
    );
  });

  test(
    'setTimeSignature preserves a tempo change offset within its measure',
    () {
      final DrumPattern initial = basePattern();
      final DrumPattern original = initial.copyWith(
        measures: <Measure>[
          ...initial.measures,
          Measure(id: 'measure-3', timeSignature: TimeSignature.fourFour),
        ],
        tempoRegions: const <TempoRegion>[
          TempoRegion(startTick: 4800, endTick: 7680, bpm: 80),
          TempoRegion(startTick: 7680, endTick: 11520, bpm: 90),
        ],
      );

      final DrumPattern updated = PatternEditing.setTimeSignature(
        pattern: original,
        measureId: 'measure-1',
        timeSignature: TimeSignature.threeFour,
        now: timestamp,
      );

      expect(
        updated.tempoMarks.map((mark) => (mark.tick, mark.bpm)),
        <(int, int)>[(0, 90), (3840, 80), (5760, 90)],
      );
    },
  );

  test('measure tempo restoration follows the changed bar boundary', () {
    final DrumPattern initial = basePattern();
    final DrumPattern threeBars = initial.copyWith(
      measures: <Measure>[
        ...initial.measures,
        Measure(id: 'measure-3', timeSignature: TimeSignature.fourFour),
      ],
    );
    final DrumPattern withMeasureTempo = PatternEditing.setTempoSpan(
      pattern: threeBars,
      startTick: 3840,
      endTick: 7680,
      tempo: 80,
      now: timestamp,
    );

    final DrumPattern changedMeter = PatternEditing.setTimeSignature(
      pattern: withMeasureTempo,
      measureId: 'measure-2',
      timeSignature: TimeSignature.nineEight,
      now: timestamp,
    );

    expect(
      changedMeter.tempoMarks.map((mark) => (mark.tick, mark.bpm)),
      <(int, int)>[(0, 90), (3840, 80), (8160, 90)],
    );
  });

  test(
    'appendMeasure preserves order and makes the new measure selectable',
    () {
      final DrumPattern original = basePattern();
      final Measure measure = Measure(
        id: 'measure-3',
        timeSignature: TimeSignature.sixEight,
      );
      final DrumPattern updated = PatternEditing.appendMeasure(
        pattern: original,
        measure: measure,
        now: timestamp,
      );

      expect(updated.measureCount, 3);
      expect(updated.measures.last.id, 'measure-3');
      expect(updated.measures.last.timeSignature, TimeSignature.sixEight);
      expect(updated.indexOfMeasure('measure-3'), 2);
    },
  );

  test('operations reject measures outside the pattern', () {
    final DrumPattern original = basePattern();
    expect(
      () => PatternEditing.removeNote(
        pattern: original,
        measureId: 'missing',
        noteId: 'note',
        now: timestamp,
      ),
      throwsArgumentError,
    );
  });
}
