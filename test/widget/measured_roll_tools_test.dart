import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

import '../domain/entered_rests_test.dart' show restFixture;
import 'editor_screen_test.dart' show pumpApp;

void main() {
  testWidgets(
    'roll menu selects density, expands without source attacks and removes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final c = box.read(editorControllerProvider.notifier);
      c.openPattern(
        restFixture(
          notes: const [
            DrumNote(
              id: 'n',
              instrumentId: 'snare',
              tick: 0,
              durationTicks: 960,
            ),
          ],
        ),
      );
      c.selectNote(measureId: 'rest-bar', noteId: 'n');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Drum roll'));
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedNote!.roll!.slashes, 1);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Drum roll'));
        await tester.pumpAndSettle();
      }
      expect(box.read(editorControllerProvider).selectedNote!.roll!.slashes, 3);
      c.clearSelection();
      await tester.pumpAndSettle();
      final canvasFinder = find.byType(NotationCanvas);
      final canvas = tester.widget<NotationCanvas>(canvasFinder);
      final geometry = canvas.geometry;
      final parent = box
          .read(editorControllerProvider)
          .selectedMeasure
          .notes
          .single;
      final row = geometry.rowForNote(parent)!;
      final point =
          tester.getTopLeft(canvasFinder) +
          Offset(
            geometry.measures.first.centerXForTick(120),
            geometry.gridTop +
                row * geometry.rowHeight +
                geometry.rowHeight / 2,
          );
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(
        box.read(editorControllerProvider).selectedMeasure.notes.length,
        1,
      );
      expect(box.read(editorControllerProvider).selectedNote!.id, 'n');
      await tester.tap(
        find.byTooltip('Drum roll'),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expanded notation'));
      await tester.pumpAndSettle();
      final bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notes.length, 1);
      expect(bar.notes.single.roll!.expanded, isTrue);
      expect(
        StaffRhythm.plan(bar, StaffVoicing.linear).voices
            .expand((v) => v.tokens)
            .where((t) => !t.isRest && !t.isContinuation)
            .length,
        8,
      );
      await tester.tap(
        find.byTooltip('Drum roll'),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove roll'));
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedNote!.roll, isNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    },
  );
}
