import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_sheet_view.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  bool sequencer = false,
}) async {
  final root = ProviderContainer.test();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: root, child: const OstinatoApp()),
  );
  await tester.pumpAndSettle();
  if (sequencer) {
    await tester.tap(find.text('SEQUENCER'));
    await tester.pumpAndSettle();
  }
  return ProviderScope.containerOf(
    tester.element(
      sequencer ? find.byType(NotationCanvas) : find.byType(NotationSheetView),
    ),
    listen: false,
  );
}

Offset measurePoint(WidgetTester tester, int measureIndex) {
  return tester.getCenter(find.byKey(ValueKey('sheet-measure-$measureIndex')));
}

Future<void> openMeasureMenu(WidgetTester tester, int measureIndex) async {
  await tester.tapAt(
    measurePoint(tester, measureIndex),
    buttons: kSecondaryButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

Future<void> addMeasureFromMenu(WidgetTester tester, int measureIndex) async {
  await openMeasureMenu(tester, measureIndex);
  await tester.tap(find.text('Add measure after'));
  await tester.pumpAndSettle();
}

Finder get staff => find
    .byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is StaffPainter,
    )
    .first;

Offset noteCell(WidgetTester tester, {int row = 0, int tick = 0}) {
  final canvas = find.byType(NotationCanvas);
  final geometry = tester.widget<NotationCanvas>(canvas).geometry;
  return tester.getTopLeft(canvas) +
      geometry.cellRectFor(measureIndex: 0, rowIndex: row, tick: tick).center;
}

void main() {
  testWidgets('tool navigation respects reduced motion and keeps the editor', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    container.read(editorControllerProvider.notifier).setZoomPercent(130);
    await tester.pumpAndSettle();

    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();

    for (final (open, back) in [
      ('Open standalone metronome', find.byTooltip('Return to groove editor')),
      ('Open rhythm dictation', find.text('Back to editor')),
    ]) {
      await tester.tap(find.byTooltip(open));
      await tester.pump();
      final route = ModalRoute.of(tester.element(back));
      expect(route?.animation?.status, AnimationStatus.completed);
      expect(route?.transitionDuration, Duration.zero);
      await tester.tap(back);
      await tester.pumpAndSettle();

      final editor = find.byType(NotationSheetView);
      expect(editor, findsOneWidget);
      expect(
        ProviderScope.containerOf(tester.element(editor), listen: false),
        same(container),
      );
      expect(container.read(editorControllerProvider).zoomPercent, 130);
    }
  });

  for (final surface in ['Sheet', 'staff editor', 'sequencer grid']) {
    testWidgets('$surface creates a loop from a partial-height drag', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: surface != 'Sheet');
      final Offset from;
      final Offset to;
      final int buttons;
      if (surface == 'sequencer grid') {
        from = noteCell(tester).translate(-8, -14);
        to = noteCell(tester, tick: 480).translate(5, 14);
        buttons = kSecondaryButton;
      } else {
        final paint =
            tester.widget<CustomPaint>(staff).painter! as StaffPainter;
        final left = tester.getTopLeft(staff);
        final y = (88 - 15) * StaffPainter.scale;
        from = left + Offset(paint.xForTimelineTick(0) - 32, y - 26);
        to = left + Offset(paint.xForTimelineTick(480) + 8, y + 15);
        buttons = kPrimaryButton;
      }
      final drag = await tester.startGesture(
        from,
        buttons: buttons,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(Offset.lerp(from, to, .5)!);
      await tester.pump();
      await drag.moveTo(to);
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();

      final state = container.read(editorControllerProvider);
      expect(state.selectedNotes, hasLength(2));
      expect(state.selectionRange?.endTick, 480);
      expect(state.loopRange?.startTick, 0);
      expect(state.loopRange!.endTick, greaterThan(480));
    });
  }

  testWidgets('compact grid keeps instrument row and transport reachable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.tap(find.text('SEQUENCER'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play pattern').hitTestable(), findsOneWidget);
    expect(find.text('SHEET').hitTestable(), findsOneWidget);
    final hiHat = find.text('Hi-Hat');
    await tester.ensureVisible(hiHat);
    await tester.pumpAndSettle();
    expect(hiHat.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'measure context menu adds a bar, confirms deletion, undoes and guards the last bar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester);
      final original = container.read(editorControllerProvider).pattern;
      final secondId = original.measures[1].id;

      await openMeasureMenu(tester, 0);
      expect(find.text('Add measure after'), findsOneWidget);
      expect(find.text('Delete measure'), findsOneWidget);
      await tester.tap(find.text('Add measure after'));
      await tester.pumpAndSettle();
      final afterAdd = container.read(editorControllerProvider).pattern;
      expect(afterAdd.measureCount, 3);
      expect(afterAdd.measures[1].id, isNot(secondId));
      expect(afterAdd.measures[2].id, secondId);
      expect(
        container.read(editorControllerProvider).selectedMeasureId,
        afterAdd.measures[1].id,
      );
      container.read(editorControllerProvider.notifier).undo();
      await tester.pumpAndSettle();
      expect(
        container
            .read(editorControllerProvider)
            .pattern
            .measures
            .map((m) => m.id),
        original.measures.map((m) => m.id),
      );

      await openMeasureMenu(tester, 1);
      await tester.tap(find.text('Delete measure'));
      await tester.pumpAndSettle();
      expect(find.text('Delete measure 2?'), findsOneWidget);
      expect(
        PatternCodec.encode(container.read(editorControllerProvider).pattern),
        PatternCodec.encode(original),
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        PatternCodec.encode(container.read(editorControllerProvider).pattern),
        PatternCodec.encode(original),
      );

      await openMeasureMenu(tester, 1);
      await tester.tap(find.text('Delete measure'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete measure'));
      await tester.pumpAndSettle();
      expect(
        container.read(editorControllerProvider).pattern.measures.single.id,
        original.measures.first.id,
      );

      await openMeasureMenu(tester, 0);
      final lastDelete = tester.widget<MenuItemButton>(
        find.widgetWithText(MenuItemButton, 'Delete measure'),
      );
      expect(lastDelete.onPressed, isNull);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      container.read(editorControllerProvider.notifier).undo();
      await tester.pumpAndSettle();
      expect(
        container
            .read(editorControllerProvider)
            .pattern
            .measures
            .map((m) => m.id),
        original.measures.map((m) => m.id),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Kit hides score notes in every voicing and restores them without deleting music',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester);
      final controller = container.read(editorControllerProvider.notifier);
      final original = container.read(editorControllerProvider).pattern;
      StaffPainter painter() =>
          tester.widget<CustomPaint>(staff).painter! as StaffPainter;
      for (final mode in StaffVoicing.values) {
        controller.setVoicing(mode);
        final hat = original.measures.first.notes.firstWhere(
          (note) => note.instrumentId == 'hi-hat',
        );
        controller.selectNote(
          measureId: original.measures.first.id,
          noteId: hat.id,
        );
        await tester.pumpAndSettle();
        controller.toggleInstrument('hi-hat');
        await tester.pumpAndSettle();
        expect(
          painter().pattern.measures
              .expand((m) => m.notes)
              .any((n) => n.instrumentId == 'hi-hat'),
          isFalse,
        );
        expect(
          painter().noteAt(
            const Offset(102 * StaffPainter.scale, 78 * StaffPainter.scale),
          ),
          isNull,
        );
        expect(container.read(editorControllerProvider).selection, isNull);
        expect(
          container.read(editorControllerProvider).pattern,
          same(original),
        );
        controller.toggleInstrument('hi-hat');
        await tester.pumpAndSettle();
        expect(
          painter().pattern.measures.first.notes.length,
          original.measures.first.notes.length,
        );
        expect(
          painter()
              .noteAt(
                const Offset(102 * StaffPainter.scale, 78 * StaffPainter.scale),
              )
              ?.noteId,
          hat.id,
        );
      }
      controller.toggleInstrument('hi-hat');
      controller.toggleInstrument('snare');
      await tester.pumpAndSettle();
      expect(painter().voices, [1]);
      expect(
        painter().pattern.measures
            .expand((m) => m.notes)
            .every((n) => n.instrumentId == 'kick'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('voicing menu updates the Sheet painter and editor state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    for (final mode in [
      StaffVoicing.linear,
      StaffVoicing.drumsCymbals,
      StaffVoicing.handsFeet,
    ]) {
      await tester.tap(find.byTooltip('Score voicing'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<StaffVoicing>, mode.label),
      );
      await tester.pumpAndSettle();
      final score = tester.widget<CustomPaint>(staff);
      expect((score.painter! as StaffPainter).voicing, mode);
      expect(container.read(editorControllerProvider).voicing, mode);
    }
    expect(tester.widget<CustomPaint>(staff).painter, isA<StaffPainter>());
    expect(tester.takeException(), isNull);
  });
  testWidgets('desktop shell renders notation and working transport controls', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);

    expect(find.text('OSTINATO'), findsOneWidget);
    expect(find.text('New Groove'), findsWidgets);
    expect(find.byType(NotationSheetView), findsOneWidget);
    expect(find.byTooltip('Play pattern'), findsOneWidget);
    expect(find.byKey(const Key('add-measure')), findsNothing);
    expect(find.text('UNSAVED CHANGES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adding a measure updates the chart and can be undone', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    expect(container.read(editorControllerProvider).pattern.measureCount, 2);

    await addMeasureFromMenu(tester, 1);

    expect(container.read(editorControllerProvider).pattern.measureCount, 3);
    expect(find.text('03 / 03'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();

    expect(container.read(editorControllerProvider).pattern.measureCount, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('note context selects a hit, deletes it and supports undo', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    final int initialNotes = container
        .read(editorControllerProvider)
        .pattern
        .totalNotes;

    await tester.tapAt(
      noteCell(tester),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    EditorState selected = container.read(editorControllerProvider);
    expect(selected.selection, isNotNull);
    expect(selected.selectedInstrument?.id, 'hi-hat');
    await tester.tap(find.text('Delete hit'));
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.totalNotes,
      initialNotes - 1,
    );

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.totalNotes,
      initialNotes,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile shell fits without overflow and shows unsaved status', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);

    expect(find.text('OSTINATO'), findsOneWidget);
    expect(find.byType(NotationSheetView), findsOneWidget);
    expect(find.byKey(const Key('add-measure')), findsNothing);
    expect(find.text('UNSAVED CHANGES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('help dialog opens and remains usable at phone width', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Help and shortcuts'));
    await tester.pumpAndSettle();

    expect(find.text('How to use Ostinato'), findsOneWidget);
    expect(find.textContaining('Space plays/stops'), findsOneWidget);

    await tester.tap(find.text('Back to score'));
    await tester.pumpAndSettle();
    expect(find.byType(NotationSheetView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('masthead actions stay pinned to the right edge', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);

    final Rect help = tester.getRect(find.byTooltip('Help and shortcuts'));
    expect(help.right, closeTo(1412, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('help dialog remains usable in a short landscape viewport', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Help and shortcuts'));
    await tester.pumpAndSettle();

    expect(find.text('How to use Ostinato'), findsOneWidget);
    expect(find.text('Back to score'), findsOneWidget);

    await tester.tap(find.text('Back to score'));
    await tester.pumpAndSettle();
    expect(find.byType(NotationSheetView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard delete and undo operate on the selected hit', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    final int initialNotes = container
        .read(editorControllerProvider)
        .pattern
        .totalNotes;

    await tester.tapAt(
      noteCell(tester),
      buttons: kTertiaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(container.read(editorControllerProvider).selection, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.totalNotes,
      initialNotes - 1,
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.totalNotes,
      initialNotes,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(container.read(editorControllerProvider).selection, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sequencer keyboard cursor writes and removes an empty step', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    final focus = find.descendant(
      of: find.byType(NotationCanvas),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Focus && widget.focusNode?.debugLabel == 'step-sequencer',
      ),
    );
    tester.widget<Focus>(focus).focusNode!.requestFocus();
    await tester.pumpAndSettle();

    final before = container.read(editorControllerProvider).pattern.totalNotes;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.totalNotes,
      before + 1,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(container.read(editorControllerProvider).pattern.totalNotes, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing meter asks before removing hits and is undoable', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    final painter = tester.widget<CustomPaint>(staff).painter! as StaffPainter;
    final signature =
        tester.getTopLeft(staff) +
        Offset(73 * StaffPainter.scale, 108 * StaffPainter.scale);
    expect(painter.pattern.measureCount, 1);
    await tester.tapAt(signature);
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      await tester.tap(find.bySemanticsLabel('2/4'));
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.text('Set meter'));
    await tester.pumpAndSettle();

    expect(find.text('Change to 2/4?'), findsOneWidget);
    await tester.tap(find.text('Change meter'));
    await tester.pumpAndSettle();

    final EditorState changed = container.read(editorControllerProvider);
    expect(changed.selectedTimeSignature, TimeSignature.twoFour);
    expect(
      changed.selectedMeasure.notes.every((note) => note.endTick <= 1920),
      isTrue,
    );

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).selectedTimeSignature,
      TimeSignature.fourFour,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hovering the project name glows like the meter', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    final Finder name = find.byKey(const Key('project-name'));
    final Finder label = find.descendant(of: name, matching: find.byType(Text));
    expect(DefaultTextStyle.of(tester.element(label)).style.shadows, isNull);

    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(name));
    await tester.pumpAndSettle();

    expect(
      DefaultTextStyle.of(tester.element(label)).style.shadows,
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unchanged project name opens no dialog', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('project-name')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-name-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'New Groove',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Rename this project'), findsNothing);
    expect(find.byKey(const Key('project-name-field')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a changed project name can rename the open project', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('project-name')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'Slow Pocket',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Rename this project'), findsOneWidget);
    expect(find.text('Create new project'), findsOneWidget);
    await tester.tap(find.text('Rename this project'));
    await tester.pumpAndSettle();

    expect(
      container.read(editorControllerProvider).pattern.name,
      'Slow Pocket',
    );
    expect(find.byKey(const Key('project-name-field')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a changed project name can start a new project tab', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('project-name')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'Fresh Beat',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create new project'));
    await tester.pumpAndSettle();

    // The edited tab keeps its own name; the new project opens beside it.
    expect(container.read(editorControllerProvider).pattern.name, 'New Groove');
    expect(find.text('Fresh Beat'), findsWidgets);
    expect(find.text('New Groove'), findsWidgets);
    expect(container.read(editorControllerProvider).pattern.measureCount, 2);
    expect(tester.takeException(), isNull);
  });
}
