import '../../../core/utilities/id_factory.dart';
import '../../editor/data/initial_pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';

enum ProjectTemplate { blank, basicRock }

String projectTemplateLabel(ProjectTemplate template) => switch (template) {
  ProjectTemplate.blank => 'Blank project',
  ProjectTemplate.basicRock => 'Basic rock · 2 bars',
};

/// Creates a regular editable project from a small built-in starter template.
/// Every imported project and measure/note gets fresh IDs for safe local storage.
DrumPattern createProjectFromTemplate(
  String name,
  ProjectTemplate template, {
  DateTime? now,
}) {
  final DateTime timestamp = now ?? DateTime.now();
  if (template == ProjectTemplate.blank) {
    return createEmptyPattern(name, now: timestamp);
  }

  final DrumPattern source = createInitialPattern(now: timestamp);
  return DrumPattern(
    id: IdFactory.next('project'),
    name: name.trim().isEmpty ? 'Untitled groove' : name.trim(),
    tempo: source.tempo,
    grid: source.grid,
    kitInstrumentIds: source.effectiveKitInstrumentIds,
    tempoRegions: source.tempoRegions,
    measures: [
      for (final Measure measure in source.measures)
        Measure(
          id: IdFactory.next('measure'),
          timeSignature: measure.timeSignature,
          sectionName: measure.sectionName,
          notes: [
            for (final DrumNote note in measure.notes)
              DrumNote(
                id: IdFactory.next('note'),
                instrumentId: note.instrumentId,
                tick: note.tick,
                durationTicks: note.durationTicks,
                articulation: note.articulation,
                velocity: note.velocity,
                beamDirective: note.beamDirective,
              ),
          ],
        ),
    ],
    createdAt: timestamp,
    modifiedAt: timestamp,
  );
}
