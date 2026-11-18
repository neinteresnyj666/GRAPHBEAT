import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';

import '../fixtures/duration_edit_groove.dart';
import '../domain/notation_plan_test.dart' show signature;

import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/grid_drag_handle.dart';

import 'editor_screen_test.dart' show pumpApp;

void main() {
  for (final hold in [false, true]) {
    testWidgets(
      'dragging a diamond away and back restores the notation (hold=$hold)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1920, 1080));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final c = await pumpApp(tester, sequencer: true);
        final ctrl = c.read(editorControllerProvider.notifier);
        ctrl.openPattern(durationEditGroove());
        await tester.pumpAndSettle();
        final original = c
            .read(editorControllerProvider)
            .pattern
            .measures
            .single;
        final before = signature(
          StaffRhythm.plan(original, StaffVoicing.handsFeet),
        );
        Offset point(int tick, {String instrument = 'hi-hat'}) {
          final canvas = tester.widget<NotationCanvas>(
            find.byType(NotationCanvas),
          );
          final row = canvas.geometry.instruments.indexWhere(
            (i) => i.id == instrument,
          );
          return tester.getTopLeft(find.byKey(const Key('notation-canvas'))) +
              canvas.geometry
                  .cellRectFor(measureIndex: 0, rowIndex: row, tick: tick)
                  .center;
        }

        final start = point(480);
        final drag = await tester.startGesture(
          start,
          kind: PointerDeviceKind.mouse,
        );
        if (hold) await tester.pump(const Duration(milliseconds: 350));
        await drag.moveTo(point(720));
        await tester.pumpAndSettle();
        expect(
          c
              .read(editorControllerProvider)
              .pattern
              .measures
              .single
              .noteById('hi-hat-480')!
              .tick,
          720,
        );
        await drag.moveTo(start);
        await tester.pumpAndSettle();
        await drag.up();
        await tester.pumpAndSettle();
        final after = c.read(editorControllerProvider).pattern.measures.single;
        expect(
          signature(StaffRhythm.plan(after, StaffVoicing.handsFeet)),
          before,
        );
        expect(after.noteById('hi-hat-480')!.durationIsExplicit, isFalse);
        ctrl.selectNote(measureId: 'edit', noteId: 'snare-480');
        ctrl.setPlacementDuration(240);
        await tester.pumpAndSettle();
        for (final (from, to) in [(480, 1440), (1440, 480)]) {
          final move = await tester.startGesture(
            point(from, instrument: 'snare'),
            kind: PointerDeviceKind.mouse,
          );
          if (hold) await tester.pump(const Duration(milliseconds: 350));
          await move.moveTo(point(to, instrument: 'snare'));
          await tester.pumpAndSettle();
          await move.up();
          await tester.pumpAndSettle();
          expect(
            c
                .read(editorControllerProvider)
                .pattern
                .measures
                .single
                .noteById('snare-480')!
                .tick,
            to,
          );
        }
        expect(
          signature(
            StaffRhythm.plan(
              c.read(editorControllerProvider).pattern.measures.single,
              StaffVoicing.handsFeet,
            ),
          ),
          before,
        );
      },
    );
  }
  testWidgets('a repeated click deletes one hit and undo restores it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1920, 1080));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = await pumpApp(tester, sequencer: true);
    final ctrl = c.read(editorControllerProvider.notifier);
    Offset point(int tick) {
      final g = tester
          .widget<NotationCanvas>(find.byType(NotationCanvas))
          .geometry;
      return tester.getTopLeft(find.byKey(const Key('notation-canvas'))) +
          g.cellRectFor(measureIndex: 0, rowIndex: 0, tick: tick).center;
    }

    final before = c.read(editorControllerProvider).pattern.totalNotes;
    await tester.tapAt(point(0));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(point(0));
    await tester.pumpAndSettle();
    expect(c.read(editorControllerProvider).pattern.totalNotes, before - 1);
    ctrl.undo();
    await tester.pumpAndSettle();
    expect(c.read(editorControllerProvider).pattern.totalNotes, before);
  });
  testWidgets(
    'drag instrument rows, replace an instrument and undo replacement',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await pumpApp(tester, sequencer: true);
      Finder handle(String id) =>
          find.byWidgetPredicate((w) => w is GridDragHandle && w.id == id);
      Future<void> drag(String from, String to) async {
        final g = await tester.startGesture(tester.getCenter(handle(from)));
        final delta =
            tester.getCenter(handle(to)) - tester.getCenter(handle(from));
        await g.moveBy(delta / delta.distance * 24);
        await tester.pump();
        await g.moveTo(tester.getCenter(handle(to)));
        await tester.pump();
        await g.up();
        await tester.pumpAndSettle();
      }

      await drag('hi-hat', 'kick');
      expect(c.read(editorControllerProvider).visibleInstrumentIds, [
        'snare',
        'kick',
        'hi-hat',
      ]);
      c
          .read(editorControllerProvider.notifier)
          .replaceInstrument('snare', 'high-tom');
      await tester.pumpAndSettle();
      expect(
        c.read(editorControllerProvider).visibleInstrumentIds.first,
        'high-tom',
      );
      expect(
        c
            .read(editorControllerProvider)
            .pattern
            .measures
            .expand((m) => m.notes)
            .any((n) => n.instrumentId == 'snare'),
        isFalse,
      );
      c.read(editorControllerProvider.notifier).undo();
      await tester.pumpAndSettle();
      expect(
        c.read(editorControllerProvider).visibleInstrumentIds.first,
        'snare',
      );
    },
  );
}
