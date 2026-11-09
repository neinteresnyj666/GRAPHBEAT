import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';

void main() {
  test(
    'adjacent simultaneous notes are offset and remain individually hittable',
    () {
      final DateTime now = DateTime.utc(2026);
      final DrumPattern pattern = DrumPattern(
        id: 'chord-head-offset',
        name: 'Chord head offset',
        tempo: 100,
        measures: [
          Measure(
            id: 'bar',
            timeSignature: TimeSignature.fourFour,
            notes: const [
              DrumNote(
                id: 'ride',
                instrumentId: 'ride',
                tick: 0,
                durationTicks: 240,
              ),
              DrumNote(
                id: 'high-tom',
                instrumentId: 'high-tom',
                tick: 0,
                durationTicks: 240,
              ),
              DrumNote(
                id: 'mid-tom',
                instrumentId: 'mid-tom',
                tick: 0,
                durationTicks: 240,
              ),
            ],
          ),
        ],
        createdAt: now,
        modifiedAt: now,
      );
      final StaffPainter painter = StaffPainter(
        pattern: pattern,
        palette: StudioPalette.dark,
        voicing: StaffVoicing.linear,
      );

      // Move only the adjacent solid head right; the cross and lower head stay
      // aligned on the original onset, matching the reference arrangement.
      expect(
        painter.noteAt(const Offset(102 * 1.2, 88 * 1.2)),
        const NoteSelection(measureId: 'bar', noteId: 'ride'),
      );
      expect(
        painter.noteAt(const Offset((102 + 12) * 1.2, 93 * 1.2)),
        const NoteSelection(measureId: 'bar', noteId: 'high-tom'),
      );
      expect(
        painter.noteAt(const Offset(102 * 1.2, 98 * 1.2)),
        const NoteSelection(measureId: 'bar', noteId: 'mid-tom'),
      );
    },
  );
}
