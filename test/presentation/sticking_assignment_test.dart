import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/sticking_assignment.dart';
import 'package:ostinato/features/editor/presentation/widgets/sticking_assignment_dialog.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

EditorState hats() {
  final state = EditorState.initial(pattern: createInitialPattern());
  return state.copyWith(
    selectedNotes: {
      for (final n in state.pattern.measures.first.notes)
        if (n.instrumentId == 'hi-hat')
          NoteSelection(measureId: 'measure-1', noteId: n.id),
    },
  );
}

void main() {
  test('selection is ordered by exact musical time and simultaneous hits share a preset step', () {
    final s = hats();
    final p = s.pattern;
    final notes = [
      const DrumNote(
        id: 'c',
        instrumentId: 'snare',
        tick: 0,
        durationTicks: 40,
      ),
      DrumNote(
        id: 'b',
        instrumentId: 'snare',
        tick: 960,
        durationTicks: 40,
        exactPosition: MusicalPosition(7682, 8),
      ),
      DrumNote(
        id: 'a',
        instrumentId: 'hi-hat',
        tick: 960,
        durationTicks: 40,
        exactPosition: MusicalPosition(7681, 8),
      ),
      const DrumNote(
        id: 'd',
        instrumentId: 'hi-hat',
        tick: 0,
        durationTicks: 40,
      ),
    ];
    final state = s.copyWith(
      pattern: p.copyWith(measures: [p.measures.first.copyWith(notes: notes)]),
      selectedNotes: {
        for (final n in notes.reversed)
          NoteSelection(measureId: 'measure-1', noteId: n.id),
      },
    );
    final selection = StickingAssignment(state);
    final forward = selection.repeating([
      StickingHand.right,
      StickingHand.left,
    ]);
    StickingHand? hand(String id) =>
        forward[NoteSelection(measureId: 'measure-1', noteId: id)];
    expect(hand('c'), StickingHand.right);
    expect(hand('d'), StickingHand.right);
    expect(hand('a'), StickingHand.left);
    expect(hand('b'), StickingHand.right);
    final reverse = selection.repeating([
      StickingHand.left,
      StickingHand.right,
    ], reverse: true);
    expect(
      reverse[const NoteSelection(measureId: 'measure-1', noteId: 'b')],
      StickingHand.left,
    );
  });
  test('modal assignment changes only sticking in one undo, supports clear and rejects stale IDs', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    final original = container.read(editorControllerProvider);
    final chosen = hats().selectedNotes;
    editor.selectNotes(chosen, origin: SelectionOrigin.objects, range: null);
    final assignments = StickingAssignment(
      container.read(editorControllerProvider),
    ).repeating([StickingHand.right, StickingHand.left]);
    expect(editor.applyStickingAssignments(assignments), isTrue);
    final after = container.read(editorControllerProvider);
    expect(after.selectedNotes, chosen);
    final beforeJson = jsonDecode(PatternCodec.encode(original.pattern));
    final afterJson = jsonDecode(PatternCodec.encode(after.pattern));
    for (final m in afterJson['measures']) {
      for (final n in m['notes']) {
        n.remove('sticking');
      }
    }
    expect(afterJson, beforeJson);
    expect(after.pattern.measures[1], same(original.pattern.measures[1]));
    expect(after.pattern.measures.first.noteAt('snare', 960)!.sticking, isNull);
    editor.undo();
    expect(
      PatternCodec.encode(container.read(editorControllerProvider).pattern),
      PatternCodec.encode(original.pattern),
    );
    editor.redo();
    expect(
      container
          .read(editorControllerProvider)
          .selectedMeasure
          .notes
          .where((n) => n.sticking != null),
      hasLength(8),
    );
    expect(
      editor.applyStickingAssignments({for (final r in chosen) r: null}),
      isTrue,
    );
    expect(
      container
          .read(editorControllerProvider)
          .selectedMeasure
          .notes
          .every((n) => n.sticking == null),
      isTrue,
    );
    final current = container.read(editorControllerProvider).pattern;
    expect(
      editor.applyStickingAssignments({
        const NoteSelection(measureId: 'missing', noteId: 'missing'):
            StickingHand.right,
      }),
      isFalse,
    );
    expect(container.read(editorControllerProvider).pattern, same(current));
  });

  test('feet do not consume hand steps and K/F survive file and undo', () {
    final source = hats();
    final m = source.pattern.measures.first;
    final notes = [
      const DrumNote(
        id: 'h0',
        instrumentId: 'hi-hat',
        tick: 0,
        durationTicks: 120,
      ),
      const DrumNote(
        id: 'k',
        instrumentId: 'kick',
        tick: 120,
        durationTicks: 120,
      ),
      const DrumNote(
        id: 'f',
        instrumentId: 'pedal-hi-hat',
        tick: 240,
        durationTicks: 120,
      ),
      const DrumNote(
        id: 'h1',
        instrumentId: 'hi-hat',
        tick: 480,
        durationTicks: 120,
      ),
    ];
    final state = source.copyWith(
      pattern: source.pattern.copyWith(
        measures: [m.copyWith(notes: notes)],
        kitInstrumentIds: ['hi-hat', 'kick', 'pedal-hi-hat'],
      ),
    );
    final assignment = StickingAssignment(state, measureId: m.id);
    final marks = assignment.repeating([StickingHand.right, StickingHand.left]);
    expect(marks.values, [
      StickingHand.right,
      StickingHand.kick,
      StickingHand.foot,
      StickingHand.left,
    ]);
    final reversed = assignment.repeating([
      StickingHand.right,
      StickingHand.left,
    ], reverse: true);
    expect(reversed[assignment.targets.last.ref], StickingHand.right);
    final edited = state.pattern.copyWith(
      measures: [
        m.copyWith(
          notes: [
            for (final t in assignment.targets)
              t.note.copyWith(sticking: marks[t.ref]),
          ],
        ),
      ],
    );
    final decoded = PatternCodec.decode(PatternCodec.encode(edited));
    expect(decoded.measures.single.notes.map((n) => n.sticking), marks.values);
    expect(StickingHand.kick.label, 'K');
    expect(StickingHand.foot.label, 'F');
  });

  testWidgets(
    'selected feet badges cycle only K/F and clear, with no implicit assignment on open',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final original = hats();
      final source = original.copyWith(
        pattern: original.pattern.copyWith(
          kitInstrumentIds: ['kick', 'pedal-hi-hat'],
          measures: [
            original.pattern.measures.first.copyWith(
              notes: [
                const DrumNote(
                  id: 'k',
                  instrumentId: 'kick',
                  tick: 0,
                  durationTicks: 480,
                ),
                const DrumNote(
                  id: 'f',
                  instrumentId: 'pedal-hi-hat',
                  tick: 480,
                  durationTicks: 480,
                ),
              ],
            ),
          ],
        ),
      );
      Map<NoteSelection, StickingHand?>? result;
      await openHarness(tester, source, (value) => result = value);
      expect(find.text('0 NOTES SELECTED'), findsOneWidget);
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      final kick = find.byKey(const ValueKey('sticking-note-measure-1-k'));
      final foot = find.byKey(const ValueKey('sticking-note-measure-1-f'));
      await tester.tap(kick);
      await tester.tap(foot);
      await tester.pumpAndSettle();
      expect(find.text('K'), findsOneWidget);
      expect(find.text('F'), findsOneWidget);
      await tester.tap(kick, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('K'), findsNothing);
      await tester.tap(find.text('Apply changes'));
      await tester.pumpAndSettle();
      expect(
        result![const NoteSelection(measureId: 'measure-1', noteId: 'k')],
        isNull,
      );
      expect(
        result![const NoteSelection(measureId: 'measure-1', noteId: 'f')],
        StickingHand.foot,
      );
    },
  );

  for (final size in [
    const Size(1440, 900),
    const Size(800, 600),
    const Size(390, 568),
  ]) {
    testWidgets(
      'empty selection, instrument preset, cancel and apply at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final source = hats();
        Map<NoteSelection, StickingHand?>? result;
        await openHarness(tester, source, (value) => result = value);
        expect(find.text('0 NOTES SELECTED'), findsOneWidget);
        expect(find.text('PREVIEW'), findsNothing);
        await tester.ensureVisible(find.text('Select instrument'));
        await tester.tap(find.text('Select instrument'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hi-Hat').last);
        await tester.pumpAndSettle();
        expect(find.text('8 NOTES SELECTED'), findsOneWidget);
        await tester.ensureVisible(find.text('ALL LEFT'));
        await tester.tap(find.text('ALL LEFT'));
        await tester.pumpAndSettle();
        expect(
          source.pattern.measures.first.notes.every((n) => n.sticking == null),
          isTrue,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(result, isNull);
        await tester.tap(find.text('Open sticking'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Select all'));
        await tester.tap(find.text('Select all'));
        await tester.ensureVisible(find.text('ALTERNATE'));
        await tester.tap(find.text('ALTERNATE'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Apply changes'));
        await tester.pumpAndSettle();
        expect(result, hasLength(source.pattern.measures.first.notes.length));
        for (final n in source.pattern.measures.first.notes) {
          final mark =
              result![NoteSelection(measureId: 'measure-1', noteId: n.id)];
          if (n.instrumentId == 'kick') {
            expect(mark, StickingHand.kick);
          } else {
            expect(mark, isNotNull);
          }
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'click, Ctrl, Shift and reverse box select without changing assignments; draft survives deselect',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final source = hats();
      Map<NoteSelection, StickingHand?>? result;
      await openHarness(tester, source, (value) => result = value);
      var points = notePoints(tester, source);
      const first = NoteSelection(
        measureId: 'measure-1',
        noteId: 'note-hh-1-0',
      );
      const second = NoteSelection(
        measureId: 'measure-1',
        noteId: 'note-hh-1-1',
      );
      const third = NoteSelection(
        measureId: 'measure-1',
        noteId: 'note-hh-1-2',
      );
      await tester.tapAt(points[first]!);
      await tester.pumpAndSettle();
      expect(find.text('1 NOTE SELECTED'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tapAt(points[second]!);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('2 NOTES SELECTED'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tapAt(points[third]!);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('2 NOTES SELECTED'), findsOneWidget); // anchor is second
      await tester.ensureVisible(find.text('ALL RIGHT'));
      await tester.tap(find.text('ALL RIGHT'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Deselect'));
      await tester.tap(find.text('Deselect'));
      await tester.pumpAndSettle();
      expect(find.text('0 NOTES SELECTED'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('sticking-edit-score')),
      );
      points = notePoints(tester, source);
      await tester.tapAt(points[first]!);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('sticking-note-measure-1-note-hh-1-0')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply changes'));
      await tester.pumpAndSettle();
      expect(result![first], StickingHand.right);
      expect(result![second], StickingHand.right);
      expect(result![third], StickingHand.right);
      expect(result!.values.where((v) => v != null), hasLength(3));

      await tester.tap(find.text('Open sticking'));
      await tester.pumpAndSettle();
      points = notePoints(tester, source);
      final from = points[third]! + const Offset(14, 13);
      final to = points[first]! - const Offset(14, 13);
      await tester.dragFrom(from, to - from);
      await tester.pumpAndSettle();
      expect(find.text('3 NOTES SELECTED'), findsOneWidget);
      await tester.ensureVisible(find.text('ALL LEFT'));
      await tester.tap(find.text('ALL LEFT'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clear selected'));
      await tester.tap(find.text('Clear selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.ensureVisible(find.text('ALTERNATE'));
      await tester.tap(find.text('ALTERNATE'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clear all'));
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply changes'));
      await tester.pumpAndSettle();
      expect(result!.values, everyElement(isNull));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'custom pattern is explicit and opening a second measure ignores external selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final source = hats().copyWith(selectedMeasureId: 'measure-2');
      Map<NoteSelection, StickingHand?>? result;
      await openHarness(tester, source, (value) => result = value);
      expect(find.text('MEASURE 2'), findsOneWidget);
      expect(find.text('0 NOTES SELECTED'), findsOneWidget);
      await tester.tap(find.text('Select all'));
      await tester.enterText(
        find.byKey(const ValueKey('sticking-pattern')),
        'rrl',
      );
      await tester.pumpAndSettle();
      expect(find.text('RRL'), findsOneWidget);
      // Entering text configures a pattern; only the explicit command assigns it.
      await tester.tap(find.text('Apply pattern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply changes'));
      await tester.pumpAndSettle();
      expect(result!.keys.every((r) => r.measureId == 'measure-2'), isTrue);
      expect(result!.values, contains(StickingHand.kick));
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> openHarness(
  WidgetTester tester,
  EditorState source,
  ValueChanged<Map<NoteSelection, StickingHand?>?> onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                onResult(await showStickingAssignmentDialog(context, source)),
            child: const Text('Open sticking'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open sticking'));
  await tester.pumpAndSettle();
}

Map<NoteSelection, Offset> notePoints(WidgetTester tester, EditorState source) {
  final finder = find
      .descendant(
        of: find.byKey(const ValueKey('sticking-edit-score')),
        matching: find.byType(CustomPaint),
      )
      .first;
  final box = tester.renderObject<RenderBox>(finder);
  final score = source.pattern.copyWith(
    measures: [source.selectedMeasure],
    tempoRegions: [],
    variations: [],
    clearActiveVariationId: true,
  );
  final p = Theme.of(tester.element(finder)).extension<StudioPalette>()!;
  var painter = StaffPainter(
    pattern: score,
    palette: p,
    voicing: source.voicing,
    showHeaderAnnotations: false,
    showTempoMarks: false,
    showTempoAtStart: false,
  );
  if (painter.width * stickingScoreScale < box.size.width) {
    painter = StaffPainter(
      pattern: score,
      palette: p,
      voicing: source.voicing,
      singleMeasureWidth:
          box.size.width / (stickingScoreScale * StaffPainter.scale) - 72,
      showHeaderAnnotations: false,
      showTempoMarks: false,
      showTempoAtStart: false,
    );
  }
  final refs = StickingAssignment(
    source,
    measureId: source.selectedMeasureId,
  ).current.keys.toSet();
  return painter
      .noteCentersFor(refs)
      .map(
        (key, point) =>
            MapEntry(key, box.localToGlobal(point * stickingScoreScale)),
      );
}
