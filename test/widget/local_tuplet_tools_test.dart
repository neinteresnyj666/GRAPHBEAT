import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/services/tuplet_grid.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../presentation/instrument_families_test.dart' show part;
import '../domain/notation_plan_test.dart' show signature;
import 'editor_screen_test.dart' show pumpApp;

Future<void> rulerMenu(WidgetTester tester, {int tick = 480}) async {
  final canvas = tester.widget<NotationCanvas>(find.byType(NotationCanvas));
  final g = canvas.geometry, bar = g.measures.single;
  final origin = tester.getTopLeft(find.byKey(const Key('notation-canvas')));
  final y = (g.measureHeaderHeight + g.gridTop) / 2;
  await tester.tapAt(
    origin + Offset(bar.centerXForTick(tick), y),
    buttons: kSecondaryButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'right-click opens ruler menu without selection; triplet button remains',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      box.read(editorControllerProvider.notifier).openPattern(part([]));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Make triplet'), findsOneWidget);
      final canvas = tester.widget<NotationCanvas>(find.byType(NotationCanvas));
      final origin = tester.getTopLeft(
        find.byKey(const Key('notation-canvas')),
      );
      final point =
          origin +
          Offset(canvas.geometry.measures.single.centerXForTick(1440), 15);
      await tester.tapAt(
        point,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('Quintuplets · 5:4'), findsOneWidget);
      expect(find.text('Local subdivision'), findsNothing);
      var state = box.read(editorControllerProvider);
      expect(state.inputGridArea!.startTick, 960);
      expect(state.inputGridArea!.endTick, 1920);
      expect(state.selectionRange, isNull);
      expect(state.loopRange, isNull);
      await tester.sendEventToBinding(
        const PointerHoverEvent(
          position: Offset(1200, 300),
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Quintuplets · 5:4'), findsOneWidget);
      await tester.tap(find.text('Quintuplets · 5:4'));
      await tester.pumpAndSettle();
      state = box.read(editorControllerProvider);
      final g = state.selectedMeasure.notation.inputGrids.single;
      expect(g.start, MusicalPosition.fromTicks(960));
      expect(g.end, MusicalPosition.fromTicks(1920));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ruler grid preserves existing music, controls entry on all rows and can be removed',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final source = part([
        const DrumNote(
          id: 'a',
          instrumentId: 'snare',
          tick: 0,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'b',
          instrumentId: 'snare',
          tick: 240,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'k',
          instrumentId: 'kick',
          tick: 0,
          durationTicks: 480,
        ),
      ]);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(source);
      await tester.pumpAndSettle();
      final before = {
        for (final mode in StaffVoicing.values)
          mode: signature(StaffRhythm.plan(source.measures.single, mode)),
      };
      await rulerMenu(tester);
      expect(find.text('Quintuplets · 5:4'), findsOneWidget);
      await tester.tap(find.text('Quintuplets · 5:4'));
      await tester.pumpAndSettle();
      var bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notation.inputGrids.single.actualCount, 5);
      expect(bar.notes, source.measures.single.notes);
      for (final mode in StaffVoicing.values) {
        expect(signature(StaffRhythm.plan(bar, mode)), before[mode]);
      }
      c.setGrid(GridSubdivision.quarter);
      await tester.pumpAndSettle();
      for (final id in ['snare', 'kick']) {
        expect(
          TupletGrid.points(
            bar,
            id,
            ['snare', 'kick'],
            GridSubdivision.quarter,
          ).where((p) => p.approximateTicks < 960).length,
          5,
        );
      }
      var canvas = tester.widget<NotationCanvas>(find.byType(NotationCanvas));
      final row = canvas.geometry.rowIndexById['snare']!;
      final g = canvas.geometry, layout = g.measures.single;
      await tester.tapAt(
        tester.getTopLeft(find.byKey(const Key('notation-canvas'))) +
            Offset(
              layout.centerXForTick(384),
              g.gridTop + (row + .5) * g.rowHeight,
            ),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notes, hasLength(4));
      final added = bar.notes.singleWhere(
        (n) => n.id != 'a' && n.id != 'b' && n.id != 'k',
      );
      expect(added.musicalPosition, MusicalPosition.fromTicks(384));
      expect(bar.notation.tuplets.single.memberIds, [added.id]);
      final saved = PatternCodec.decode(
        PatternCodec.encode(box.read(editorControllerProvider).pattern),
      ).measures.single;
      expect(saved.notation.inputGrids.single.actualCount, 5);
      expect(
        saved.notation.tuplets.single.memberIds,
        contains(saved.notes.singleWhere((n) => n.tick == 384).id),
      );
      final timed = bar.notes
          .map((n) => (n.id, n.musicalPosition, n.musicalDuration))
          .toList();
      await rulerMenu(tester);
      await tester.tap(find.text('Remove local grid — keep timing'));
      await tester.pumpAndSettle();
      bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notation.inputGrids, isEmpty);
      expect(
        bar.notes.map((n) => (n.id, n.musicalPosition, n.musicalDuration)),
        timed,
      );
      c.undo();
      expect(
        box.read(editorControllerProvider).selectedMeasure.notation.inputGrids,
        hasLength(1),
      );
      c.redo();
      expect(
        box.read(editorControllerProvider).selectedMeasure.notation.inputGrids,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Grid refines a quintuplet to 32nd and 64th written values while Mode leaves it alone',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(part([]).copyWith(kitInstrumentIds: ['snare']));
      await tester.pumpAndSettle();
      await rulerMenu(tester);
      await tester.tap(find.text('Quintuplets · 5:4'));
      await tester.pumpAndSettle();
      for (final value in [('1/32', 2, 10), ('1/64', 4, 20), ('1/4', 1, 5)]) {
        await tester.tap(find.byTooltip('Grid subdivision'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(value.$1));
        await tester.pumpAndSettle();
        final bar = box.read(editorControllerProvider).selectedMeasure;
        expect(bar.notation.inputGrids.single.subdivision, value.$2);
        var canvas = tester.widget<NotationCanvas>(find.byType(NotationCanvas));
        final layout = canvas.geometry.measures.single;
        final points = canvas.geometry
            .pointsForRow(layout, 0)
            .where((p) => p.approximateTicks < 960)
            .toList();
        expect(points, hasLength(value.$3));
        expect(
          canvas.geometry
              .pointsForRuler(layout)
              .where((p) => p.approximateTicks < 960),
          points,
        );
        c.setGridMode(GridMode.triplet);
        await tester.pumpAndSettle();
        canvas = tester.widget<NotationCanvas>(find.byType(NotationCanvas));
        expect(
          canvas.geometry
              .pointsForRow(canvas.geometry.measures.single, 0)
              .where((p) => p.approximateTicks < 960),
          points,
        );
      }
      expect(box.read(editorControllerProvider).selectedMeasure.notes, isEmpty);
      expect(
        box.read(editorControllerProvider).selectedMeasure.notation.tuplets,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty ruler area creates no notation and allows custom input grids',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(part([]).copyWith(kitInstrumentIds: ['snare']));
      await tester.pumpAndSettle();
      final before = signature(
        StaffRhythm.plan(
          box.read(editorControllerProvider).selectedMeasure,
          StaffVoicing.linear,
        ),
      );
      await rulerMenu(tester);
      await tester.tap(find.text('Custom ratio N:M…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '7');
      await tester.enterText(find.byType(TextField).last, '4');
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      var bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notes, isEmpty);
      expect(bar.notation.tuplets, isEmpty);
      expect(bar.notation.inputGrids.single.unit, MusicalPosition(960, 7));
      expect(signature(StaffRhythm.plan(bar, StaffVoicing.linear)), before);
      c.addNote(
        measureId: bar.id,
        instrument: box.read(editorControllerProvider).visibleInstruments.first,
        tick: 137,
      );
      bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notes.single.musicalPosition, MusicalPosition(960, 7));
      expect(
        StaffRhythm.plan(
          bar,
          StaffVoicing.linear,
        ).voices.expand((v) => v.tuplets).single.actualCount,
        7,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
