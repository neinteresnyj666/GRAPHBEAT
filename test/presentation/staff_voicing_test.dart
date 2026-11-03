import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

DrumNote hit(String id, int tick, [String instrument = 'kick']) =>
    DrumNote(id: id, instrumentId: instrument, tick: tick, durationTicks: 40);

void main() {
  test('syncopated dotted quarter is not fragmented into progressively shorter ties', () {
    final bar = Measure(
      id: 'm',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('a', 0), hit('b', 1920), hit('c', 2400)],
    );
    final tokens = StaffRhythm.engraved(bar, StaffVoicing.handsFeet, 1);
    expect(tokens.map((t) => t.duration), [1920, 480, 1440]);
    expect(tokens.last.dotted, isTrue);
  });
  test(
    'short gates engrave as whole, half and dotted notes without changing hits',
    () {
      final one = Measure(
        id: 'one',
        timeSignature: TimeSignature.fourFour,
        notes: [hit('a', 0)],
      );
      final whole = StaffRhythm.engraved(one, StaffVoicing.linear, 0);
      expect(whole.single.duration, 3840);
      expect(whole.single.notes.single.durationTicks, 40);
      final dotted = Measure(
        id: 'dots',
        timeSignature: TimeSignature.fourFour,
        notes: [hit('a', 0), hit('b', 1440), hit('c', 1920)],
      );
      final tokens = StaffRhythm.engraved(dotted, StaffVoicing.linear, 0);
      expect(tokens.map((t) => t.duration), [1440, 480, 1920]);
      expect(tokens.first.dotted, isTrue);
      expect(tokens.any((t) => t.isRest), isFalse);
    },
  );
  test(
    'rests before first attack remain; offbeat continuations tie to source',
    () {
      final bar = Measure(
        id: 'm',
        timeSignature: TimeSignature.fourFour,
        notes: [hit('a', 480)],
      );
      final tokens = StaffRhythm.engraved(bar, StaffVoicing.linear, 0);
      expect(tokens.first.isRest, isTrue);
      expect(tokens.first.duration, 480);
      expect(tokens.skip(1).every((t) => !t.isRest), isTrue);
      expect(tokens.last.notes.single.tick, 480);
      expect(tokens.last.tick, greaterThan(480));
    },
  );
  test('voicing separates pedal hats by limbs or instrument family', () {
    expect(StaffVoicing.handsFeet.voiceOf(DrumKit.pedalHiHat), 1);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.pedalHiHat), 0);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.snare), 1);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.kick), 1);
    expect(StaffVoicing.linear.voiceOf(DrumKit.kick), 0);
  });
  test('all meters, subdivisions and voices preserve time and every onset exactly once', () {
    for (final meter in TimeSignature.presets) {
      for (final grid in GridSubdivision.values) {
        final notes = <DrumNote>[];
        for (var tick = 0; tick < meter.measureTicks; tick += grid.tickStep) {
          notes.add(hit('$tick', tick, tick % 2 == 0 ? 'snare' : 'hi-hat'));
        }
        notes.add(hit('foot', 0, 'pedal-hi-hat'));
        final bar = Measure(id: 'm', timeSignature: meter, notes: notes);
        for (final mode in StaffVoicing.values) {
          final attacks = <String>[];
          for (var voice = 0; voice < mode.voiceCount; voice++) {
            final tokens = StaffRhythm.engraved(bar, mode, voice);
            var cursor = 0;
            for (final token in tokens) {
              expect(token.tick, cursor);
              expect(token.duration, greaterThan(0));
              cursor += token.duration;
              attacks.addAll(
                token.notes.where((n) => n.tick == token.tick).map((n) => n.id),
              );
            }
            expect(cursor, meter.measureTicks);
          }
          expect(attacks, unorderedEquals(notes.map((n) => n.id)));
        }
      }
    }
  });
  test(
    'voicing is display state and does not modify music or undo history',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final before = container.read(editorControllerProvider);
      container
          .read(editorControllerProvider.notifier)
          .setVoicing(StaffVoicing.linear);
      final after = container.read(editorControllerProvider);
      expect(after.pattern, same(before.pattern));
      expect(after.canUndo, before.canUndo);
      expect(after.voicing, StaffVoicing.linear);
    },
  );
}
