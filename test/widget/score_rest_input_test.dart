import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';
import 'package:ostinato/features/editor/presentation/widgets/score_view.dart';

import '../domain/entered_rests_test.dart' show restFixture, entered;

void main() {
  testWidgets(
    'duration and Rest controls return W input to the retained score position',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final controller = box.read(editorControllerProvider.notifier);
      controller.openPattern(restFixture());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: ScoreView(
                      focusedMeasureId: 'rest-bar',
                      onMeasureTimeRequest: (_, _) {},
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => controller.setPlacementDuration(960),
                        child: const Text('Quarter input'),
                      ),
                      TextButton(
                        onPressed: () => controller.setPlacementDuration(240),
                        child: const Text('Sixteenth input'),
                      ),
                      TextButton(
                        onPressed: controller.toggleRest,
                        child: const Text('Rest input'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter painter() =>
          tester.widget<CustomPaint>(paint).painter! as StaffPainter;
      final canvas = tester.renderObject<RenderBox>(paint);
      final point = canvas.localToGlobal(
        Offset(painter().xForTimelineTick(240), painter().staffTop + 40),
      );
      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rest input'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quarter input'));
      await tester.pumpAndSettle();
      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      // 240 was the old cursor value. The quarter preview must snap to 0 just
      // as insertion does, instead of displaying a different destination.
      expect(painter().notePreview!.tick, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .single
            .durationTicks,
        960,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sixteenth input'));
      await tester.pumpAndSettle();
      final Offset secondRestPoint = canvas.localToGlobal(
        Offset(painter().xForTimelineTick(960), painter().staffTop + 40),
      );
      await tester.tapAt(
        secondRestPoint,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .map((r) => (r.tick, r.durationTicks)),
        [(0, 960), (960, 240)],
      );
      expect(
        entered(
          box.read(editorControllerProvider).selectedMeasure,
          StaffVoicing.handsFeet,
        ).map((t) => t.duration),
        [960, 240],
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
  testWidgets(
    'R previews, W enters visible sixteenths, V does nothing, Q removes',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      box.read(editorControllerProvider.notifier).openPattern(restFixture());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScoreView(
                focusedMeasureId: 'rest-bar',
                onMeasureTimeRequest: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter painter() =>
          tester.widget<CustomPaint>(paint).painter! as StaffPainter;
      final canvas = tester.renderObject<RenderBox>(paint);
      final point = canvas.localToGlobal(
        Offset(painter().xForTimelineTick(480), painter().staffTop + 40),
      );
      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(painter().notePreview, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).placementIsRest, isTrue);
      expect(painter().notePreview?.isRest, isTrue);
      final restInstrument = painter().notePreview!.instrument.id;
      final restY = painter().notePreview!.center.dy;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(painter().notePreview!.center.dy, lessThan(restY));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(painter().notePreview!.instrument.id, restInstrument);
      expect(painter().notePreview!.center.dy, restY);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedMeasure.rests, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .single
            .durationTicks,
        240,
      );
      expect(
        entered(
          painter().pattern.measures.single,
          StaffVoicing.handsFeet,
        ).single.duration,
        240,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .map((r) => (r.tick, r.durationTicks)),
        [(480, 240), (720, 240)],
      );
      expect(
        entered(
          painter().pattern.measures.single,
          StaffVoicing.handsFeet,
        ).map((t) => t.duration),
        [240, 240],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.pumpAndSettle();
      expect(
        box.read(editorControllerProvider).selectedMeasure.rests.length,
        1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).placementIsRest, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'automatically engraved rests can be hovered and removed with Q',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ProviderContainer box = ProviderContainer.test();
      addTearDown(box.dispose);
      box
          .read(editorControllerProvider.notifier)
          .openPattern(
            restFixture(
              notes: const <DrumNote>[
                DrumNote(
                  id: 'auto-start',
                  instrumentId: 'kick',
                  tick: 0,
                  durationTicks: 240,
                ),
                DrumNote(
                  id: 'auto-end',
                  instrumentId: 'kick',
                  tick: 1920,
                  durationTicks: 240,
                ),
              ],
            ),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScoreView(
                focusedMeasureId: 'rest-bar',
                onMeasureTimeRequest: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final Finder paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter painter() =>
          tester.widget<CustomPaint>(paint).painter! as StaffPainter;
      final RenderBox canvas = tester.renderObject<RenderBox>(paint);
      final Measure measure = box
          .read(editorControllerProvider)
          .selectedMeasure;
      final plan = StaffRhythm.plan(measure, StaffVoicing.handsFeet);
      final automaticTokens = plan.voices
          .expand((voice) => voice.tokens)
          .where(
            (token) =>
                token.isRest &&
                !token.isSpacer &&
                !token.isMeasureRest &&
                token.restSourceIds.isEmpty,
          )
          .toList();
      expect(automaticTokens, isNotEmpty);
      final positions = StaffRestLayout.positions(
        plan,
        (tick) =>
            painter().xForTimelineTick(tick.toDouble()) / StaffPainter.scale,
        staffTop: painter().staffTop,
      );
      final token = automaticTokens.first;
      final Offset origin = positions[token]!;
      final Offset point = canvas.localToGlobal(origin * StaffPainter.scale);
      expect(
        painter().restAt(origin * StaffPainter.scale)?.automaticKey,
        isNotNull,
      );
      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(painter().notePreview?.isRestTarget, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.pumpAndSettle();
      final updated = box.read(editorControllerProvider).selectedMeasure;
      expect(updated.notation.suppressedAutoRestKeys, isNotEmpty);
      final updatedAutoRests = StaffRhythm.plan(updated, StaffVoicing.handsFeet)
          .voices
          .expand((voice) => voice.tokens)
          .where(
            (rest) =>
                rest.isRest &&
                !rest.isSpacer &&
                !rest.isMeasureRest &&
                rest.restSourceIds.isEmpty,
          );
      expect(updatedAutoRests.length, lessThan(automaticTokens.length));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  testWidgets('a note remains directly selectable over an overlapping rest', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    box
        .read(editorControllerProvider.notifier)
        .openPattern(
          restFixture(
            notes: const <DrumNote>[
              DrumNote(
                id: 'snare-hit',
                instrumentId: 'snare',
                tick: 0,
                durationTicks: 240,
              ),
            ],
            rests: const <StaffRest>[
              StaffRest(
                id: 'hat-rest',
                instrumentId: 'hi-hat',
                tick: 0,
                durationTicks: 960,
              ),
            ],
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'rest-bar',
              onMeasureTimeRequest: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Finder paint = find.byWidgetPredicate(
      (Widget widget) =>
          widget is CustomPaint && widget.painter is StaffPainter,
    );
    StaffPainter painter() =>
        tester.widget<CustomPaint>(paint).painter! as StaffPainter;
    final RenderBox canvas = tester.renderObject<RenderBox>(paint);
    const NoteSelection reference = NoteSelection(
      measureId: 'rest-bar',
      noteId: 'snare-hit',
    );
    final Offset noteCenter = painter().noteCenterFor(reference)!;
    expect(
      painter().restAt(noteCenter),
      isNotNull,
      reason: 'this fixture exercises overlapping note and rest hit regions',
    );
    await tester.tapAt(
      canvas.localToGlobal(noteCenter),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedNotes, {reference});
  });

  testWidgets('marquee selects multiple rests and Q removes them together', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    final controller = box.read(editorControllerProvider.notifier);
    controller.openPattern(
      restFixture(
        rests: const <StaffRest>[
          StaffRest(
            id: 'rest-a',
            instrumentId: 'kick',
            tick: 0,
            durationTicks: 240,
          ),
          StaffRest(
            id: 'rest-b',
            instrumentId: 'kick',
            tick: 480,
            durationTicks: 240,
          ),
          StaffRest(
            id: 'rest-c',
            instrumentId: 'kick',
            tick: 960,
            durationTicks: 240,
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'rest-bar',
              onMeasureTimeRequest: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Finder paint = find.byWidgetPredicate(
      (Widget widget) =>
          widget is CustomPaint && widget.painter is StaffPainter,
    );
    StaffPainter painter() =>
        tester.widget<CustomPaint>(paint).painter! as StaffPainter;
    final RenderBox canvas = tester.renderObject<RenderBox>(paint);
    final Offset start = canvas.localToGlobal(const Offset(2, 2));
    final Offset end = canvas.localToGlobal(
      Offset(canvas.size.width - 2, canvas.size.height - 2),
    );
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();
    expect(painter().selectedRestKeys, hasLength(3));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedMeasure.rests, isEmpty);
    expect(controller.state.canUndo, isTrue);
    controller.undo();
    expect(
      box.read(editorControllerProvider).selectedMeasure.rests,
      hasLength(3),
    );
    await tester.pump(const Duration(milliseconds: 150));
  });
}
