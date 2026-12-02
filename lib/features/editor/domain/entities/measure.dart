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
    this.allowTransientNoteOverlaps = false,
  }) : notation = _liveNotation(notation, notes),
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

  /// Rendering-only escape hatch for an in-progress keyboard move preview.
  /// Never serialize or commit a measure with this enabled.
  final bool allowTransientNoteOverlaps;

  int get lengthTicks => timeSignature.measureTicks;

  static NotationSettings _liveNotation(
    NotationSettings notation,
    List<DrumNote> notes,
  ) => notation.copyWith(
    tuplets: [
      for (final group in notation.tuplets)
        if (group.localGrid ||
            (group.memberIds.isEmpty && group.instruments.isEmpty) ||
            notes.any(
              (note) =>
                  group.contains(note.musicalPosition) && group.includes(note),
            ))
          group,
    ],
  );

  static final _principalDelays = Expando<Map<(int, MusicalPosition), int>>();

  /// GP on-beat grace consumes time from the front of the authored chord.
  int playbackDelayFor(DrumNote note) {
    final voice = note.importedVoice;
    if (voice == null) return 0;
    final delays = _principalDelays[this] ??= {
      for (final hit in notes)
        if (hit.importedVoice != null &&
            (hit.graceGroup?.principalDelayTicks ?? 0) > 0)
          (hit.importedVoice!, hit.musicalPosition):
              hit.graceGroup!.principalDelayTicks,
    };
    return delays[(voice, note.musicalPosition)] ?? 0;
  }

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
      if (!note.canDisplayArticulation(instrument) ||
          !instrument.supportsTechnique(note.technique)) {
        throw ArgumentError(
          'Note ${note.id} uses an articulation or technique unsupported by '
          '${instrument.name}.',
        );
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
      if (!positions.add(position) && !allowTransientNoteOverlaps) {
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
    bool? allowTransientNoteOverlaps,
  }) {
    final List<DrumNote> nextNotes = notes ?? this.notes;
    var nextNotation = notation ?? this.notation;
    if (notes != null && notes.length < this.notes.length) {
      // Older conversions could combine a musical group with its entry grid.
      // Retire note-scoped groups when their last attack goes away. An explicit
      // area grid may still be useful when the area is silent.
      bool hasAttack(TupletHint group, List<DrumNote> hits) => hits.any(
        (hit) => group.contains(hit.musicalPosition) && group.includes(hit),
      );
      nextNotation = nextNotation.copyWith(
        tuplets: [
          for (final group in nextNotation.tuplets)
            if (!group.localGrid ||
                group.memberIds.isEmpty ||
                !hasAttack(group, this.notes) ||
                hasAttack(group, nextNotes))
              group,
        ],
      );
    }
    return Measure(
      id: id,
      timeSignature: timeSignature ?? this.timeSignature,
      notation: nextNotation,
      sectionName: clearSectionName ? null : sectionName ?? this.sectionName,
      teacherNote: clearTeacherNote ? null : teacherNote ?? this.teacherNote,
      notes: nextNotes,
      rests: rests ?? this.rests,
      allowTransientNoteOverlaps:
          allowTransientNoteOverlaps ?? this.allowTransientNoteOverlaps,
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
