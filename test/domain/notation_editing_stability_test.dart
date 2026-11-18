import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../fixtures/nt_project.dart';
import '../fixtures/duration_edit_groove.dart';
import 'notation_plan_test.dart' show signature;

void main() {
  test('reference nt recovery preserves the rendered audio', () {
    expect(
      PatternAudio.render(ntRestoredProject()),
      PatternAudio.render(ntProject()),
    );
  });
  test('MIDI automatic writing preserves measured rolls', () {
    final ctn = ProviderContainer.test();
    addTearDown(ctn.dispose);
    final c = ctn.read(editorControllerProvider.notifier);
    final p = durationEditGroove(duration: 480);
    final m = p.measures.single;
    final roll = m
        .noteById('snare-480')!
        .copyWith(
          roll: const RollSpec(kind: RollKind.doubleStroke, strokeCount: 8),
        );
    c.openPattern(
      p.copyWith(
        measures: [
          m.copyWith(notes: [roll]),
        ],
      ),
    );
    c.selectNote(measureId: m.id, noteId: roll.id);
    c.beginNoteMoveGesture();
    c.moveNote(
      noteId: roll.id,
      destinationMeasureId: m.id,
      instrumentId: roll.instrumentId,
      tick: 720,
    );
    c.endNoteMoveGesture();
    final actual = ctn.read(editorControllerProvider).selectedNote!;
    expect(actual.tick, 720);
    expect(actual.roll, same(roll.roll));
    expect(actual.musicalDuration, roll.musicalDuration);
    expect(actual.durationIsExplicit, isTrue);
    c.useAutomaticNoteDurations(entireProject: true);
    expect(
      ctn.read(editorControllerProvider).selectedNote!.durationIsExplicit,
      isTrue,
    );
  });
  test('whole-project automatic durations restores the reference nt and is undoable', () {
    final ctn = ProviderContainer.test();
    addTearDown(ctn.dispose);
    final c = ctn.read(editorControllerProvider.notifier);
    final p = ntProject();
    c.openPattern(p);
    c.useAutomaticNoteDurations(entireProject: true);
    final restored = ctn.read(editorControllerProvider).pattern;
    expect(
      PatternCodec.encode(restored),
      PatternCodec.encode(ntRestoredProject()),
    );
    for (final mode in StaffVoicing.values) {
      final plan = StaffRhythm.plan(restored.measures.single, mode);
      expect(plan.voices.length, mode.voiceCount);
      expect(plan.voices.expand((v) => v.tuplets), isEmpty);
    }
    c.undo();
    expect(
      PatternCodec.encode(ctn.read(editorControllerProvider).pattern),
      PatternCodec.encode(p),
    );
    c.redo();
    expect(
      PatternCodec.encode(ctn.read(editorControllerProvider).pattern),
      PatternCodec.encode(restored),
    );
  });
  test(
    '9/8 to 8/8 groups 3+3+2, preserves the prior bar and supports Undo/reload',
    () {
      final ctn = ProviderContainer.test();
      addTearDown(ctn.dispose);
      final c = ctn.read(editorControllerProvider.notifier);
      final p = ntRestoredProject();
      final original = p.measures.single;
      final fitting = original.notes
          .where((n) => n.musicalEnd.wholeTicks <= 3840)
          .toList();
      final first = Measure(
        id: 'a',
        timeSignature: const TimeSignature(9, 8),
        notes: fitting,
      );
      final second = Measure(
        id: 'b',
        timeSignature: const TimeSignature(9, 8),
        notes: fitting,
      );
      c.openPattern(p.copyWith(measures: [first, second]));
      final before = ctn.read(editorControllerProvider).pattern;
      final beforeFirst = signature(
        StaffRhythm.plan(first, StaffVoicing.handsFeet),
      );
      c.selectMeasure('b');
      c.setSelectedTimeSignature(const TimeSignature(8, 8));
      var after = ctn.read(editorControllerProvider).pattern;
      expect(
        signature(
          StaffRhythm.plan(after.measures.first, StaffVoicing.handsFeet),
        ),
        beforeFirst,
      );
      for (final mode in StaffVoicing.values) {
        final plan = StaffRhythm.plan(after.measures.last, mode);
        expect(plan.meter.groups, [1440, 1440, 960]);
        expect(
          plan.voices.first.beams.where((b) => b.forward > 0).length,
          greaterThan(3),
        );
      }
      expect(
        after.measures.last.notes.map((n) => n.id),
        fitting.map((n) => n.id),
      );
      after = PatternCodec.decode(PatternCodec.encode(after));
      expect(
        StaffRhythm.plan(
          after.measures.last,
          StaffVoicing.handsFeet,
        ).meter.groups,
        [1440, 1440, 960],
      );
      c.undo();
      expect(
        PatternCodec.encode(ctn.read(editorControllerProvider).pattern),
        PatternCodec.encode(before),
      );
      c.redo();
      expect(
        ctn.read(editorControllerProvider).pattern.measures.last.timeSignature,
        const TimeSignature(8, 8),
      );
    },
  );
  test(
    'MIDI drag releases accidental 160, including a return within the gesture',
    () {
      final ctn = ProviderContainer.test();
      addTearDown(ctn.dispose);
      final c = ctn.read(editorControllerProvider.notifier);
      final p = ntProject();
      c.openPattern(p);
      final bar = p.measures.single;
      final hat = bar.notes.singleWhere(
        (n) => n.instrumentId == 'hi-hat' && n.tick == 0,
      );
      c.selectNote(measureId: bar.id, noteId: hat.id);
      c.beginNoteMoveGesture();
      for (final tick in [240, 0]) {
        c.moveNote(
          noteId: hat.id,
          destinationMeasureId: bar.id,
          instrumentId: 'hi-hat',
          tick: tick,
        );
      }
      c.endNoteMoveGesture();
      final after = ctn.read(editorControllerProvider).pattern.measures.single;
      expect(after.noteById(hat.id)!.durationIsExplicit, isFalse);
      expect(after.noteById(hat.id)!.durationTicks, 160);
      for (final mode in StaffVoicing.values) {
        final plan = StaffRhythm.plan(after, mode);
        if (mode == StaffVoicing.handsFeet) {
          expect(plan.voices.length, mode.voiceCount);
        }
        expect(plan.voices.expand((v) => v.tuplets), isEmpty);
        expect(
          plan.voices
              .expand((v) => v.tokens)
              .where((t) => t.sourceIds.contains(hat.id))
              .single
              .duration,
          mode == StaffVoicing.drumsCymbals ? 480 : 240,
        );
      }
      c.undo();
      expect(
        ctn
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .noteById(hat.id)!
            .durationIsExplicit,
        isTrue,
      );
      c.redo();
      expect(
        ctn
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .noteById(hat.id)!
            .durationIsExplicit,
        isFalse,
      );
    },
  );
  test('auxiliary hands retain hands direction and do not print bar-long padding rests', () {
    final p = durationEditGroove(duration: 240);
    final bar = p.measures.single;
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
    final aux = plan.voices.singleWhere(
      (v) => v.profileVoice == 0 && v.lane == 1,
    );
    expect(aux.defaultUp, isTrue);
    expect(aux.tokens.first.isSpacer, isTrue);
    expect(aux.tokens.last.isSpacer, isTrue);
    expect(aux.tokens.where((t) => t.isRest && !t.isSpacer), isEmpty);
  });
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('export user-authorized restored nt', () {
      final d = Directory('build/notation-fixes')..createSync(recursive: true);
      File('${d.path}/nt-restored.ost')
          .writeAsStringSync(PatternCodec.encode(ntRestoredProject()));
    });
  }
}
