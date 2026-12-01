import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/score_view.dart';

DrumPattern _scorePattern({String instrumentId = 'kick', int duration = 240}) {
  return createInitialPattern().copyWith(
    kitInstrumentIds: <String>[instrumentId],
    measures: <Measure>[
      Measure(
        id: 'keyboard-measure',
        timeSignature: const TimeSignature(4, 4),
        notes: <DrumNote>[
          DrumNote(
            id: 'note-a',
            instrumentId: instrumentId,
            tick: 0,
            durationTicks: duration,
          ),
        ],
      ),
    ],
  );
}

void main() {
  testWidgets(
    'right-click activates preview between instrument rows in an empty score',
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
            createInitialPattern().copyWith(
              kitInstrumentIds: const <String>['kick'],
              measures: <Measure>[
                Measure(
                  id: 'keyboard-measure',
                  timeSignature: const TimeSignature(4, 4),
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
                focusedMeasureId: 'keyboard-measure',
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
      final Offset point = canvas.localToGlobal(
        Offset(painter().xForTimelineTick(480), painter().staffTop + 40),
      );

      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      expect(
        painter().notePreview,
        isNotNull,
        reason: 'an explicit right-click in an empty score snaps to the nearest instrument row',
      );
      expect(
        box.read(editorControllerProvider).pattern.measures.single.notes,
        isEmpty,
      );
    },
  );

  testWidgets('click then plain arrows only navigate the score preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    box.read(editorControllerProvider.notifier).openPattern(_scorePattern());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'keyboard-measure',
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
    final NoteSelection note = const NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'note-a',
    );
    final Offset notePoint = canvas.localToGlobal(
      painter().noteCenterFor(note)!,
    );
    await tester.tapAt(notePoint, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedNotes, contains(note));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .musicalPosition,
      MusicalPosition.fromTicks(0),
    );

    final Offset blankStaffPoint = canvas.localToGlobal(
      Offset(
        painter().xForTimelineTick(240),
        painter().noteCenterFor(note)!.dy,
      ),
    );
    await tester.tapAt(
      blankStaffPoint,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedNotes, contains(note));
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .tick,
      0,
      reason:
          'preview navigation may select an encountered note, never move it',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(painter().notePreview?.tick, 240);
    expect(box.read(editorControllerProvider).selectedNotes, isEmpty);
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .tick,
      0,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedNotes, contains(note));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      box.read(editorControllerProvider).selectedNotes,
      isEmpty,
      reason: 'a cursor-acquired note selection is temporary around Ctrl',
    );
  });

  testWidgets(
    'preview navigation selects notes crossed between coarse grid points',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ProviderContainer box = ProviderContainer.test();
      addTearDown(box.dispose);
      final pattern = _scorePattern().copyWith(
        measures: <Measure>[
          Measure(
            id: 'keyboard-measure',
            timeSignature: const TimeSignature(4, 4),
            notes: <DrumNote>[
              DrumNote(
                id: 'crossed-note',
                instrumentId: 'kick',
                tick: 1440,
                durationTicks: 120,
              ),
            ],
          ),
        ],
      );
      final controller = box.read(editorControllerProvider.notifier);
      controller.openPattern(pattern);
      controller.setPlacementDuration(960);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScoreView(
                focusedMeasureId: 'keyboard-measure',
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
      final NoteSelection ref = const NoteSelection(
        measureId: 'keyboard-measure',
        noteId: 'crossed-note',
      );
      final Offset noteCenter = painter().noteCenterFor(ref)!;
      final Offset start = canvas.localToGlobal(
        Offset(painter().xForTimelineTick(1920), noteCenter.dy),
      );
      await tester.tapAt(
        start,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(painter().notePreview?.tick, 1920);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedNotes, contains(ref));
      expect(painter().notePreview?.tick, 1440);
      expect(
        box
            .read(editorControllerProvider)
            .pattern
            .measureById('keyboard-measure')!
            .noteById('crossed-note')!
            .tick,
        1440,
        reason: 'preview movement selects the crossed note without moving it',
      );
    },
  );

  testWidgets('pointer focus loss completes an in-progress Ctrl move', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    box.read(editorControllerProvider.notifier).openPattern(_scorePattern());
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
                    focusedMeasureId: 'keyboard-measure',
                    onMeasureTimeRequest: (_, _) {},
                  ),
                ),
                const TextButton(onPressed: null, child: Text('Outside score')),
              ],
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
    final NoteSelection note = const NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'note-a',
    );
    await tester.tapAt(
      canvas.localToGlobal(painter().noteCenterFor(note)!),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.tap(find.text('Outside score'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .musicalPosition,
      MusicalPosition.fromTicks(60),
    );
  });

  testWidgets('Ctrl arrows move selected notes, then commit once on release', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    box.read(editorControllerProvider.notifier).openPattern(_scorePattern());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'keyboard-measure',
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
    final NoteSelection note = const NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'note-a',
    );
    await tester.tapAt(
      canvas.localToGlobal(painter().noteCenterFor(note)!),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .tick,
      0,
      reason: 'music remains untouched while Ctrl is held',
    );
    expect(
      painter().noteCenterFor(note),
      isNotNull,
      reason: 'the in-progress score projection still paints the note',
    );

    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .musicalPosition,
      MusicalPosition.fromTicks(60),
    );
    expect(box.read(editorControllerProvider).canUndo, isTrue);
    box.read(editorControllerProvider.notifier).undo();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .tick,
      0,
    );
  });

  testWidgets('E stays preview-only while Ctrl arrows move notes globally', (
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
        .openPattern(_scorePattern(instrumentId: 'crash'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'keyboard-measure',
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
    final NoteSelection note = const NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'note-a',
    );
    await tester.tapAt(
      canvas.localToGlobal(painter().noteCenterFor(note)!),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .durationTicks,
      isNot(240),
    );

    final Offset oldCenter = painter().noteCenterFor(note)!;
    await tester.tapAt(
      canvas.localToGlobal(
        Offset(painter().xForTimelineTick(480), oldCenter.dy),
      ),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      canvas.localToGlobal(oldCenter),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(box.read(editorControllerProvider).selectedNotes, contains(note));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'crash',
      reason: 'E alone must not move selected musical events',
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .instrumentId,
      'crash',
    );

    await tester.tapAt(
      canvas.localToGlobal(painter().noteCenterFor(note)!),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      painter().pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'china',
      reason: 'Ctrl moves through the complete instrument order',
    );
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'crash',
      reason: 'the move stays transient until Ctrl is released',
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
    await tester.pumpAndSettle();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'crash',
      reason: 'releasing E does not commit a Ctrl move',
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'china',
    );
  });

  testWidgets('Ctrl+mouse wheel moves a selected note between instruments', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ProviderContainer box = ProviderContainer.test();
    addTearDown(box.dispose);
    box.read(editorControllerProvider.notifier).openPattern(_scorePattern());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ScoreView(
              focusedMeasureId: 'keyboard-measure',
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
    final NoteSelection note = const NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'note-a',
    );
    await tester.tapAt(
      canvas.localToGlobal(painter().noteCenterFor(note)!),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: canvas.localToGlobal(painter().noteCenterFor(note)!),
        scrollDelta: const Offset(0, -120),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      painter().pattern
          .measureById('keyboard-measure')!
          .notes
          .single
          .instrumentId,
      'low-tom',
      reason: 'Ctrl+wheel previews an upward move on the selected note',
    );
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .instrumentId,
      'kick',
      reason: 'the move stays transient until Ctrl is released',
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measureById('keyboard-measure')!
          .noteById('note-a')!
          .instrumentId,
      'low-tom',
    );
  });
}
