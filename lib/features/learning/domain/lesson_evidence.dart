import '../../editor/presentation/controllers/editor_state.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/note.dart';
import '../../playback/presentation/playback_controller.dart';
import 'learning_catalog.dart';

/// Observe committed musical state, never infer success from pointer coordinates.
abstract final class LessonEvidence {
  static bool matches(
    LessonStep step, {
    required EditorState editor,
    required PlaybackState playback,
    required DrumPattern baseline,
    required bool saved,
    required bool sheet,
    required bool pages,
  }) {
    final pattern = editor.pattern;
    final notes = pattern.measures.expand((m) => m.notes);
    return switch (step.condition) {
      'hit' => pattern.measures.first.notes.any(
        (n) =>
            DrumKit.familyId(n.instrumentId) == step.data['instrument'] &&
            n.tick == step.data['tick'],
      ),
      'playing' => playback.playing,
      'tempo' => pattern.tempo != 90 || pattern.tempoRegions.isNotEmpty,
      'range' =>
        editor.loopRange != null &&
            editor.loopRange!.endTick > editor.loopRange!.startTick,
      'loop' =>
        playback.loop && !playback.sectionLoop && editor.loopRange != null,
      'loop-playing' =>
        playback.playing && playback.loop && editor.loopRange != null,
      'saved' => saved,
      'selection' =>
        editor.selection != null || editor.selectedNotes.isNotEmpty,
      'changed' =>
        !identical(pattern, baseline) &&
            pattern.measures.asMap().entries.any(
              (e) => e.value.notes.any(
                (n) =>
                    e.key >= baseline.measures.length ||
                    !baseline.measures[e.key].notes.any(
                      (b) =>
                          b.id == n.id &&
                          b.tick == n.tick &&
                          b.instrumentId == n.instrumentId,
                    ),
              ),
            ),
      'grid' => editor.grid != baseline.grid,
      'sheet' => sheet,
      'pages' => sheet && pages,
      'measures' => pattern.measureCount > baseline.measureCount,
      'section' => pattern.measures.any(
        (m) => m.sectionName != null && m.sectionName!.isNotEmpty,
      ),
      'accent' => notes.any((n) => n.articulation == NoteArticulation.accent),
      'sticking' => notes.any((n) => n.sticking != null),
      _ => false,
    };
  }
}
