import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../presentation/instrument_families_test.dart' show part;
import 'editor_screen_test.dart' show pumpApp;

void main() {
  for (final expanded in [false, true]) {
    testWidgets(
      'right-click edits the actual family variant (expanded=$expanded)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final box = await pumpApp(tester, sequencer: true);
        final editor = box.read(editorControllerProvider.notifier);
        if (const bool.fromEnvironment('CONTEXT_REVIEW')) {
          var i = 0;
          final fixture = part([
            for (final ids in DrumKit.variants.values)
              for (final id in ids)
                DrumNote(
                  id: 'variant-${i++}',
                  instrumentId: id,
                  tick: (i - 1) * 240,
                  durationTicks: 240,
                ),
          ]).copyWith(name: 'Collapsed family context review');
          Directory('build/family-context-review').createSync(recursive: true);
          File('build/family-context-review/input.ost')
              .writeAsStringSync(PatternCodec.encode(fixture));
        }
        for (final family in DrumKit.variants.keys) {
          for (final variant in DrumKit.variants[family]!) {
            final target = DrumNote(
              id: 'target',
              instrumentId: variant,
              tick: 480,
              durationTicks: 240,
            );
            final neighbour = DrumNote(
              id: 'neighbour',
              instrumentId: family,
              tick: 960,
              durationTicks: 240,
            );
            editor.openPattern(part([target, neighbour]));
            final bar = box.read(editorControllerProvider).selectedMeasureId;
            if (expanded) editor.toggleInstrumentFamily(family);
            await tester.pumpAndSettle();
            Future<void> open() async {
              final canvas = tester.widget<NotationCanvas>(
                find.byType(NotationCanvas),
              );
              final note = box
                  .read(editorControllerProvider)
                  .selectedMeasure
                  .noteById('target')!;
              final local = Offset(
                canvas.geometry.measures.single.centerXForTick(note.tick),
                canvas.geometry.gridTop +
                    (canvas.geometry.rowForNote(note)! + .5) *
                        canvas.geometry.rowHeight,
              );
              await tester.tapAt(
                tester.getTopLeft(find.byKey(const Key('notation-canvas'))) +
                    local,
                buttons: kSecondaryButton,
                kind: PointerDeviceKind.mouse,
              );
              await tester.pumpAndSettle();
              expect(
                find.text('Articulation'),
                findsOneWidget,
                reason: '$family/$variant expanded=$expanded',
              );
              expect(
                box.read(editorControllerProvider).selection!.noteId,
                'target',
              );
            }

            await open();
            await tester.tap(find.text('Articulation'));
            await tester.pumpAndSettle();
            final articulation = DrumKit.requireById(variant)
                .supportedArticulations
                .firstWhere((a) => a != NoteArticulation.normal);
            await tester.tap(find.text(articulation.label));
            await tester.pumpAndSettle();
            var note = box
                .read(editorControllerProvider)
                .selectedMeasure
                .noteById('target')!;
            expect(note.articulation, articulation);
            expect(note.instrumentId, variant);
            expect(note.tick, 480);
            expect(
              box
                  .read(editorControllerProvider)
                  .selectedMeasure
                  .noteById('neighbour'),
              same(neighbour),
            );
            editor.undo();
            await tester.pumpAndSettle();
            expect(
              box
                  .read(editorControllerProvider)
                  .selectedMeasure
                  .noteById('target')!
                  .articulation,
              NoteArticulation.normal,
            );
            await open();
            await tester.tap(find.text('Technique'));
            await tester.pumpAndSettle();
            final next = variant == family
                ? DrumKit.defaultTechnique(DrumKit.variants[family]![1])
                : DrumTechnique.standard;
            await tester.tap(find.widgetWithText(MenuItemButton, next.label));
            await tester.pumpAndSettle();
            note = box
                .read(editorControllerProvider)
                .selectedMeasure
                .noteById('target')!;
            expect(note.instrumentId, DrumKit.variantId(family, next));
            expect(note.technique, next);
            expect(note.tick, 480);
            expect(
              box.read(editorControllerProvider).selectedMeasure.notes,
              hasLength(2),
            );
            expect(
              box
                  .read(editorControllerProvider)
                  .selectedMeasure
                  .noteById('neighbour'),
              same(neighbour),
            );
            expect(
              box
                  .read(editorControllerProvider)
                  .expandedInstrumentFamilies
                  .contains(family),
              expanded,
            );
            editor.undo();
            await tester.pumpAndSettle();
            expect(
              box
                  .read(editorControllerProvider)
                  .selectedMeasure
                  .noteById('target')!
                  .instrumentId,
              variant,
            );
            expect(box.read(editorControllerProvider).selectedMeasureId, bar);
          }
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
