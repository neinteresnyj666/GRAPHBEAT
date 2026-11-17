import '../domain/entities/instrument.dart';
import '../domain/entities/measure.dart';
import '../domain/entities/note.dart';
import '../domain/entities/pattern.dart';
import '../domain/entities/time_signature.dart';
import '../../../core/utilities/id_factory.dart';

/// Creates a new blank project with its own project and first-measure IDs.
DrumPattern createEmptyPattern(String name, {DateTime? now}) {
  final DateTime timestamp = now ?? DateTime.now();
  return DrumPattern(
    id: IdFactory.next('project'),
    name: name.trim().isEmpty ? 'Untitled groove' : name.trim(),
    tempo: 90,
    measures: <Measure>[
      Measure(
        id: IdFactory.next('measure'),
        timeSignature: TimeSignature.fourFour,
      ),
    ],
    createdAt: timestamp,
    modifiedAt: timestamp,
  );
}

/// A written two-bar rock groove that makes the editor immediately legible on
/// first launch. It is ordinary pattern data and can be edited or erased like
/// any other material; nothing about the UI depends on it.
DrumPattern createInitialPattern({DateTime? now}) {
  final DateTime timestamp = now ?? DateTime.now();
  final TimeSignature fourFour = TimeSignature.fourFour;

  DrumNote hit({
    required String id,
    required DrumInstrument instrument,
    required int tick,
    NoteArticulation articulation = NoteArticulation.normal,
  }) {
    return DrumNote(
      id: id,
      instrumentId: instrument.id,
      tick: tick,
      durationTicks: 480,
      articulation: articulation == NoteArticulation.open
          ? NoteArticulation.normal
          : articulation,
      technique: articulation == NoteArticulation.open
          ? DrumTechnique.open
          : DrumTechnique.standard,
      velocity: articulation.defaultVelocity,
    );
  }

  List<DrumNote> rockMeasure(int measureNumber, {bool variation = false}) {
    final List<DrumNote> notes = <DrumNote>[];
    for (var step = 0; step < 8; step++) {
      final int tick = step * 480;
      notes.add(
        hit(
          id: 'note-hh-$measureNumber-$step',
          instrument: DrumKit.hiHat,
          tick: tick,
          articulation: step == 6 && variation
              ? NoteArticulation.open
              : (step == 0 || step == 4
                    ? NoteArticulation.accent
                    : NoteArticulation.normal),
        ),
      );
    }
    notes
      ..add(
        hit(
          id: 'note-kick-$measureNumber-1',
          instrument: DrumKit.kick,
          tick: 0,
        ),
      )
      ..add(
        hit(
          id: 'note-kick-$measureNumber-2',
          instrument: DrumKit.kick,
          tick: 1920,
        ),
      )
      ..add(
        hit(
          id: 'note-snare-$measureNumber-1',
          instrument: DrumKit.snare,
          tick: 960,
        ),
      )
      ..add(
        hit(
          id: 'note-snare-$measureNumber-2',
          instrument: DrumKit.snare,
          tick: 2880,
        ),
      );
    if (variation) {
      notes.add(
        hit(
          id: 'note-kick-$measureNumber-3',
          instrument: DrumKit.kick,
          tick: 2400,
        ),
      );
    }
    return notes;
  }

  return DrumPattern(
    id: 'pattern-new-groove',
    name: 'New Groove',
    tempo: 90,
    createdAt: timestamp,
    modifiedAt: timestamp,
    measures: <Measure>[
      Measure(id: 'measure-1', timeSignature: fourFour, notes: rockMeasure(1)),
      Measure(
        id: 'measure-2',
        timeSignature: fourFour,
        notes: rockMeasure(2, variation: true),
      ),
    ],
  );
}
