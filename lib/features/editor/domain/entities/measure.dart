import 'notation_settings.dart';
import 'instrument.dart';
import 'musical_position.dart';
import 'note.dart';
import 'time_signature.dart';

/// A bar of music. Measure order is the order of [DrumPattern.measures]; a
/// duplicated `order` field would create two sources of truth.
final class Measure {
  Measure({
    required this.id,
    required this.timeSignature,
    NotationSettings notation = const NotationSettings(),
    String? sectionName,
    String? teacherNote,
    List<DrumNote> notes = const <DrumNote>[],
    List<StaffRest> rests = const <StaffRest>[],
  }) : notation = notation.copyWith(),
       sectionName = _normalizeSectionName(sectionName),
       teacherNote = _normalizeTeacherNote(teacherNote),
       notes = List<DrumNote>.unmodifiable(notes),
       rests = List<StaffRest>.unmodifiable(rests) {
    _validate();
  }

  final String id;
  final TimeSignature timeSignature;
  final NotationSettings notation;
  final String? sectionName;

  /// A short teaching/comment annotation attached to this measure.
  final String? teacherNote;
  final List<DrumNote> notes;
  final List<StaffRest> rests;

  int get lengthTicks => timeSignature.measureTicks;

  void _validate() {
    notation.validate(timeSignature);
    final Set<String> positions = <String>{};
    final Set<String> restIds = rests.map((StaffRest rest) => rest.id).toSet();
    if (restIds.length != rests.length) {
      throw ArgumentError('Rest IDs must be unique within measure $id.');
    }
    for (final StaffRest rest in rests) {
      if (rest.tick < 0 ||
          rest.durationTicks <= 0 ||
          rest.tick + rest.durationTicks > lengthTicks ||
          DrumKit.byId(rest.instrumentId) == null) {
        throw ArgumentError('Rest ${rest.id} has invalid timing or voice.');
      }
    }
    final Set<String> noteIds = notes.map((DrumNote note) => note.id).toSet();
    if (noteIds.length != notes.length) {
      throw ArgumentError('Note IDs must be unique within measure $id.');
    }
    final MusicalPosition measureEnd = MusicalPosition.fromTicks(lengthTicks);
    for (final DrumNote note in notes) {
      if (note.musicalPosition.numerator < 0 ||
          note.musicalDuration.compareTo(MusicalPosition.fromTicks(0)) <= 0) {
        throw ArgumentError('Note ${note.id} has invalid exact timing.');
      }
      if ((note.exactPosition != null &&
              note.musicalPosition.approximateTicks.round() != note.tick) ||
          (note.exactDuration != null &&
              note.musicalDuration.approximateTicks.round() !=
                  note.durationTicks)) {
        throw ArgumentError(
          'Note ${note.id} exact timing does not match its legacy projection.',
        );
      }
      if (note.musicalPosition.compareTo(measureEnd) >= 0) {
        throw ArgumentError(
          'Note ${note.id} starts after the end of measure $id '
          '(${note.musicalPosition} >= $lengthTicks ticks).',
        );
      }
      if (note.musicalEnd.compareTo(measureEnd) > 0) {
        throw ArgumentError(
          'Note ${note.id} extends beyond the end of measure $id.',
        );
      }
      if (DrumKit.byId(note.instrumentId) == null) {
        throw ArgumentError.value(
          note.instrumentId,
          'instrumentId',
          'Unknown instrument',
        );
      }
      final DrumInstrument instrument = DrumKit.requireById(note.instrumentId);
      if (!instrument.supportsArticulation(note.articulation) ||
          !instrument.supportsTechnique(note.technique)) {
        throw ArgumentError(
          'Note ${note.id} uses an articulation or technique unsupported by '
          '${instrument.name}.',
        );
      }
      if (note.roll case final RollSpec roll) {
        if (instrument.family != InstrumentFamily.snare &&
            instrument.family != InstrumentFamily.tom) {
          throw ArgumentError(
            'Measured rolls are currently supported on snare and toms only.',
          );
        }
        if (note.musicalDuration.compareTo(
              MusicalPosition.fromTicks(roll.strokeCount * 40),
            ) <
            0) {
          throw ArgumentError(
            'A double-stroke roll needs at least 40 ticks for every stroke.',
          );
        }
      }
      if (note.graceGroup case final GraceGroup group) {
        for (final GraceHit grace in group.hits) {
          final DrumInstrument? graceInstrument = DrumKit.byId(
            grace.instrumentId,
          );
          if (graceInstrument == null ||
              !graceInstrument.supportsArticulation(grace.articulation) ||
              !graceInstrument.supportsTechnique(grace.technique)) {
            throw ArgumentError(
              'Grace hit ${grace.id} uses an unsupported instrument, '
              'articulation or technique.',
            );
          }
        }
      }
      final String position =
          '${note.instrumentId}@${note.musicalPosition.numerator}/'
          '${note.musicalPosition.denominator}';
      if (!positions.add(position)) {
        throw ArgumentError('Duplicate note at $position in measure $id.');
      }
    }
  }

  /// Ищет точный onset конкретного инструмента, без привязки к текущей сетке ввода.
  DrumNote? noteAt(String instrumentId, int tick) {
    for (final DrumNote note in notes) {
      if (note.instrumentId == instrumentId && note.tick == tick) return note;
    }
    return null;
  }

  /// Находит ноту в этом такте или возвращает null для устаревшего выделения.
  DrumNote? noteById(String noteId) {
    for (final DrumNote note in notes) {
      if (note.id == noteId) return note;
    }
    return null;
  }

  /// Считает удары одного инструмента; видимость строк на результат не влияет.
  int countForInstrument(String instrumentId) {
    var count = 0;
    for (final DrumNote note in notes) {
      if (note.instrumentId == instrumentId) count++;
    }
    return count;
  }

  /// Number of notes that would no longer fit if [next] were applied.
  int notesOutside(TimeSignature next) {
    var count = 0;
    final MusicalPosition end = MusicalPosition.fromTicks(next.measureTicks);
    for (final DrumNote note in notes) {
      if (note.musicalPosition.compareTo(end) >= 0 ||
          note.musicalEnd.compareTo(end) > 0) {
        count++;
      }
    }
    return count;
  }

  /// Создаёт и повторно валидирует такт с сохранением его ID.
  Measure copyWith({
    TimeSignature? timeSignature,
    NotationSettings? notation,
    String? sectionName,
    bool clearSectionName = false,
    String? teacherNote,
    bool clearTeacherNote = false,
    List<DrumNote>? notes,
    List<StaffRest>? rests,
  }) {
    final List<DrumNote> nextNotes = notes ?? this.notes;
    return Measure(
      id: id,
      timeSignature: timeSignature ?? this.timeSignature,
      notation: notation ?? this.notation,
      sectionName: clearSectionName ? null : sectionName ?? this.sectionName,
      teacherNote: clearTeacherNote ? null : teacherNote ?? this.teacherNote,
      notes: nextNotes,
      rests: rests ?? this.rests,
    );
  }

  @override
  String toString() =>
      'Measure($id, ${timeSignature.label}, ${notes.length} notes)';
}

/// Explicitly entered silent notation event, anchored to a drum voice.
/// Rests never produce audio or MIDI note-on events.
final class StaffRest {
  const StaffRest({
    required this.id,
    required this.instrumentId,
    required this.tick,
    required this.durationTicks,
  });

  final String id;
  final String instrumentId;
  final int tick;
  final int durationTicks;
}

String? _normalizeTeacherNote(String? value) {
  final String? trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.length > 1000) {
    throw ArgumentError.value(value, 'teacherNote', 'Maximum length is 1000.');
  }
  return trimmed;
}

String? _normalizeSectionName(String? value) {
  final String? trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.length > 32) {
    throw ArgumentError.value(value, 'sectionName', 'Maximum length is 32.');
  }
  return trimmed;
}
