import 'instrument.dart';
import 'note.dart';
import 'time_signature.dart';

/// A bar of music. Measure order is the order of [DrumPattern.measures]; a
/// duplicated `order` field would create two sources of truth.
final class Measure {
  Measure({
    required this.id,
    required this.timeSignature,
    String? sectionName,
    String? teacherNote,
    List<DrumNote> notes = const <DrumNote>[],
  }) : sectionName = _normalizeSectionName(sectionName),
       teacherNote = _normalizeTeacherNote(teacherNote),
       notes = List<DrumNote>.unmodifiable(notes) {
    _validate();
  }

  final String id;
  final TimeSignature timeSignature;
  final String? sectionName;

  /// A short teaching/comment annotation attached to this measure.
  final String? teacherNote;
  final List<DrumNote> notes;

  int get lengthTicks => timeSignature.measureTicks;

  void _validate() {
    final Set<String> positions = <String>{};
    for (final DrumNote note in notes) {
      if (note.tick >= lengthTicks) {
        throw ArgumentError(
          'Note ${note.id} starts after the end of measure $id '
          '(${note.tick} >= $lengthTicks).',
        );
      }
      if (note.endTick > lengthTicks) {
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
      final String position = '${note.instrumentId}@${note.tick}';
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
    for (final DrumNote note in notes) {
      if (note.tick >= next.measureTicks || note.endTick > next.measureTicks) {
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
  }) {
    return Measure(
      id: id,
      timeSignature: timeSignature ?? this.timeSignature,
      sectionName: clearSectionName ? null : sectionName ?? this.sectionName,
      teacherNote: clearTeacherNote ? null : teacherNote ?? this.teacherNote,
      notes: notes ?? this.notes,
    );
  }

  @override
  String toString() =>
      'Measure($id, ${timeSignature.label}, ${notes.length} notes)';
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
