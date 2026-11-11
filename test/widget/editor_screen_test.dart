import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/studio_menu.dart';

Future<void> pumpApp(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const OstinatoApp()),
  );
  await tester.pumpAndSettle();
}

/// Ð¢Ð¾Ñ‡ÐºÐ° Ð¿ÑƒÑÑ‚Ð¾Ð³Ð¾ Ð¼ÐµÑÑ‚Ð° Ñ‚Ð°ÐºÑ‚Ð°: Ð¿Ð¾Ð»Ð¾ÑÐ° Ð½Ð°Ð´ ÑÐµÑ‚ÐºÐ¾Ð¹, Ð³Ð´Ðµ Ð½ÐµÑ‚ Ð½Ð¸ Ð¾Ð´Ð½Ð¾Ð¹ ÐºÐ»ÐµÑ‚ÐºÐ¸.
Offset measurePoint(WidgetTester tester, int measureIndex) {
  final geometry = tester
      .widget<NotationCanvas>(find.byType(NotationCanvas))
      .geometry;
  final measure = geometry.measures[measureIndex];
  return tester.getTopLeft(find.byKey(const Key('notation-canvas'))) +
      Offset(measure.left + measure.width / 2, geometry.gridTop / 2);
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
  await tester.tap(find.text('Add measure'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('compact grid keeps Kit and inline add reachable by scrolling', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    await pumpApp(tester, container);
    await tester.ensureVisible(find.byTooltip('Visible instrument rows'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Visible instrument rows'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(CheckedPopupMenuItem<String>, 'High Tom'),
    );
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<String>, 'High Tom'),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).visibleInstrumentIds,
      contains('high-tom'),
    );
    expect(find.byKey(const Key('add-measure')), findsNothing);
    await addMeasureFromMenu(tester, 0);
    expect(container.read(editorControllerProvider).pattern.measureCount, 3);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'measure context menu adds a bar, confirms deletion, undoes and guards the last bar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      await pumpApp(tester, container);
      final original = container.read(editorControllerProvider).pattern;
      final secondId = original.measures[1].id;

      await openMeasureMenu(tester, 0);
      expect(find.text('Add measure'), findsOneWidget);
      expect(find.text('Delete measure'), findsOneWidget);
      final addItem = tester.widget<MenuItemButton>(
        find.widgetWithText(MenuItemButton, 'Add measure'),
      );
      expect(
        addItem.style?.foregroundColor?.resolve(<WidgetState>{}),
        studioMenuAccent,
      );
      await tester.tap(find.text('Add measure'));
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
      expect(container.read(editorControllerProvider).pattern, same(original));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).pattern, same(original));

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
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      await pumpApp(tester, container);
      final controller = container.read(editorControllerProvider.notifier);
      final original = container.read(editorControllerProvider).pattern;
      StaffPainter painter() =>
          tester
                  .widget<CustomPaint>(find.byKey(const Key('staff-score')))
                  .painter!
              as StaffPainter;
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
        await tester.ensureVisible(find.byTooltip('Visible instrument rows'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Visible instrument rows'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'Hi-Hat'),
        );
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
        await tester.ensureVisible(find.byTooltip('Visible instrument rows'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Visible instrument rows'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'Hi-Hat'),
        );
        await tester.pumpAndSettle();
        expect(painter().pattern.totalNotes, original.totalNotes);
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
  testWidgets(
    'voicing menu updates the score and enlarged noteheads remain selectable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      await pumpApp(tester, container);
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
        final score = tester.widget<CustomPaint>(
          find.byKey(const Key('staff-score')),
        );
        expect((score.painter! as StaffPainter).voicing, mode);
        expect(container.read(editorControllerProvider).voicing, mode);
      }
      final topLeft = tester.getTopLeft(find.byKey(const Key('staff-score')));
      await tester.tapAt(
        topLeft +
            const Offset(102 * StaffPainter.scale, 78 * StaffPainter.scale),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(editorControllerProvider).selectedInstrument?.id,
        'hi-hat',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('desktop shell renders notation and working transport controls', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);

    expect(find.text('OSTINATO'), findsOneWidget);
    expect(find.text('New Groove'), findsOneWidget);
    expect(find.byKey(const Key('notation-canvas')), findsOneWidget);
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
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    expect(container.read(editorControllerProvider).pattern.measureCount, 2);

    await addMeasureFromMenu(tester, 1);

    expect(container.read(editorControllerProvider).pattern.measureCount, 3);
    expect(find.text('03 / 03'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();

    expect(container.read(editorControllerProvider).pattern.measureCount, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tapping a hit drives selection, articulation, delete, and undo',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ProviderContainer container = ProviderContainer.test();
      addTearDown(container.dispose);

      await pumpApp(tester, container);
      final int initialNotes = container
          .read(editorControllerProvider)
          .pattern
          .totalNotes;

      final Finder canvas = find.byKey(const Key('notation-canvas'));
      final Offset topLeft = tester.getTopLeft(canvas);
      await tester.tapAt(topLeft + const Offset(9, 95));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      EditorState selected = container.read(editorControllerProvider);
      expect(selected.selection, isNotNull);
      expect(selected.selectedInstrument?.id, 'hi-hat');
      expect(find.byTooltip('Delete selected note'), findsOneWidget);

      await tester.tap(find.byTooltip('Ghost'));
      await tester.pumpAndSettle();
      selected = container.read(editorControllerProvider);
      expect(selected.selectedNote?.articulation, NoteArticulation.ghost);

      await tester.tap(find.byTooltip('Delete selected note'));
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
    },
  );

  testWidgets('mobile shell fits without overflow and shows unsaved status', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);

    expect(find.text('OSTINATO'), findsOneWidget);
    expect(find.byKey(const Key('notation-canvas')), findsOneWidget);
    expect(find.byKey(const Key('add-measure')), findsNothing);
    expect(find.text('UNSAVED CHANGES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('help dialog opens and remains usable at phone width', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    await tester.tap(find.byTooltip('Help and shortcuts'));
    await tester.pumpAndSettle();

    expect(find.text('How to use Ostinato'), findsOneWidget);
    expect(find.textContaining('Space plays/stops'), findsOneWidget);

    await tester.tap(find.text('Back to score'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notation-canvas')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('masthead actions stay pinned to the right edge', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);

    final Rect help = tester.getRect(find.byTooltip('Help and shortcuts'));
    expect(help.right, closeTo(1412, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('help dialog remains usable in a short landscape viewport', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    await tester.tap(find.byTooltip('Help and shortcuts'));
    await tester.pumpAndSettle();

    expect(find.text('How to use Ostinato'), findsOneWidget);
    expect(find.text('Back to score'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Back to score'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notation-canvas')), findsOneWidget);
  });

  testWidgets('keyboard delete and undo operate on the selected hit', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    final int initialNotes = container
        .read(editorControllerProvider)
        .pattern
        .totalNotes;

    final Finder canvas = find.byKey(const Key('notation-canvas'));
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(9, 95));
    await tester.pump(const Duration(milliseconds: 350));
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

  testWidgets('changing meter asks before removing hits and is undoable', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    await tester.tap(find.byTooltip('Time signature for the selected measure'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2/4'));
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
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
    final Finder name = find.byKey(const Key('project-name'));
    final Finder label = find.descendant(of: name, matching: find.byType(Text));
    expect(tester.widget<Text>(label).style?.shadows, isNull);

    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(name));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(label).style?.shadows, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unchanged project name opens no dialog', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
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
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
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
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);

    await pumpApp(tester, container);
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
