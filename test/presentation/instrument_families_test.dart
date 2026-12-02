import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';

import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/layout/notation_geometry.dart';
import 'package:ostinato/features/editor/presentation/widgets/instrument_rail.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

DrumPattern part(List<DrumNote> notes) {
  final p = createInitialPattern();
  return p.copyWith(
    measures: [p.measures.first.copyWith(notes: notes)],
    kitInstrumentIds: notes.map((n) => n.instrumentId).toSet().toList(),
  );
}

void main() {
  test(
    'Crash and Kick expand into playable variants with shared compact geometry',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final source = part([
        const DrumNote(
          id: 'old-kick',
          instrumentId: 'kick',
          tick: 0,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'high-crash',
          instrumentId: 'crash-choked',
          tick: 480,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'medium-crash',
          instrumentId: 'crash-2',
          tick: 960,
          durationTicks: 240,
          technique: DrumTechnique.choked,
        ),
      ]);
      final editor = box.read(editorControllerProvider.notifier)
        ..openPattern(source);
      EditorState state() => box.read(editorControllerProvider);
      NotationGeometry geometry() => NotationGeometry(
        measures: source.measures,
        instruments: state().visibleInstruments,
        grid: GridSubdivision.sixteenth,
        zoom: 1,
        isCompact: false,
      );
      var layout = geometry();
      final bar = layout.measures.single;
      final x = bar.centerXForTick(240);
      expect(
        layout.cellAt(Offset(x, layout.rowCenter(0)))?.instrument.id,
        'kick-f',
      );
      editor.toggleInstrumentFamily('kick');
      editor.toggleInstrumentFamily('crash');
      layout = geometry();
      expect(state().visibleInstrumentIds, [
        'kick',
        'kick-f',
        'crash',
        'crash-2',
      ]);
      expect(layout.rowRect(1).height, lessThan(layout.rowRect(0).height));
      expect(layout.rowRect(3).height, lessThan(layout.rowRect(2).height));
      expect(
        layout.cellAt(Offset(x, layout.rowCenter(0)))?.instrument.id,
        'kick',
      );
      expect(
        layout.cellAt(Offset(x, layout.rowCenter(1)))?.instrument.id,
        'kick-f',
      );
      expect(source.measures.single.notes.map(layout.rowForNote), [0, 2, 3]);
      expect(source.measures.single.notes.map(state().rowIdFor), [
        'kick',
        'crash',
        'crash-2',
      ]);
      expect(StaffRhythm.position('kick'), 8);
      expect(StaffRhythm.position('kick-f'), 7);
      expect(StaffRhythm.position('very-low-tom'), 6);
    },
  );

  test(
    'Stack has only normal and accent, with no choke or family expansion',
    () {
      expect(DrumKit.stack.supportedTechniques, [DrumTechnique.standard]);
      expect(DrumKit.stack.supportedArticulations, [
        NoteArticulation.normal,
        NoteArticulation.accent,
      ]);
      expect(DrumKit.variants.containsKey('stack'), isFalse);
      const oldStack = DrumNote(
        id: 's',
        instrumentId: 'stack',
        tick: 0,
        durationTicks: 240,
        technique: DrumTechnique.choked,
      );
      expect(oldStack.technique, DrumTechnique.standard);
      expect(DrumSamples.keyFor(oldStack), 'stack');
    },
  );
  test('prepare representative family review when requested', () {
    if (!const bool.fromEnvironment('FAMILY_REVIEW')) return;
    final source = createInitialPattern();
    var index = 0;
    final measures = [
      for (final family in DrumKit.variants.keys)
        Measure(
          timeSignature: source.measures.first.timeSignature,
          id: 'family-${index++}',
          sectionName: family,
          notes: [
            for (final (i, variant) in DrumKit.variants[family]!.indexed)
              DrumNote(
                id: 'hit-$family-$i',
                instrumentId: variant,
                tick: i * 480,
                durationTicks: 240,
              ),
          ],
        ),
    ];
    final pattern = source.copyWith(
      name: 'Instrument families review',
      measures: measures,
      kitInstrumentIds: DrumKit.variants.values.expand((v) => v).toList(),
    );
    Directory('build/family-review').createSync(recursive: true);
    File('build/family-review/families.ost')
        .writeAsStringSync(PatternCodec.encode(pattern));
  });

  test('all physical variants persist in SQLite and render the same PCM as legacy techniques', () async {
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final family in DrumKit.variants.keys) {
      final notes = [
        for (final (index, id) in DrumKit.variants[family]!.indexed)
          DrumNote(
            id: 'n-$index',
            instrumentId: id,
            tick: index * 480,
            durationTicks: 240,
          ),
      ];
      final canonical = part(notes);
      final legacy = part([
        for (final n in notes)
          DrumNote(
            id: n.id,
            instrumentId: family,
            tick: n.tick,
            durationTicks: n.durationTicks,
            technique: n.technique,
          ),
      ]);
      final bank = {
        for (final n in notes)
          DrumSamples.keyFor(n): Float32List.fromList([.8, .4, 0]),
      };
      expect(
        PatternAudio.render(canonical, bank: bank),
        PatternAudio.render(legacy, bank: bank),
        reason: family,
      );
      await db.save(canonical);
      final loaded = await db.load(canonical.id);
      expect(
        PatternCodec.encode(loaded),
        PatternCodec.encode(canonical),
        reason: family,
      );
    }
  });

  test('all family techniques are physical instruments with identical legacy sample keys and exact note properties', () {
    for (final family in DrumKit.variants.keys) {
      for (final variant in DrumKit.variants[family]!) {
        final technique = DrumKit.defaultTechnique(variant);
        final original = DrumNote(
          id: 'n',
          instrumentId: family,
          tick: 480,
          durationTicks: 240,
          velocity: 107,
          durationIsExplicit: true,
          sticking: StickingHand.left,
          beamDirective: BeamDirective.breakSecondary,
        );
        final changed = original.copyWith(technique: technique);
        expect(changed.instrumentId, variant);
        expect(changed.technique, technique);
        expect(
          DrumSamples.keyFor(changed),
          DrumSamples.keyFor(
            DrumNote(
              id: 'legacy',
              instrumentId: family,
              tick: 480,
              durationTicks: 240,
              technique: technique,
            ),
          ),
        );
        expect(changed.id, original.id);
        expect(changed.musicalPosition, original.musicalPosition);
        expect(changed.musicalDuration, original.musicalDuration);
        expect(changed.velocity, 107);
        expect(changed.durationIsExplicit, isTrue);
        expect(changed.sticking, StickingHand.left);
        expect(changed.beamDirective, BeamDirective.breakSecondary);
        expect(
          changed.copyWith(technique: DrumTechnique.standard).instrumentId,
          family,
        );
        final direct = DrumNote(
          id: 'direct',
          instrumentId: variant,
          tick: 0,
          durationTicks: 240,
        );
        expect(direct.technique, technique);
        expect(DrumSamples.keyFor(direct), DrumSamples.keyFor(changed));
      }
    }
    expect(DrumKit.stack.supportedTechniques, [DrumTechnique.standard]);
    expect(DrumKit.stack.supportedArticulations, [
      NoteArticulation.normal,
      NoteArticulation.accent,
    ]);
  });

  test('technique command, Undo, grouped drag, family clear and file reload preserve physical variants', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    EditorState state() => container.read(editorControllerProvider);
    editor.openPattern(
      part([
        const DrumNote(
          id: 'n',
          instrumentId: 'hi-hat',
          tick: 0,
          durationTicks: 240,
        ),
      ]),
    );
    editor.selectNote(measureId: 'measure-1', noteId: 'n');
    editor.setTechnique(DrumTechnique.open);
    expect(state().selectedNote!.instrumentId, 'open-hi-hat');
    expect(state().visibleInstrumentIds, ['hi-hat']);
    final sound = DrumSamples.keyFor(state().selectedNote!);
    final unchanged = state().pattern;
    editor.toggleInstrumentFamily('hi-hat');
    expect(state().visibleInstrumentIds, DrumKit.variants['hi-hat']);
    expect(state().pattern, same(unchanged));
    editor.beginNoteMoveGesture();
    editor.moveNote(
      noteId: 'n',
      destinationMeasureId: 'measure-1',
      instrumentId: 'half-open-hi-hat',
      tick: 240,
    );
    editor.endNoteMoveGesture();
    expect(state().selectedNote!.instrumentId, 'half-open-hi-hat');
    expect(state().selectedNote!.technique, DrumTechnique.halfOpen);
    editor.undo();
    expect(state().selectedNote!.instrumentId, 'open-hi-hat');
    editor.toggleInstrumentFamily('open-hi-hat');
    editor.beginNoteMoveGesture();
    editor.moveNote(
      noteId: 'n',
      destinationMeasureId: 'measure-1',
      instrumentId: 'hi-hat',
      tick: 480,
    );
    editor.endNoteMoveGesture();
    expect(state().selectedNote!.instrumentId, 'open-hi-hat');
    expect(DrumSamples.keyFor(state().selectedNote!), sound);
    final decoded = PatternCodec.decode(PatternCodec.encode(state().pattern));
    expect(decoded.measures.single.notes.single.instrumentId, 'open-hi-hat');
    expect(decoded.measures.single.notes.single.technique, DrumTechnique.open);
    editor.clearInstrumentNotes('hi-hat');
    expect(state().pattern.totalNotes, 0);
    editor.undo();
    expect(state().pattern.totalNotes, 1);
  });

  test('legacy notes and separate instruments share rows, open safely and reject conversion collisions', () {
    final source = part([
      const DrumNote(
        id: 'legacy',
        instrumentId: 'hi-hat',
        tick: 0,
        durationTicks: 240,
        technique: DrumTechnique.open,
      ),
      const DrumNote(
        id: 'separate',
        instrumentId: 'open-hi-hat',
        tick: 480,
        durationTicks: 240,
      ),
    ]);
    final collapsed = EditorState.initial(
      pattern: source,
    ).copyWith(visibleInstrumentIds: ['hi-hat', 'open-hi-hat', 'pedal-hi-hat']);
    expect(collapsed.visibleInstrumentIds, ['hi-hat']);
    expect(collapsed.scorePattern, same(source));
    final expanded = collapsed.copyWith(expandedInstrumentFamilies: {'hi-hat'});
    final geometry = NotationGeometry(
      measures: source.measures,
      instruments: expanded.visibleInstruments,
      grid: GridSubdivision.sixteenth,
      zoom: 1,
      isCompact: false,
    );
    expect(geometry.rowForNote(source.measures.single.notes[0]), 2);
    expect(geometry.rowForNote(source.measures.single.notes[1]), 2);
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    editor.openPattern(source);
    final loaded = container.read(editorControllerProvider).pattern;
    expect(
      loaded.measures.single.notes.map((n) => n.instrumentId),
      everyElement('open-hi-hat'),
    );
    expect(
      loaded.measures.single.notes.map(DrumSamples.keyFor),
      source.measures.single.notes.map(DrumSamples.keyFor),
    );
    editor.openPattern(
      part([
        const DrumNote(
          id: 'normal',
          instrumentId: 'hi-hat',
          tick: 0,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'open',
          instrumentId: 'open-hi-hat',
          tick: 0,
          durationTicks: 240,
        ),
      ]),
    );
    final before = container.read(editorControllerProvider).pattern;
    editor.selectNote(measureId: 'measure-1', noteId: 'normal');
    editor.setTechnique(DrumTechnique.open);
    expect(container.read(editorControllerProvider).pattern, same(before));
  });

  test('reorder and delete operate on a family whose kit contains only physical variants', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    EditorState state() => container.read(editorControllerProvider);
    editor.openPattern(
      part([
        const DrumNote(
          id: 'o',
          instrumentId: 'open-hi-hat',
          tick: 0,
          durationTicks: 240,
        ),
        const DrumNote(
          id: 'b',
          instrumentId: 'ride-bell',
          tick: 480,
          durationTicks: 240,
        ),
      ]),
    );
    expect(state().visibleInstrumentIds, ['hi-hat', 'ride']);
    editor.moveInstrument('open-hi-hat', 'ride-bell');
    expect(state().visibleInstrumentIds, ['ride', 'hi-hat']);
    expect(state().pattern.kitInstrumentIds, ['ride-bell', 'open-hi-hat']);
    editor.deleteInstrument('hi-hat');
    expect(state().pattern.measures.single.notes.single.id, 'b');
    editor.undo();
    expect(state().pattern.totalNotes, 2);
    expect(state().visibleInstrumentIds, ['ride', 'hi-hat']);
  });

  test(
    'conversion rejects an occupied physical onset without losing attacks',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final editor = container.read(editorControllerProvider.notifier);
      editor.openPattern(
        part([
          const DrumNote(
            id: 'normal',
            instrumentId: 'hi-hat',
            tick: 0,
            durationTicks: 240,
          ),
          const DrumNote(
            id: 'open',
            instrumentId: 'open-hi-hat',
            tick: 0,
            durationTicks: 240,
          ),
        ]),
      );
      editor.selectNote(measureId: 'measure-1', noteId: 'normal');
      final before = container.read(editorControllerProvider).pattern;
      editor.setTechnique(DrumTechnique.open);
      expect(container.read(editorControllerProvider).pattern, same(before));
      expect(before.totalNotes, 2);
      expect(container.read(editorControllerProvider).canUndo, isFalse);
    },
  );

  testWidgets(
    'separate 30/70 click zones expand or open actions without altering music',
    (tester) async {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final before = container.read(editorControllerProvider).pattern;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Consumer(
              builder: (context, ref, _) {
                final state = ref.watch(editorControllerProvider);
                return Scaffold(
                  body: InstrumentRail(
                    geometry: NotationGeometry(
                      measures: state.pattern.measures,
                      instruments: state.visibleInstruments,
                      grid: state.grid,
                      zoom: 1,
                      isCompact: false,
                    ),
                    palette: Theme.of(context).extension<StudioPalette>()!,
                  ),
                );
              },
            ),
          ),
        ),
      );
      final arrow = find.byKey(const ValueKey('instrument-expand-hi-hat'));
      final actions = find.byKey(const ValueKey('instrument-actions-hi-hat'));
      expect(
        tester.getSize(arrow).width / tester.getSize(actions).width,
        closeTo(3 / 7, .001),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(actions));
      await tester.pumpAndSettle();
      Icon arrowIcon() => tester.widget<Icon>(
        find.descendant(of: arrow, matching: find.byType(Icon)),
      );
      expect(arrowIcon().shadows!.first.color.a, 0);
      await mouse.moveTo(tester.getCenter(arrow));
      await tester.pumpAndSettle();
      expect(arrowIcon().shadows!.first.color.a, closeTo(.28, .01));
      await mouse.moveTo(tester.getCenter(actions));
      await tester.pumpAndSettle();
      expect(arrowIcon().shadows!.first.color.a, 0);
      await mouse.removePointer();
      await tester.tap(actions);
      await tester.pumpAndSettle();
      expect(find.text('Every step'), findsOneWidget);
      expect(find.text('Half-open'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      expect(find.text('Every step'), findsNothing);
      expect(find.text('Half-open'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(container.read(editorControllerProvider).pattern, same(before));
      await tester.tap(
        find.byKey(const ValueKey('instrument-actions-half-open-hi-hat')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Every step'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('instrument-expand-half-open-hi-hat')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('instrument-expand-open-hi-hat')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('instrument-expand-pedal-hi-hat')),
        findsNothing,
      );
      expect(arrow, findsOneWidget);
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      expect(find.text('Half-open'), findsNothing);
      expect(find.text('Hi-Hat'), findsOneWidget);
      expect(container.read(editorControllerProvider).canUndo, isFalse);
      await tester.tap(arrow, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('Delete instrument'), findsOneWidget);
      await tester.tap(arrow); // expansion also dismisses the context menu
      await tester.pumpAndSettle();
      expect(find.text('Delete instrument'), findsNothing);
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      final kickActions = find.byKey(const ValueKey('instrument-actions-kick'));
      await tester.dragFrom(
        tester.getCenter(actions),
        tester.getCenter(kickActions) - tester.getCenter(actions),
      );
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).visibleInstrumentIds, [
        'snare',
        'kick',
        'hi-hat',
      ]);
      expect(
        container.read(editorControllerProvider).pattern.measures.first,
        same(before.measures.first),
      );
      expect(find.text('Every step'), findsNothing);
      container
          .read(editorControllerProvider.notifier)
          .toggleInstrument('high-tom');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('instrument-expand-high-tom')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('instrument-actions-high-tom')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
