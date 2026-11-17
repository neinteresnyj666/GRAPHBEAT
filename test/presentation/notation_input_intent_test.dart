import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';

import '../fixtures/syncopated_intro.dart';

void main() {
  test('score entry is automatic, resizing an existing note is explicit and undoable', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    EditorState state() => container.read(editorControllerProvider);
    final p = elevenEightGroove();
    c.openPattern(
      p.copyWith(measures: [p.measures.single.copyWith(notes: [])]),
    );
    c.setPlacementDuration(240);
    c.addScoreNote(
      measureId: 'eleven',
      instrument: DrumKit.kick,
      tick: 0,
      durationTicks: 240,
    );
    final id = state().selectedNote!.id;
    expect(state().selectedNote!.durationIsExplicit, isFalse);
    c.clearSelection();
    c.addScoreNote(
      measureId: 'eleven',
      instrument: DrumKit.kick,
      tick: 720,
      durationTicks: 240,
    );
    final auto = StaffRhythm.plan(
      state().pattern.measures.single,
      StaffVoicing.handsFeet,
    ).voices.single.tokens;
    expect(auto.first.duration, 720);
    expect(auto[1].tick, 720);
    c.selectNote(measureId: 'eleven', noteId: id);
    c.setPlacementDuration(240);
    expect(state().selectedNote!.durationIsExplicit, isTrue);
    final fixed = StaffRhythm.plan(
      state().pattern.measures.single,
      StaffVoicing.handsFeet,
    ).voices.single.tokens;
    expect(fixed.first.duration, 240);
    expect(
      (fixed[1].tick, fixed[1].duration, fixed[1].isRest),
      (240, 480, true),
    );
    c.undo();
    expect(
      state().pattern.measures.single.noteById(id)!.durationIsExplicit,
      isFalse,
    );
    c.redo();
    expect(
      state().pattern.measures.single.noteById(id)!.durationIsExplicit,
      isTrue,
    );
    c.selectNote(measureId: 'eleven', noteId: id);
    c.useAutomaticNoteDurations();
    final automatic = state().pattern.measures.single.noteById(id)!;
    expect(automatic.durationIsExplicit, isFalse);
    expect(automatic.durationTicks, 240);
    expect(
      StaffRhythm.plan(
        state().pattern.measures.single,
        StaffVoicing.handsFeet,
      ).voices.single.tokens.first.duration,
      720,
    );
    c.undo();
    expect(
      state().pattern.measures.single.noteById(id)!.durationIsExplicit,
      isTrue,
    );
  });
  test('grid entry and movement retain automatic spelling', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    EditorState state() => container.read(editorControllerProvider);
    final p = elevenEightGroove();
    c.openPattern(
      p.copyWith(measures: [p.measures.single.copyWith(notes: [])]),
    );
    c.addNote(measureId: 'eleven', instrument: DrumKit.kick, tick: 0);
    expect(state().selectedNote!.durationIsExplicit, isFalse);
    c.moveSelectedNote(1);
    expect(state().selectedNote!.tick, 240);
    expect(state().selectedNote!.durationIsExplicit, isFalse);
    c.setPlacementDuration(240);
    c.moveSelectedNote(1);
    expect(state().selectedNote!.tick, 480);
    expect(state().selectedNote!.durationIsExplicit, isTrue);
  });
}
