import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../fixtures/syncopated_intro.dart';

void main() {
  test(
    'writing into a rest is undoable and remains conflict-free after reload',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final c = container.read(editorControllerProvider.notifier);
      final p = elevenEightGroove();
      c.openPattern(
        p.copyWith(
          measures: [
            p.measures.single.copyWith(
              notes: [],
              rests: [
                const StaffRest(
                  id: 'rest',
                  instrumentId: 'hi-hat',
                  tick: 0,
                  durationTicks: 960,
                ),
              ],
            ),
          ],
        ),
      );
      c.addScoreNote(
        measureId: 'eleven',
        instrument: DrumKit.hiHat,
        tick: 480,
        durationTicks: 240,
      );
      var pattern = container.read(editorControllerProvider).pattern;
      expect(
        pattern.measures.single.rests.map((r) => (r.tick, r.durationTicks)),
        [(0, 480), (720, 240)],
      );
      c.undo();
      pattern = container.read(editorControllerProvider).pattern;
      expect(pattern.measures.single.notes, isEmpty);
      expect(pattern.measures.single.rests.single.durationTicks, 960);
      c.redo();
      pattern = PatternCodec.decode(
        PatternCodec.encode(container.read(editorControllerProvider).pattern),
      );
      expect(
        pattern.measures.single.rests.map((r) => (r.tick, r.durationTicks)),
        [(0, 480), (720, 240)],
      );
      expect(pattern.measures.single.notes.single.tick, 480);
    },
  );
  test('manual dotted values render as one dotted symbol and are undoable', () {
    for (final base in [3840, 1920, 960, 480, 240, 120, 60]) {
      final container = ProviderContainer.test();
      final c = container.read(editorControllerProvider.notifier);
      final p = elevenEightGroove();
      c.openPattern(
        p.copyWith(
          measures: [
            Measure(
              id: 'bar',
              timeSignature: const TimeSignature(6, 4),
              notes: [
                const DrumNote(
                  id: 'kick',
                  instrumentId: 'kick',
                  tick: 0,
                  durationTicks: 40,
                ),
              ],
            ),
          ],
        ),
      );
      c.selectNote(measureId: 'bar', noteId: 'kick');
      c.setPlacementDuration(base);
      c.togglePlacementDot();
      var s = container.read(editorControllerProvider);
      expect(s.selectedNote!.durationTicks, base * 3 ~/ 2);
      expect(s.selectedNote!.durationIsExplicit, isTrue);
      final notes = StaffRhythm.plan(
        s.pattern.measures.single,
        StaffVoicing.handsFeet,
      ).voices.single.tokens.where((t) => !t.isRest).toList();
      expect(notes.length, 1, reason: 'base=$base');
      expect(notes.single.dotted, isTrue);
      expect(notes.single.baseDuration, base);
      c.togglePlacementDot();
      expect(
        container.read(editorControllerProvider).selectedNote!.durationTicks,
        base,
      );
      c.undo();
      s = container.read(editorControllerProvider);
      expect(s.selectedNote!.durationTicks, base * 3 ~/ 2);
      c.redo();
      expect(
        container.read(editorControllerProvider).selectedNote!.durationTicks,
        base,
      );
      container.dispose();
    }
  });
  test('dotted resize rejects collisions and dotted input stays automatic', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    final p = elevenEightGroove();
    c.openPattern(
      p.copyWith(measures: [p.measures.single.copyWith(notes: [])]),
    );
    c.setPlacementDuration(480);
    c.togglePlacementDot();
    expect(
      container.read(editorControllerProvider).placementDurationTicks,
      720,
    );
    c.addScoreNote(
      measureId: 'eleven',
      instrument: DrumKit.kick,
      tick: 0,
      durationTicks: 720,
    );
    final first = container.read(editorControllerProvider).selectedNote!;
    expect(first.durationIsExplicit, isFalse);
    c.addScoreNote(
      measureId: 'eleven',
      instrument: DrumKit.kick,
      tick: 480,
      durationTicks: 240,
    );
    c.selectNote(measureId: 'eleven', noteId: first.id);
    c.setPlacementDuration(480);
    expect(c.canSetPlacementDuration(720), isFalse);
    c.togglePlacementDot();
    expect(
      container.read(editorControllerProvider).selectedNote!.durationTicks,
      480,
    );
  });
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
