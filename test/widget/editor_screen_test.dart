import 'package:ostinato/app/studio_navigation.dart';
import 'package:ostinato/features/editor/domain/entities/playback_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/instrument_rail.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_sheet_view.dart';
import 'package:ostinato/features/editor/presentation/widgets/tempo_control.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/project_tabs.dart';

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  bool sequencer = false,
}) async {
  final root = ProviderContainer.test();
  root.read(studioNavigationProvider.notifier).editor();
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
      sequencer
          ? find.byWidgetPredicate(
              (widget) => widget is NotationCanvas && !widget.rulerOnly,
            )
          : find.byType(NotationSheetView),
    ),
    listen: false,
  );
}

Offset measurePoint(WidgetTester tester, int measureIndex) {
  return tester.getCenter(find.byKey(ValueKey('sheet-measure-$measureIndex')));
}

Future<void> selectSheetLayout(WidgetTester tester, String option) async {
  final sheet = find.byType(NotationSheetView);
  if (tester.widget<NotationSheetView>(sheet).paginated ==
      (option == 'Pages')) {
    return;
  }
  await tester.tap(find.text('SHEET'));
  await tester.pumpAndSettle();
}

Offset paperBarline(WidgetTester tester, int row) {
  final canvas = staffPainters.at(row);
  final painter = tester.widget<CustomPaint>(canvas).painter! as StaffPainter;
  final box = tester.renderObject<RenderBox>(canvas);
  return box.localToGlobal(
    Offset(
      (60 + painter.barWidth(0) - 8) * StaffPainter.scale,
      27.5 * StaffPainter.scale,
    ),
  );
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

Finder get staffPainters => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is StaffPainter,
);
Finder get staff => staffPainters.first;

Offset noteCell(WidgetTester tester, {int row = 0, int tick = 0}) {
  final canvas = find.byType(NotationCanvas);
  final geometry = tester.widget<NotationCanvas>(canvas).geometry;
  return tester.getTopLeft(canvas) +
      geometry.cellRectFor(measureIndex: 0, rowIndex: row, tick: tick).center;
}

void main() {
  for (final surface in ['grid', 'staff', 'sheet', 'pages']) {
    testWidgets(
      'Sticking context preserves selected notes and commits once from $surface',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = await pumpApp(
          tester,
          sequencer: surface == 'grid' || surface == 'staff',
        );
        if (surface == 'pages') await selectSheetLayout(tester, 'Pages');
        final editor = container.read(editorControllerProvider.notifier);
        final original = container.read(editorControllerProvider).pattern;
        final selected = {
          for (final n in original.measures.first.notes)
            if (n.instrumentId == 'hi-hat')
              NoteSelection(measureId: 'measure-1', noteId: n.id),
        };
        if (surface != 'grid') {
          editor.selectNotes(
            selected,
            origin: SelectionOrigin.objects,
            range: null,
          );
        }
        final externalSelection = surface == 'grid'
            ? {
                const NoteSelection(
                  measureId: 'measure-1',
                  noteId: 'note-hh-1-0',
                ),
              }
            : selected;
        await tester.pumpAndSettle();
        Offset target;
        if (surface == 'grid') {
          final canvas = tester.widget<NotationCanvas>(
            find.byType(NotationCanvas),
          );
          final box = tester.renderObject<RenderBox>(
            find.byType(NotationCanvas),
          );
          final row = canvas.geometry.instruments.indexWhere(
            (i) => i.id == 'hi-hat',
          );
          target = box.localToGlobal(
            canvas.geometry
                .cellRectFor(measureIndex: 0, rowIndex: row, tick: 0)
                .center,
          );
        } else if (surface == 'staff') {
          final painter =
              tester.widget<CustomPaint>(staff).painter! as StaffPainter;
          final box = tester.renderObject<RenderBox>(staff);
          target = box.localToGlobal(
            painter.noteCenterFor(
              const NoteSelection(
                measureId: 'measure-1',
                noteId: 'note-hh-1-0',
              ),
            )!,
          );
        } else {
          target = measurePoint(tester, 0);
        }
        await tester.tapAt(
          target,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        expect(find.text('Sticking'), findsOneWidget);
        expect(
          container.read(editorControllerProvider).selectedNotes,
          externalSelection,
        );
        await tester.tap(find.text('Sticking'));
        await tester.pumpAndSettle();
        expect(find.text('0 NOTES SELECTED'), findsOneWidget);
        await tester.tap(find.text('Select instrument'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hi-Hat').last);
        await tester.pumpAndSettle();
        expect(find.text('8 NOTES SELECTED'), findsOneWidget);
        expect(find.byTooltip('Sticking marks'), findsNothing);
        await tester.ensureVisible(find.text('ALL LEFT'));
        await tester.tap(find.text('ALL LEFT'));
        await tester.pumpAndSettle();
        expect(
          container.read(editorControllerProvider).pattern,
          same(original),
        );
        await tester.tap(find.text('Apply changes'));
        await tester.pumpAndSettle();
        final after = container.read(editorControllerProvider);
        expect(after.selectedNotes, externalSelection);
        expect(
          after.pattern.measures.first.notes
              .where((n) => n.instrumentId == 'hi-hat')
              .every((n) => n.sticking == StickingHand.left),
          isTrue,
        );
        expect(
          after.pattern.measures.first.notes
              .where((n) => n.instrumentId != 'hi-hat')
              .every((n) => n.sticking == null),
          isTrue,
        );
        editor.undo();
        expect(
          PatternCodec.encode(container.read(editorControllerProvider).pattern),
          PatternCodec.encode(original),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'flam toolbar dims distant selections silently and re-enables nearby notes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: true);
      final c = container.read(editorControllerProvider.notifier);
      c.selectNotes(
        {
          const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-1'),
          const NoteSelection(measureId: 'measure-1', noteId: 'note-snare-1-2'),
        },
        origin: SelectionOrigin.objects,
        range: null,
      );
      final original = container.read(editorControllerProvider).pattern;
      await tester.pumpAndSettle();
      final flam = find.byTooltip('Flam grace note');
      GestureDetector gesture() => tester.widget<GestureDetector>(
        find.descendant(of: flam, matching: find.byType(GestureDetector)).first,
      );
      Opacity opacity() => tester.widget<Opacity>(
        find.descendant(of: flam, matching: find.byType(Opacity)).first,
      );
      expect(gesture().onTap, isNull);
      expect(opacity().opacity, .38);
      await tester.tap(flam);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(
        identical(container.read(editorControllerProvider).pattern, original),
        isTrue,
      );
      expect(container.read(editorControllerProvider).canUndo, isFalse);
      c.selectNotes(
        {
          const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-1'),
          const NoteSelection(measureId: 'measure-1', noteId: 'note-snare-1-1'),
        },
        origin: SelectionOrigin.objects,
        range: null,
      );
      await tester.pumpAndSettle();
      expect(gesture().onTap, isNotNull);
      expect(opacity().opacity, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'flam toolbar toggles two selected instruments as one paired flam',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: true);
      final c = container.read(editorControllerProvider.notifier);
      c.addNote(measureId: 'measure-1', instrument: DrumKit.midTom, tick: 960);
      final tomId = container.read(editorControllerProvider).selection!.noteId;
      c.selectNotes(
        {
          NoteSelection(measureId: 'measure-1', noteId: tomId),
          const NoteSelection(measureId: 'measure-1', noteId: 'note-snare-1-1'),
        },
        origin: SelectionOrigin.objects,
        range: null,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Flam grace note'));
      await tester.pumpAndSettle();
      var note = container.read(editorControllerProvider).selectedNote!;
      expect(note.instrumentId, 'mid-tom');
      expect(note.graceGroup!.hits.single.instrumentId, 'snare');
      await tester.tap(find.byTooltip('Flam grace note'));
      await tester.pumpAndSettle();
      final restored = container.read(editorControllerProvider).pattern;
      expect(restored.totalNotes, 26);
      expect(restored.measures.first.noteById(tomId)!.graceGroup, isNull);
      expect(restored.measures.first.noteById('note-snare-1-1'), isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Playback mode menu filters notation in Sheet and Sequencer without changing the project',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester);
      final original = container.read(editorControllerProvider).pattern;
      await tester.tap(find.byTooltip('Playback mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Feet only'));
      await tester.pumpAndSettle();
      expect(
        container.read(editorControllerProvider).playbackFilter,
        PlaybackFilter.feet,
      );
      List<StaffPainter> painters() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<StaffPainter>()
          .toList();
      expect(painters(), isNotEmpty);
      for (final painter in painters()) {
        expect(
          painter.pattern.measures
              .expand((m) => m.notes)
              .every(
                (n) => PlaybackFilter.feet.includes(
                  DrumKit.requireById(n.instrumentId),
                ),
              ),
          isTrue,
        );
      }
      await selectSheetLayout(tester, 'Pages');
      expect(painters(), isNotEmpty);
      for (final painter in painters()) {
        expect(
          painter.pattern.measures
              .expand((m) => m.notes)
              .every(
                (n) => PlaybackFilter.feet.includes(
                  DrumKit.requireById(n.instrumentId),
                ),
              ),
          isTrue,
        );
      }
      await tester.tap(find.text('SEQUENCER'));
      await tester.pumpAndSettle();
      expect(painters(), isNotEmpty);
      for (final painter in painters()) {
        expect(
          painter.pattern.measures
              .expand((m) => m.notes)
              .every(
                (n) => PlaybackFilter.feet.includes(
                  DrumKit.requireById(n.instrumentId),
                ),
              ),
          isTrue,
        );
      }
      await tester.tap(find.byTooltip('Playback mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Standard playback'));
      await tester.pumpAndSettle();
      expect(
        container.read(editorControllerProvider).playbackFilter,
        PlaybackFilter.all,
      );
      expect(
        identical(container.read(editorControllerProvider).pattern, original),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Sequencer stops exactly at its last instrument row', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    container
        .read(editorControllerProvider.notifier)
        .applyInstrumentSet(
          DrumKit.all.map((instrument) => instrument.id).toList(),
        );
    await tester.pumpAndSettle();

    final rail = find.byType(InstrumentRail);
    final viewport = find
        .ancestor(
          of: rail,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    final position = tester.state<ScrollableState>(viewport).position;
    final grid = find.byType(NotationCanvas);
    final geometry = tester.widget<NotationCanvas>(grid).geometry;
    expect(position.maxScrollExtent, closeTo(0, .001));
    expect(
      position.maxScrollExtent + position.viewportDimension,
      closeTo(geometry.contentHeight, .001),
    );
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(grid).dy,
      closeTo(tester.getBottomLeft(viewport).dy, .01),
    );
  });

  testWidgets(
    'Project tabs reorder without replacing documents and close blank tabs immediately',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpApp(tester);
      final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await hover.addPointer(location: const Offset(100, 101));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New project'));
      await tester.pumpAndSettle();
      final barFinder = find.byType(ProjectTabsBar);
      ProjectTabsBar bar() => tester.widget<ProjectTabsBar>(barFinder);
      final initial = bar().tabs.toList();
      expect(initial, hasLength(2));
      final activeId = bar().activeTabId;
      final tabTitle = find.descendant(
        of: barFinder,
        matching: find.text('Untitled'),
      );
      final firstTitle = find.descendant(
        of: barFinder,
        matching: find.text('New Groove'),
      );
      final drag = await tester.startGesture(
        tester.getCenter(tabTitle),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-24, 0));
      await tester.pump();
      await drag.moveTo(tester.getTopLeft(firstTitle) + const Offset(5, 7));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(bar().tabs, [initial[1], initial[0]]);
      expect(bar().activeTabId, activeId);
      await tester.tap(
        find
            .descendant(of: barFinder, matching: find.byTooltip('Close tab'))
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Close project tab?'), findsNothing);
      expect(bar().tabs, [initial.first]);
    },
  );

  testWidgets('Dragging the lower structure chips reorders the score', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final editor = container.read(editorControllerProvider.notifier);
    editor.setMeasureSection('measure-1', 'Intro');
    editor.setMeasureSection('measure-2', 'Verse');
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(find.text('Verse')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 590));
    await drag.moveBy(const Offset(-25, 0));
    await tester.pump();
    await drag.moveTo(
      tester.getTopLeft(find.text('Intro')) + const Offset(2, 6),
    );
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .map((m) => m.id),
      ['measure-2', 'measure-1'],
    );
    editor.undo();
    expect(
      container.read(editorControllerProvider).pattern.measures.first.id,
      'measure-1',
    );
  });

  testWidgets(
    'Focused staff and grid share the caret without the old sticking tool',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester);
      EditorState state() => container.read(editorControllerProvider);
      final point = measurePoint(tester, 1);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      expect(state().insertionCursorSurface, CursorSurface.score);
      expect(state().insertionCursorTick, isNotNull);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      final painter =
          tester.widget<CustomPaint>(staff).painter! as StaffPainter;
      final box = tester.renderObject<RenderBox>(staff);
      final totalNotes = state().pattern.totalNotes;
      await tester.tapAt(
        box.localToGlobal(Offset(painter.xForTimelineTick(720), 110)),
        kind: PointerDeviceKind.mouse,
      );
      expect(
        state().insertionCursorTick,
        state().pattern.measures.first.lengthTicks + 720,
      );
      expect(state().insertionCursorSurface, CursorSurface.score);
      expect(state().pattern.totalNotes, totalNotes);

      final gridFinder = find.byWidgetPredicate(
        (widget) => widget is NotationCanvas && widget.rulerOnly,
      );
      final grid = tester.widget<NotationCanvas>(gridFinder);
      final gridBox = tester.renderObject<RenderBox>(gridFinder);
      final x = grid.geometry.measures.first.centerXForTick(0);
      await tester.tapAt(
        gridBox.localToGlobal(Offset(x, 12)),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(state().insertionCursorSurface, CursorSurface.grid);
      expect(
        (tester.widget<CustomPaint>(staff).painter! as StaffPainter)
            .insertionCursorTick,
        isNull,
      );

      expect(find.byTooltip('Sticking marks'), findsNothing);
      expect(state().pattern.totalNotes, totalNotes);
    },
  );

  testWidgets('Pages arrows select visual rows and Shift swaps their bars', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final editor = container.read(editorControllerProvider.notifier);
    EditorState state() => container.read(editorControllerProvider);
    final before = state().pattern;
    editor.openPattern(
      before.copyWith(
        measures: [
          ...before.measures,
          for (var i = 3; i <= 8; i++)
            Measure(id: 'visual-bar-$i', timeSignature: TimeSignature.fourFour),
        ],
      ),
    );
    editor.setTempoForMeasure('visual-bar-6', 120);
    final ids = state().pattern.measures.map((measure) => measure.id).toList();
    await tester.pumpAndSettle();
    await selectSheetLayout(tester, 'Pages');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(state().selectedMeasureId, ids[1]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(state().selectedMeasureId, ids[5]);
    expect(tester.widget<TempoControl>(find.byType(TempoControl)).tempo, 120);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    final expected = [...ids];
    expected[1] = ids[5];
    expected[5] = ids[1];
    expect(state().pattern.measures.map((measure) => measure.id), expected);
    expect(state().pattern.tempoAtTick(3840), 120);
    expect(state().selectedMeasureId, ids[5]);
    editor.undo();
    expect(state().pattern.measures.map((measure) => measure.id), ids);
  });

  for (final pages in [false, true]) {
    testWidgets(
      'Sheet note click places a caret without selecting a note (pages=$pages)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = await pumpApp(tester);
        final editor = container.read(editorControllerProvider.notifier);
        final original = container.read(editorControllerProvider).pattern;
        final first = original.measures.first.copyWith(
          notes: [
            ...original.measures.first.notes,
            const DrumNote(
              id: 'off-grid',
              instrumentId: 'snare',
              tick: 320,
              durationTicks: 240,
            ),
          ],
        );
        editor.openPattern(original.copyWith(measures: [first]));
        await tester.pumpAndSettle();
        if (pages) await selectSheetLayout(tester, 'Pages');
        final painter =
            tester.widget<CustomPaint>(staff).painter! as StaffPainter;
        final box = tester.renderObject<RenderBox>(staff);
        final note = first.notes.firstWhere((n) => n.id == 'off-grid');
        await tester.tapAt(
          box.localToGlobal(
            Offset(
              painter.xForTimelineTick(note.tick.toDouble()),
              103 * StaffPainter.scale,
            ),
          ),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final state = container.read(editorControllerProvider);
        expect(state.selectedNotes, isEmpty);
        expect(state.selection, isNull);
        expect(state.insertionCursorSurface, CursorSurface.score);
        expect(state.insertionCursorTick, note.tick);
        final painted =
            tester.widget<CustomPaint>(staff).painter! as StaffPainter;
        expect(painted.highlightedMeasureId, isNull);
        expect(painted.highlightedMeasureIds, isEmpty);
        expect(painted.showHeaderAnnotations, isFalse);
      },
    );
  }
  for (final pages in [false, true]) {
    testWidgets(
      'Sheet ${pages ? 'Pages' : 'Continuous'} keeps a silent loop and caret',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = await pumpApp(tester);
        final editor = container.read(editorControllerProvider.notifier);
        EditorState state() => container.read(editorControllerProvider);
        editor.openPattern(
          state().pattern.copyWith(
            measures: [
              Measure(id: 'empty-chart', timeSignature: TimeSignature.fourFour),
            ],
          ),
        );
        await tester.pumpAndSettle();
        if (pages) await selectSheetLayout(tester, 'Pages');
        final box = tester.renderObject<RenderBox>(staff);
        final painter =
            tester.widget<CustomPaint>(staff).painter! as StaffPainter;
        final gesture = await tester.startGesture(
          box.localToGlobal(Offset(painter.xForTimelineTick(492), 110)),
          kind: PointerDeviceKind.mouse,
        );
        await gesture.moveTo(
          box.localToGlobal(Offset(painter.xForTimelineTick(1280), 130)),
        );
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(state().selectionOrigin, SelectionOrigin.scoreTime);
        expect(state().selectedNotes, isEmpty);
        expect(state().loopRange?.startTick, 480);
        expect(state().loopRange?.endTick, 1440);
        expect(
          (tester.widget<CustomPaint>(staff).painter! as StaffPainter)
              .selectionRange,
          isNotNull,
        );

        final caret = box.localToGlobal(
          Offset(painter.xForTimelineTick(1920), 108),
        );
        await tester.tapAt(caret, kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(state().insertionCursorTick, 1920);
        expect(state().loopRange, isNotNull);
        editor.clearSelection();
        expect(state().insertionCursorTick, 1920);
      },
    );
  }

  testWidgets('section double-click renames without navigating first', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final chip = find.text('Untitled section');

    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(find.text('Rename section'), findsOneWidget);
    expect(
      container.read(editorControllerProvider).pattern.sections.first.name,
      isNull,
    );
    await tester.enterText(find.byType(TextField).last, 'Test section');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.sections.first.name,
      'Test section',
    );

    container.read(editorControllerProvider.notifier).undo();
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.sections.first.name,
      isNull,
    );
  });

  testWidgets('Structure stages palette drops, reordering, reset and apply', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final before = container.read(editorControllerProvider).pattern;

    Future<void> open() async {
      await tester.tap(find.text('Structure'));
      await tester.pumpAndSettle();
    }

    final zone = find.text('Drop parts here or add a part');
    Future<void> drop(String name) async {
      final origin = tester.getCenter(find.byTooltip('Drag $name').first);
      final gesture = await tester.startGesture(
        origin,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(15, 8));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(zone));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await open();
    await drop('Intro');
    expect(find.byTooltip('Drag Intro'), findsNWidgets(2));
    expect(container.read(editorControllerProvider).pattern, same(before));
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Drag Intro'), findsOneWidget);

    await drop('Verse');
    await tester.tap(find.text('LIST'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move selected part earlier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    final applied = container.read(editorControllerProvider).pattern;
    expect(applied.sections.first.name, 'Verse');
    expect(applied.sections.first.measureCount, 4);
    expect(
      applied.measures.skip(4).map((measure) => measure.id),
      before.measures.map((measure) => measure.id),
    );
    expect(applied.totalNotes, before.totalNotes);

    await open();
    await drop('Bridge');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(container.read(editorControllerProvider).pattern, same(applied));
    container.read(editorControllerProvider.notifier).undo();
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.measures,
      before.measures,
    );
  });

  testWidgets('Structure custom part form is usable in a compact viewport', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    await tester.tap(find.text('Structure'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Part'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Part name'),
      'Fill',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Length'), '3');
    await tester.tap(find.text('4/4').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7/8').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    final pattern = container.read(editorControllerProvider).pattern;
    expect(pattern.sections.last.name, 'Fill');
    expect(
      pattern.measures.skip(2).map((measure) => measure.timeSignature),
      List.filled(3, TimeSignature.sevenEight),
    );
    expect(tester.takeException(), isNull);
  });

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

  testWidgets('Sheet Pages keeps paper breaks and configured columns', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final controller = container.read(editorControllerProvider.notifier);
    final source = container.read(editorControllerProvider).pattern;
    final first = source.measures.first;
    controller.openPattern(source.copyWith(measures: [first]));
    await tester.pumpAndSettle();

    await selectSheetLayout(tester, 'Pages');
    final firstPage = find.byKey(const ValueKey('sheet-page-0'));
    expect(tester.getSize(firstPage), const Size(794, 1123));
    expect(find.text('1/1'), findsOneWidget);
    expect(find.byKey(const ValueKey('sheet-page-1')), findsNothing);

    controller.openPattern(
      source.copyWith(
        measures: [
          first,
          for (var i = 1; i < 101; i++)
            Measure(id: 'page-test-$i', timeSignature: TimeSignature.fourFour),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    // Pages are virtualized: offscreen paper rows are created only while
    // scrolling to them, so the viewport should expose the current page only.
    expect(find.byKey(const ValueKey('sheet-page-1')), findsNothing);
    await tester.drag(firstPage, const Offset(0, -1100));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(container.read(editorControllerProvider).zoomPercent, 100);

    await selectSheetLayout(tester, 'Continuous');
    expect(firstPage, findsNothing);
    await selectSheetLayout(tester, 'Pages');
    expect(find.byType(NotationSheetView), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('Pages fills rows and resizes one barline or a whole column', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester);
    final controller = container.read(editorControllerProvider.notifier);
    final source = container.read(editorControllerProvider).pattern;
    final first = source.measures.first;
    await selectSheetLayout(tester, 'Pages');
    controller.openPattern(source.copyWith(measures: [first]));
    await tester.pumpAndSettle();
    final firstPage = find.byKey(const ValueKey('sheet-page-0'));
    final paper =
        tester.widget<Container>(firstPage).decoration! as BoxDecoration;
    final firstPaint =
        tester.widget<CustomPaint>(staff).painter! as StaffPainter;
    expect(paper.color!.computeLuminance(), lessThan(.1));
    expect(firstPaint.palette.textPrimary.computeLuminance(), greaterThan(.7));
    double width(int bar) =>
        tester.getRect(find.byKey(ValueKey('sheet-measure-$bar'))).width;
    final fullWidth = width(0);

    for (var count = 2; count <= 5; count++) {
      controller.openPattern(
        source.copyWith(
          measures: [
            first,
            for (var i = 1; i < count; i++)
              Measure(
                id: 'layout-test-$i',
                timeSignature: TimeSignature.fourFour,
              ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(width(0), closeTo(fullWidth / (count > 4 ? 4 : count), .01));
    }
    expect(width(4), closeTo(fullWidth, .01));
    controller.openPattern(
      source.copyWith(
        measures: [
          first,
          for (var i = 1; i < 12; i++)
            Measure(
              id: 'layout-test-$i',
              timeSignature: TimeSignature.fourFour,
            ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit page layout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add a measure to row 1'));
    await tester.pumpAndSettle();
    expect(width(4), closeTo(fullWidth / 5, .01));
    expect(measurePoint(tester, 0).dy, measurePoint(tester, 4).dy);
    await tester.tap(
      find.byTooltip('Move a measure to the next row from row 1'),
    );
    await tester.pumpAndSettle();
    expect(width(4), closeTo(fullWidth / 4, .01));
    expect(measurePoint(tester, 4).dy, greaterThan(measurePoint(tester, 0).dy));

    Future<void> resize(int row, double dx) async {
      final drag = await tester.startGesture(
        paperBarline(tester, row),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await drag.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
    }

    await resize(0, 65);
    expect(width(0), greaterThan(fullWidth / 4 + 30));
    expect(width(0) + width(1), closeTo(fullWidth / 2, .01));
    expect(width(4), closeTo(fullWidth / 4, .01));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await resize(1, -55);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(width(4), lessThan(fullWidth / 4 - 20));
    expect(width(0), closeTo(width(4), .01));
    expect(width(8), closeTo(width(4), .01));
    expect(
      paperBarline(tester, 0).dx,
      closeTo(paperBarline(tester, 2).dx, .01),
    );
    final savedWidth = width(0);
    await selectSheetLayout(tester, 'Continuous');
    await selectSheetLayout(tester, 'Pages');
    expect(width(0), closeTo(savedWidth, .01));

    await tester.tap(find.byTooltip('Edit page layout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reset row 1'));
    await tester.pumpAndSettle();
    expect(width(0), closeTo(fullWidth / 4, .01));
    expect(width(4), closeTo(savedWidth, .01));

    expect(find.byTooltip('Zoom in'), findsNothing);
    expect(tester.getSize(firstPage), const Size(794, 1123));
  });

  for (final surface in ['Sheet', 'Pages', 'staff editor', 'sequencer grid']) {
    final fromRuler = surface == 'sequencer grid';
    testWidgets(
      '$surface creates a loop from a ${fromRuler ? 'ruler' : 'partial-height'} drag',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = await pumpApp(
          tester,
          sequencer: surface == 'staff editor' || surface == 'sequencer grid',
        );
        if (surface == 'Pages') {
          await selectSheetLayout(tester, 'Pages');
          final source = container.read(editorControllerProvider).pattern;
          container
              .read(editorControllerProvider.notifier)
              .openPattern(
                source.copyWith(
                  measures: [
                    ...source.measures,
                    Measure(
                      id: 'resized-loop-test',
                      timeSignature: TimeSignature.fourFour,
                    ),
                  ],
                ),
              );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Edit page layout'));
          await tester.pumpAndSettle();
          await tester.dragFrom(
            paperBarline(tester, 0),
            const Offset(70, 0),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pumpAndSettle();
        }
        final Offset from;
        final Offset to;
        final int buttons;
        if (fromRuler) {
          final grid = find.byType(NotationCanvas);
          final geometry = tester.widget<NotationCanvas>(grid).geometry;
          final box = tester.renderObject<RenderBox>(grid);
          final measure = geometry.measures.first;
          final rulerY = geometry.gridTop / 2;
          from = box.localToGlobal(Offset(measure.centerXForTick(0), rulerY));
          to = box.localToGlobal(Offset(measure.centerXForTick(480), rulerY));
          buttons = kPrimaryButton;
        } else {
          final paint =
              tester.widget<CustomPaint>(staff).painter! as StaffPainter;
          final box = tester.renderObject<RenderBox>(staff);
          final y = (88 - 15) * StaffPainter.scale;
          from = box.localToGlobal(
            Offset(
              paint.xForTimelineTick(0) - (surface == 'Pages' ? 90 : 32),
              y - 26,
            ),
          );
          to = box.localToGlobal(
            Offset(paint.xForTimelineTick(480) + 8, y + 15),
          );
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
        expect(state.selectedNotes, hasLength(fromRuler ? 3 : 2));
        expect(state.selectionRange?.endTick, 480);
        expect(state.loopRange?.startTick, 0);
        expect(state.loopRange!.endTick, greaterThan(480));
      },
    );
  }

  testWidgets('two-finger pans do not select notes or ruler ranges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    final ruler = find.byWidgetPredicate(
      (widget) => widget is NotationCanvas && widget.rulerOnly,
    );
    final geometry = tester.widget<NotationCanvas>(ruler).geometry;
    final gridBox = tester.renderObject<RenderBox>(ruler);
    final paint = tester.widget<CustomPaint>(staff).painter! as StaffPainter;
    final staffBox = tester.renderObject<RenderBox>(staff);
    final rulerStart = gridBox.localToGlobal(
      Offset(geometry.measures.first.centerXForTick(0), geometry.gridTop / 2),
    );
    final staffStart = staffBox.localToGlobal(
      Offset(
        paint.xForTimelineTick(0) - 32,
        (88 - 15) * StaffPainter.scale - 26,
      ),
    );
    final staffEnd = staffBox.localToGlobal(
      Offset(
        paint.xForTimelineTick(480) + 8,
        (88 - 15) * StaffPainter.scale + 15,
      ),
    );
    final rulerEnd = gridBox.localToGlobal(
      Offset(geometry.measures.first.centerXForTick(480), geometry.gridTop / 2),
    );
    for (final (start, end) in [
      (staffStart, staffEnd),
      (rulerStart, rulerEnd),
    ]) {
      final pan = await tester.startGesture(
        start,
        kind: PointerDeviceKind.trackpad,
      );
      await pan.panZoomUpdate(start, pan: (end - start) / 2);
      await tester.pump();
      await pan.panZoomUpdate(start, pan: end - start);
      await pan.up();
      await tester.pumpAndSettle();
      final state = container.read(editorControllerProvider);
      expect(state.selectedNotes, isEmpty);
      expect(state.selectionRange, isNull);
      expect(state.loopRange, isNull);
    }

    final drag = await tester.startGesture(
      staffStart,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveTo(Offset.lerp(staffStart, staffEnd, .5)!);
    await tester.pump();
    await drag.moveTo(staffEnd);
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).selectedNotes,
      hasLength(2),
    );
  });

  testWidgets(
    'trackpad pinch zooms the grid and two fingers scroll the ruler',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: true);
      final grid = find.byWidgetPredicate(
        (widget) => widget is NotationCanvas && !widget.rulerOnly,
      );
      final ruler = find.byWidgetPredicate(
        (widget) => widget is NotationCanvas && widget.rulerOnly,
      );
      final before = tester.widget<NotationCanvas>(grid).geometry.contentWidth;
      final from = tester.getTopLeft(grid) + const Offset(250, 80);
      final pinch = await tester.startGesture(
        from,
        kind: PointerDeviceKind.trackpad,
      );
      await pinch.panZoomUpdate(from, scale: 1.2);
      await tester.pump();
      await pinch.panZoomUpdate(from, scale: 1.5);
      await pinch.up();
      await tester.pumpAndSettle();
      final zoomed = tester.widget<NotationCanvas>(grid).geometry.contentWidth;
      expect(zoomed, greaterThan(before));
      expect(find.text('150%'), findsNothing);

      final rulerPoint = from.translate(0, -80 + 14);
      final left = tester.getTopLeft(ruler).dx;
      final pan = await tester.startGesture(
        rulerPoint,
        kind: PointerDeviceKind.trackpad,
      );
      await pan.panZoomUpdate(rulerPoint, pan: const Offset(-35, 0));
      await tester.pump();
      await pan.panZoomUpdate(rulerPoint, pan: const Offset(-100, 0));
      await tester.pump();
      await pan.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(ruler).dx, lessThan(left));
      expect(tester.widget<NotationCanvas>(grid).geometry.contentWidth, zoomed);
      expect(container.read(editorControllerProvider).selectionRange, isNull);
    },
  );

  testWidgets('sheet pinch shows its percentage left of page layout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    final point = tester.getCenter(find.byType(NotationSheetView));
    final pinch = await tester.startGesture(
      point,
      kind: PointerDeviceKind.trackpad,
    );
    await pinch.panZoomUpdate(point, scale: 1.2);
    await pinch.up();
    await tester.pumpAndSettle();
    final badge = tester.getRect(find.text('120%'));
    final edit = tester.getRect(find.byTooltip('Edit page layout'));
    expect(badge.right, lessThan(edit.left));
    expect(badge.center.dy, closeTo(edit.center.dy, 1));
  });

  testWidgets(
    'macOS Command selects and moves notes; modified pans edit the grid',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: true);
      final editor = container.read(editorControllerProvider.notifier);
      EditorState state() => container.read(editorControllerProvider);
      editor.openPattern(
        state().pattern.copyWith(
          measures: [
            Measure(
              id: 'command-test',
              timeSignature: TimeSignature.fourFour,
              notes: const [
                DrumNote(
                  id: 'a',
                  instrumentId: 'hi-hat',
                  tick: 0,
                  durationTicks: 120,
                ),
                DrumNote(
                  id: 'b',
                  instrumentId: 'snare',
                  tick: 480,
                  durationTicks: 120,
                ),
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final grid = find.byWidgetPredicate(
        (widget) => widget is NotationCanvas && !widget.rulerOnly,
      );
      Offset cell(String group, int tick) {
        final geometry = tester.widget<NotationCanvas>(grid).geometry;
        final row = geometry.instruments.indexWhere(
          (instrument) => DrumKit.rowGroupId(instrument.id) == group,
        );
        return tester.getTopLeft(grid) +
            geometry
                .cellRectFor(measureIndex: 0, rowIndex: row, tick: tick)
                .center;
      }

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.tapAt(cell('hi-hat', 0), kind: PointerDeviceKind.mouse);
      await tester.pump();
      await tester.tapAt(cell('snare', 480), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(state().selectedNotes, hasLength(2));
      expect(state().pattern.totalNotes, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        state().pattern.measures.single.noteById('b')!.tick,
        greaterThan(480),
      );

      Future<void> panWith(LogicalKeyboardKey modifier) async {
        await tester.sendKeyDownEvent(modifier);
        final point = cell('snare', 480);
        final gesture = await tester.startGesture(
          point,
          kind: PointerDeviceKind.trackpad,
        );
        await gesture.panZoomUpdate(point, pan: const Offset(0, 60));
        await tester.pump();
        await gesture.up();
        await tester.sendKeyUpEvent(modifier);
        await tester.pumpAndSettle();
      }

      final gridBefore = state().grid;
      await panWith(LogicalKeyboardKey.shiftLeft);
      expect(state().grid, isNot(gridBefore));
      expect(state().grid.mode, gridBefore.mode);
      final subdivision = state().grid.straightEquivalent;
      await panWith(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      expect(state().grid.mode, isNot(gridBefore.mode));
      expect(state().grid.straightEquivalent, subdivision);
      expect(state().pattern.totalNotes, 2);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets('macOS Command arrows move staff notes and Shift pan resizes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = await pumpApp(tester, sequencer: true);
    EditorState state() => container.read(editorControllerProvider);
    container
        .read(editorControllerProvider.notifier)
        .openPattern(
          state().pattern.copyWith(
            measures: [
              state().pattern.measures.first.copyWith(
                notes: const [
                  DrumNote(
                    id: 'command-staff-snare',
                    instrumentId: 'snare',
                    tick: 480,
                    durationTicks: 240,
                    durationIsExplicit: true,
                  ),
                ],
              ),
            ],
          ),
        );
    await tester.pumpAndSettle();
    final measure = state().pattern.measures.first;
    final source = measure.notes.firstWhere(
      (note) => note.instrumentId == 'snare',
    );
    final ref = NoteSelection(measureId: measure.id, noteId: source.id);
    Offset noteCenter() {
      final painter =
          tester.widget<CustomPaint>(staff).painter! as StaffPainter;
      return tester
          .renderObject<RenderBox>(staff)
          .localToGlobal(painter.noteCenterFor(ref)!);
    }

    await tester.tapAt(
      noteCenter(),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    container.read(editorControllerProvider.notifier).clearSelection();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tapAt(noteCenter(), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(state().selection, ref);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    final moved = state().pattern.measureById(measure.id)!.noteById(source.id)!;
    expect(moved.tick, greaterThan(source.tick));

    final point = noteCenter();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final pan = await tester.startGesture(
      point,
      kind: PointerDeviceKind.trackpad,
    );
    await pan.panZoomUpdate(point, pan: const Offset(0, 60));
    await pan.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    final resized = state().pattern
        .measureById(measure.id)!
        .noteById(source.id)!;
    expect(resized.durationIsExplicit, isTrue);
    expect(resized.durationTicks, 120);
    expect(resized.tick, moved.tick);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));

  testWidgets('compact grid keeps instrument row and transport reachable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.ensureVisible(find.text('SEQUENCER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SEQUENCER'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SHEET'));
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
      await tester.tap(find.widgetWithText(MenuItemButton, mode.label));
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
    expect(find.text('3 bars'), findsOneWidget);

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
