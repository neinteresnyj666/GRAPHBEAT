import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

import '../fixtures/duration_edit_groove.dart';

void main() {
  test('dragging through an entered rest restores it on return and Undo', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    final p = durationEditGroove();
    c.openPattern(
      p.copyWith(
        measures: [
          p.measures.single.copyWith(
            rests: [
              const StaffRest(
                id: 'silent',
                instrumentId: 'hi-hat',
                tick: 720,
                durationTicks: 240,
              ),
            ],
          ),
        ],
      ),
    );
    c.selectNote(measureId: 'edit', noteId: 'hi-hat-480');
    c.beginNoteMoveGesture();
    c.moveNote(
      noteId: 'hi-hat-480',
      destinationMeasureId: 'edit',
      instrumentId: 'hi-hat',
      tick: 720,
    );
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .rests
          .single
          .tick,
      760,
    );
    c.moveNote(
      noteId: 'hi-hat-480',
      destinationMeasureId: 'edit',
      instrumentId: 'hi-hat',
      tick: 480,
    );
    c.endNoteMoveGesture();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .rests
          .single
          .tick,
      720,
    );
    c.beginNoteMoveGesture();
    c.moveNote(
      noteId: 'hi-hat-480',
      destinationMeasureId: 'edit',
      instrumentId: 'hi-hat',
      tick: 720,
    );
    c.endNoteMoveGesture();
    c.undo();
    final restored = container
        .read(editorControllerProvider)
        .pattern
        .measures
        .single;
    expect(restored.noteById('hi-hat-480')!.tick, 480);
    expect(restored.rests.single.tick, 720);
    expect(restored.rests.single.durationTicks, 240);
  });
  test('duration edits preserve all other source events, stems and Undo', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    final p = durationEditGroove();
    c.openPattern(p);
    c.selectNote(measureId: 'edit', noteId: 'snare-480');
    for (final duration in [60, 120, 240, 480]) {
      c.setPlacementDuration(duration);
      final bar = container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single;
      expect(bar.noteById('snare-480')!.durationTicks, duration);
      expect(bar.noteById('snare-480')!.stemDirection, StemDirection.automatic);
      for (final n in p.measures.single.notes.where(
        (n) => n.id != 'snare-480',
      )) {
        expect(identical(bar.noteById(n.id), n), isTrue, reason: n.id);
      }
    }
    c.undo();
    expect(
      container.read(editorControllerProvider).selectedNote!.durationTicks,
      240,
    );
    c.redo();
    expect(
      container.read(editorControllerProvider).selectedNote!.durationTicks,
      480,
    );
  });
  test('two genuinely different explicit values remain independent', () {
    final original = durationEditGroove(duration: 240);
    final bar = original.measures.single;
    final plan = StaffRhythm.plan(
      bar.copyWith(
        notes: [
          for (final n in bar.notes)
            n.id == 'hi-hat-480'
                ? n.copyWith(durationTicks: 480, durationIsExplicit: true)
                : n,
        ],
      ),
      StaffVoicing.handsFeet,
    );
    for (final (id, duration) in [('snare-480', 240), ('hi-hat-480', 480)]) {
      final tokens = plan.voices
          .expand((v) => v.tokens)
          .where((t) => t.sourceIds.contains(id))
          .toList();
      expect(tokens.fold<int>(0, (sum, t) => sum + t.duration), duration);
      expect(tokens.where((t) => !t.isContinuation).length, 1);
    }
  });
  test(
    'short explicit chord members keep the hands beam and exact duration',
    () {
      for (final duration in [60, 120, 240, 480]) {
        final p = durationEditGroove(duration: duration);
        final plan = StaffRhythm.plan(
          p.measures.single,
          StaffVoicing.handsFeet,
        );
        expect(plan.voices.length, 2, reason: 'duration=$duration');
        final hands = plan.voices.first;
        final i = hands.tokens.indexWhere(
          (t) => t.sourceIds.contains('snare-480'),
        );
        expect(hands.tokens[i].duration, duration);
        expect(hands.tokens[i].sourceIds, contains('hi-hat-480'));
        expect(hands.beams[i].backward, greaterThan(0));
        expect(
          StaffRhythm.stemDirections(
            hands.tokens,
            hands.beams,
            defaultUp: hands.defaultUp,
          )[i],
          isTrue,
        );
        for (var j = 1; j < hands.tokens.length; j++) {
          expect(
            hands.tokens[j - 1].position + hands.tokens[j - 1].length,
            hands.tokens[j].position,
          );
        }
        expect(
          hands.tokens.last.position + hands.tokens.last.length,
          MusicalPosition.fromTicks(p.measures.single.lengthTicks),
        );
      }
    },
  );
  test('single-note drag does not irreversibly shorten an unselected note', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    final p = durationEditGroove();
    final bar = p.measures.single;
    c.openPattern(
      p.copyWith(
        measures: [
          bar.copyWith(
            notes: [
              for (final n in bar.notes)
                n.id == 'hi-hat-0'
                    ? n.copyWith(durationTicks: 480, durationIsExplicit: true)
                    : n,
            ],
          ),
        ],
      ),
    );
    final original = container.read(editorControllerProvider).pattern;
    c.selectNote(measureId: 'edit', noteId: 'hi-hat-480');
    c.beginNoteMoveGesture();
    for (final tick in [240, 720, 480]) {
      c.moveNote(
        noteId: 'hi-hat-480',
        destinationMeasureId: 'edit',
        instrumentId: 'hi-hat',
        tick: tick,
      );
    }
    c.endNoteMoveGesture();
    final restored = container.read(editorControllerProvider).pattern;
    for (final n in original.measures.single.notes) {
      final actual = restored.measures.single.noteById(n.id)!;
      expect(actual.musicalPosition, n.musicalPosition);
      expect(actual.musicalDuration, n.musicalDuration, reason: n.id);
      expect(actual.durationIsExplicit, n.durationIsExplicit);
      expect(actual.stemDirection, n.stemDirection);
    }
    for (final mode in StaffVoicing.values) {
      final before = StaffRhythm.plan(original.measures.single, mode);
      final after = StaffRhythm.plan(restored.measures.single, mode);
      expect(after.voices.length, before.voices.length);
      for (var v = 0; v < before.voices.length; v++) {
        expect(
          after.voices[v].tokens.map(
            (t) => (
              t.position,
              t.length,
              (t.sourceIds.toList()..sort()).join(','),
            ),
          ),
          before.voices[v].tokens.map(
            (t) => (
              t.position,
              t.length,
              (t.sourceIds.toList()..sort()).join(','),
            ),
          ),
        );
      }
    }
  });
  test(
    'fixing an already inferred duration does not create an auxiliary voice',
    () {
      for (final mode in [StaffVoicing.handsFeet]) {
        final before = StaffRhythm.plan(
          durationEditGroove().measures.single,
          mode,
        );
        final after = StaffRhythm.plan(
          durationEditGroove(duration: 480).measures.single,
          mode,
        );
        expect(after.voices.length, before.voices.length, reason: mode.name);
        final voice = after.voices.singleWhere(
          (v) => v.tokens.any((t) => t.sourceIds.contains('snare-480')),
        );
        final index = voice.tokens.indexWhere(
          (t) => t.sourceIds.contains('snare-480'),
        );
        expect(voice.tokens[index].sourceIds, contains('hi-hat-480'));
        expect(voice.defaultUp, isTrue);
        expect(voice.beams[index].backward, greaterThan(0));
      }
    },
  );
}
