import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/layout/notation_geometry.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';

import '../presentation/grace_pair_test.dart' show pairExample;
import 'editor_screen_test.dart' show pumpApp;

void main() {
  for (final index in [0, 1]) {
    testWidgets(
      'dragging grace diamond $index moves both strokes to another row',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final box = await pumpApp(tester, sequencer: true);
        final c = box.read(editorControllerProvider.notifier)
          ..openPattern(pairExample());
        c.selectNotes(
          {
            const NoteSelection(measureId: 'm', noteId: 'a'),
            const NoteSelection(measureId: 'm', noteId: 'b'),
          },
          origin: SelectionOrigin.gridNotes,
          range: null,
        );
        expect(c.createGraceFromSelection(GraceGroupKind.drag), isNull);
        await tester.pumpAndSettle();
        final before = box
            .read(editorControllerProvider)
            .selectedMeasure
            .notes
            .single;
        final canvas = tester.widget<NotationCanvas>(
          find.byType(NotationCanvas),
        );
        final g = canvas.geometry, bar = g.measures.single;
        final h = before.graceGroup!.hits[index];
        final diameter = NotationMetrics.gridMarkerDiameter * .62;
        final source = Offset(
          math.min(
            bar.centerXForTick(before.tick - h.delayTicksBefore),
            bar.centerXForTick(before.tick) - diameter * .8 - index * diameter,
          ),
          g.gridTop + (g.rowIndexById[h.instrumentId]! + .5) * g.rowHeight,
        );
        final target = Offset(
          source.dx,
          g.gridTop + (g.rowIndexById[before.instrumentId]! + .5) * g.rowHeight,
        );
        final origin = tester.getTopLeft(
          find.byKey(const Key('notation-canvas')),
        );
        await tester.dragFrom(origin + source, target - source);
        await tester.pumpAndSettle();
        final after = box
            .read(editorControllerProvider)
            .selectedMeasure
            .notes
            .single;
        expect(after.instrumentId, before.instrumentId);
        expect(after.musicalPosition, before.musicalPosition);
        expect(after.graceGroup!.hits.map((h) => h.instrumentId), [
          before.instrumentId,
          before.instrumentId,
        ]);
        expect(after.graceGroup!.hits.map((h) => h.delayTicksBefore), [
          80,
          160,
        ]);
        c.undo();
        expect(
          box
              .read(editorControllerProvider)
              .selectedMeasure
              .notes
              .single
              .graceGroup!
              .hits
              .map((h) => h.instrumentId),
          before.graceGroup!.hits.map((h) => h.instrumentId),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
