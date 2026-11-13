import 'instrument.dart';
import 'musical_position.dart';
import 'note.dart';
import 'time_signature.dart';
import 'tuplet_group.dart';

/// A bar of music. Measure order is the order of [DrumPattern.measures]; a
/// duplicated `order` field would create two sources of truth.
final class Measure {
  Measure({
    required this.id,
    required this.timeSignature,
    String? sectionName,
    String? teacherNote,
    List<DrumNote> notes = const <DrumNote>[],
    List<TupletGroup> tuplets = const <TupletGroup>[],
  }) : sectionName = _normalizeSectionName(sectionName),
       teacherNote = _normalizeTeacherNote(teacherNote),
       notes = List<DrumNote>.unmodifiable(notes),
       tuplets = List<TupletGroup>.unmodifiable(tuplets) {
    _validate();
  }

  final String id;
  final TimeSignature timeSignature;
  final String? sectionName;

  /// A short teaching/comment annotation attached to this measure.
  final String? teacherNote;
  final List<DrumNote> notes;
  final List<TupletGroup> tuplets;

  int get lengthTicks => timeSignature.measureTicks;

  void _validate() {
    final Set<String> positions = <String>{};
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
        if (roll.measured &&
            note.musicalDuration.compareTo(
                  MusicalPosition.fromTicks(roll.strokeCount * 40),
                ) <
                0) {
          throw ArgumentError(
            'A measured roll needs at least 40 ticks for every stroke.',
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
    final Set<String> tupletIds = <String>{};
    final Set<String> groupedNoteIds = <String>{};
    final List<TupletGroup> orderedTuplets = List<TupletGroup>.of(tuplets)
      ..sort((TupletGroup a, TupletGroup b) => a.start.compareTo(b.start));
    MusicalPosition? priorTupletEnd;
    for (final TupletGroup group in orderedTuplets) {
      if (!tupletIds.add(group.id) ||
          group.end.compareTo(measureEnd) > 0 ||
          (priorTupletEnd != null &&
              group.start.compareTo(priorTupletEnd) < 0)) {
        throw ArgumentError('Invalid or overlapping tuplet in measure $id.');
      }
      priorTupletEnd = group.end;
      for (final String noteId in group.memberNoteIds) {
        final DrumNote? member = noteById(noteId);
        if (!noteIds.contains(noteId) ||
            !groupedNoteIds.add(noteId) ||
            member!.musicalPosition.compareTo(group.start) < 0 ||
            member.musicalPosition.compareTo(group.end) >= 0 ||
            member.musicalEnd.compareTo(group.end) > 0 ||
            !_isTupletSlot(
              member.musicalPosition - group.start,
              group.slotDuration,
            )) {
          throw ArgumentError(
            'Tuplet ${group.id} has a missing, duplicate or out-of-range member.',
          );
        }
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
    String? sectionName,
    bool clearSectionName = false,
    String? teacherNote,
    bool clearTeacherNote = false,
    List<DrumNote>? notes,
    List<TupletGroup>? tuplets,
  }) {
    final List<DrumNote> nextNotes = notes ?? this.notes;
    final Set<String> nextNoteIds = nextNotes
        .map((DrumNote note) => note.id)
        .toSet();
    final Map<String, DrumNote> nextNotesById = <String, DrumNote>{
      for (final DrumNote note in nextNotes) note.id: note,
    };
    final MusicalPosition nextMeasureEnd = MusicalPosition.fromTicks(
      (timeSignature ?? this.timeSignature).measureTicks,
    );
    // Removing or moving a member invalidates that explicit group as a whole;
    // never leave a dangling tuplet reference in undoable editor state.
    final List<TupletGroup> nextTuplets =
        tuplets ??
        <TupletGroup>[
          for (final TupletGroup group in this.tuplets)
            if (group.end.compareTo(nextMeasureEnd) <= 0 &&
                group.memberNoteIds.every((String id) {
                  if (!nextNoteIds.contains(id)) return false;
                  final DrumNote? note = nextNotesById[id];
                  return note != null &&
                      note.musicalPosition.compareTo(group.start) >= 0 &&
                      note.musicalPosition.compareTo(group.end) < 0 &&
                      note.musicalEnd.compareTo(group.end) <= 0 &&
                      _isTupletSlot(
                        note.musicalPosition - group.start,
                        group.slotDuration,
                      );
                }))
              group,
        ];
    return Measure(
      id: id,
      timeSignature: timeSignature ?? this.timeSignature,
      sectionName: clearSectionName ? null : sectionName ?? this.sectionName,
      teacherNote: clearTeacherNote ? null : teacherNote ?? this.teacherNote,
      notes: nextNotes,
      tuplets: nextTuplets,
    );
  }

  @override
  String toString() =>
      'Measure($id, ${timeSignature.label}, ${notes.length} notes)';
}

bool _isTupletSlot(MusicalPosition offset, MusicalPosition slot) {
  final BigInt numerator =
      BigInt.from(offset.numerator) * BigInt.from(slot.denominator);
  final BigInt denominator =
      BigInt.from(offset.denominator) * BigInt.from(slot.numerator);
  return denominator != BigInt.zero &&
      numerator.remainder(denominator) == BigInt.zero;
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
