import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/services/tuplet_grid.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../presentation/instrument_families_test.dart' show part;
import 'notation_plan_test.dart' show signature;

void main() {
  for (final ratio in [(3, 2), (5, 4), (6, 4), (7, 4), (9, 8), (7, 1)]) {
    test(
      'Grid refines written values inside ${ratio.$1}:${ratio.$2}, Mode does not',
      () {
        final box = ProviderContainer.test();
        addTearDown(box.dispose);
        final c = box.read(editorControllerProvider.notifier)
          ..openPattern(part([]).copyWith(kitInstrumentIds: ['snare']));
        c.selectInputGridArea(
          const TimelineRangeSelection(startTick: 0, endTick: 960),
        );
        expect(c.setRulerInputGrid(actual: ratio.$1, normal: ratio.$2), isNull);
        final instrument = box
            .read(editorControllerProvider)
            .visibleInstruments
            .first;
        c.addNote(
          measureId: box.read(editorControllerProvider).selectedMeasureId,
          instrument: instrument,
          tick: 0,
        );
        final before = box.read(editorControllerProvider).selectedMeasure;
        final notation = {
          for (final v in StaffVoicing.values)
            v: signature(StaffRhythm.plan(before, v)),
        };
        final events = before.notes
            .map((n) => (n.id, n.musicalPosition, n.musicalDuration))
            .toList();
        for (final grid in [
          GridSubdivision.quarter,
          GridSubdivision.eighth,
          GridSubdivision.sixteenth,
          GridSubdivision.thirtySecond,
          GridSubdivision.sixtyFourth,
        ]) {
          c.setGrid(grid);
          var bar = box.read(editorControllerProvider).selectedMeasure;
          final g = bar.notation.inputGrids.single;
          final expected = g.baseDuration < grid.tickStep
              ? 1
              : g.baseDuration ~/ grid.tickStep;
          expect(g.subdivision, expected);
          expect(
            TupletGrid.points(bar, 'snare', [
              'snare',
            ], grid).where(g.contains).length,
            g.actualCount * expected,
          );
          expect(
            g.step,
            MusicalPosition.fromTicks(g.baseDuration * g.normalCount)
                .dividedBy(g.actualCount * expected),
          );
          expect(
            bar.notes.map((n) => (n.id, n.musicalPosition, n.musicalDuration)),
            events,
          );
          for (final v in StaffVoicing.values) {
            expect(signature(StaffRhythm.plan(bar, v)), notation[v]);
          }
          final points = TupletGrid.points(bar, 'snare', [
            'snare',
          ], grid).where(g.contains).toList();
          c.setGridMode(GridMode.triplet);
          bar = box.read(editorControllerProvider).selectedMeasure;
          expect(
            TupletGrid.points(bar, 'snare', [
              'snare',
            ], box.read(editorControllerProvider).grid).where(g.contains),
            points,
          );
          c.setGridMode(GridMode.straight);
        }
        final bar = box.read(editorControllerProvider).selectedMeasure;
        final g = bar.notation.inputGrids.single;
        c.addNote(
          measureId: bar.id,
          instrument: instrument,
          tick: g.step.approximateTicks.round(),
          exactPosition: g.step,
        );
        final note = box.read(editorControllerProvider).selectedNote!;
        expect(note.musicalPosition, g.step);
        expect(note.musicalDuration, g.step);
        final loaded = PatternCodec.decode(
          PatternCodec.encode(box.read(editorControllerProvider).pattern),
        );
        expect(
          loaded.measures.single.notation.inputGrids.single.subdivision,
          g.subdivision,
        );
        expect(loaded.measures.single.notes.last.musicalPosition, g.step);
      },
    );
  }

  test('Grid changes only the targeted beat and works even if the global value is unchanged', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(part([]));
    c.selectInputGridArea(
      const TimelineRangeSelection(startTick: 0, endTick: 960),
    );
    expect(c.setRulerInputGrid(actual: 5, normal: 4), isNull);
    c.setGrid(GridSubdivision.sixtyFourth);
    c.selectInputGridArea(
      const TimelineRangeSelection(startTick: 960, endTick: 1920),
    );
    expect(c.setRulerInputGrid(actual: 3, normal: 2), isNull);
    c.setGrid(GridSubdivision.eighth);
    final groups = box
        .read(editorControllerProvider)
        .selectedMeasure
        .notation
        .inputGrids;
    expect(groups[0].subdivision, 4);
    expect(groups[1].subdivision, 1);
    c.undo();
    c.setGrid(GridSubdivision.eighth);
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .notation
          .inputGrids[1]
          .subdivision,
      1,
    );
  });
}
