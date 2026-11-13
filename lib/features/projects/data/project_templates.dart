import '../../../core/utilities/id_factory.dart';
import '../../editor/data/initial_pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/time_signature.dart';

enum ProjectTemplate {
  blank,
  basicRock,
  waltzThreeFour,
  compoundSixEight,
  halftime,
}

String projectTemplateLabel(ProjectTemplate template) => switch (template) {
  ProjectTemplate.blank => 'Blank project',
  ProjectTemplate.basicRock => 'Basic rock · 2 bars',
  ProjectTemplate.waltzThreeFour => 'Waltz · 3/4',
  ProjectTemplate.compoundSixEight => 'Compound pulse · 6/8',
  ProjectTemplate.halftime => 'Half-time rock · 4/4',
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
  final List<Measure> measures = switch (template) {
    ProjectTemplate.blank => const <Measure>[],
    ProjectTemplate.basicRock => source.measures,
    ProjectTemplate.waltzThreeFour => <Measure>[
      for (var bar = 0; bar < 2; bar++)
        Measure(
          id: 'template-waltz-$bar',
          timeSignature: const TimeSignature(3, 4),
          notes: <DrumNote>[
            for (final DrumNote note in source.measures[bar].notes)
              if (note.tick < 2880) note,
          ],
        ),
    ],
    ProjectTemplate.compoundSixEight => <Measure>[
      for (var bar = 0; bar < 2; bar++)
        Measure(
          id: 'template-compound-$bar',
          timeSignature: const TimeSignature(6, 8),
          notes: <DrumNote>[
            for (var beat = 0; beat < 6; beat++)
              DrumNote(
                id: 'template-hat-$bar-$beat',
                instrumentId: 'closed-hi-hat',
                tick: beat * 480,
                durationTicks: 480,
              ),
            DrumNote(
              id: 'template-kick-$bar',
              instrumentId: 'kick',
              tick: 0,
              durationTicks: 480,
            ),
            DrumNote(
              id: 'template-snare-$bar',
              instrumentId: 'snare',
              tick: 1440,
              durationTicks: 480,
            ),
          ],
        ),
    ],
    ProjectTemplate.halftime => <Measure>[
      for (var bar = 0; bar < 2; bar++)
        Measure(
          id: 'template-halftime-$bar',
          timeSignature: TimeSignature.fourFour,
          notes: <DrumNote>[
            for (var step = 0; step < 8; step++)
              DrumNote(
                id: 'template-halftime-hat-$bar-$step',
                instrumentId: 'closed-hi-hat',
                tick: step * 480,
                durationTicks: 480,
              ),
            for (final int tick in <int>[0, 2400])
              DrumNote(
                id: 'template-halftime-kick-$bar-$tick',
                instrumentId: 'kick',
                tick: tick,
                durationTicks: 480,
              ),
            DrumNote(
              id: 'template-halftime-snare-$bar',
              instrumentId: 'snare',
              tick: 1920,
              durationTicks: 480,
            ),
          ],
        ),
    ],
  };
  return DrumPattern(
    id: IdFactory.next('project'),
    name: name.trim().isEmpty ? 'Untitled groove' : name.trim(),
    tempo: source.tempo,
    grid: source.grid,
    kitInstrumentIds: source.effectiveKitInstrumentIds,
    tempoRegions: source.tempoRegions,
    measures: [
      for (final Measure measure in measures)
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
                technique: note.technique,
                velocity: note.velocity,
                beamDirective: note.beamDirective,
                teacherComment: note.teacherComment,
              ),
          ],
        ),
    ],
    createdAt: timestamp,
    modifiedAt: timestamp,
  );
}
