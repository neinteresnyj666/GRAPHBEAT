import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/grid_drag_handle.dart';

import 'editor_screen_test.dart' show pumpApp;

void main() {
  testWidgets(
    'double click deletes; 700ms empty hold erases a stroke with one undo',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = ProviderContainer.test();
      addTearDown(c.dispose);
      await pumpApp(tester, c);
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
      final gesture = await tester.startGesture(
        point(240),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 699));
      expect(c.read(editorControllerProvider).pattern.totalNotes, before);
      await tester.pump(const Duration(milliseconds: 2));
      await gesture.moveTo(point(1440));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(c.read(editorControllerProvider).pattern.totalNotes, before - 3);
      ctrl.undo();
      await tester.pumpAndSettle();
      expect(c.read(editorControllerProvider).pattern.totalNotes, before);
    },
  );
  testWidgets(
    'drag measures and rows, replace instrument and undo replacement',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = ProviderContainer.test();
      addTearDown(c.dispose);
      await pumpApp(tester, c);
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

      final bars = c
          .read(editorControllerProvider)
          .pattern
          .measures
          .map((m) => m.id)
          .toList();
      await drag(bars[0], bars[1]);
      expect(
        c.read(editorControllerProvider).pattern.measures.first.id,
        bars[1],
      );
      await drag('hi-hat', 'kick');
      expect(c.read(editorControllerProvider).visibleInstrumentIds, [
        'snare',
        'kick',
        'hi-hat',
      ]);
      await tester.tap(find.byTooltip('Change Snare'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'High Tom'));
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
