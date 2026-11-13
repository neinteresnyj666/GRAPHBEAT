import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';

void main() {
  test('engraving every supported meter/grid conserves time, including partial triplet-grid cells', () {
    for (final meter in TimeSignature.presets) {
      for (final grid in GridSubdivision.values) {
        final notes = <DrumNote>[];
        for (var tick = 0; tick < meter.measureTicks; tick += grid.tickStep) {
          notes.add(
            DrumNote(
              id: '$tick',
              instrumentId: 'hi-hat',
              tick: tick,
              durationTicks: grid.tickStep.clamp(1, meter.measureTicks - tick),
            ),
          );
        }
        final bar = Measure(id: 'm', timeSignature: meter, notes: notes);
        final tokens = StaffRhythm.voice(bar, DrumVoice.hand);
        expect(
          tokens.fold<int>(0, (total, t) => total + t.duration),
          meter.measureTicks,
        );
        expect(
          tokens.every((t) => t.baseDuration >= 60 && t.baseDuration <= 960),
          isTrue,
        );
        expect(tokens.every((t) => !t.isRest), isTrue);
        for (final note in notes) {
          final segments = tokens.where((t) => t.notes.contains(note));
          expect(segments.first.tick, note.tick);
          expect(
            segments.fold<int>(0, (total, t) => total + t.duration),
            note.durationTicks,
          );
        }
      }
    }
  });

  test('different simultaneous durations split into tied segments without false attacks', () {
    const hat = DrumNote(
      id: 'hat',
      instrumentId: 'hi-hat',
      tick: 0,
      durationTicks: 960,
    );
    const snare = DrumNote(
      id: 'snare',
      instrumentId: 'snare',
      tick: 0,
      durationTicks: 240,
    );
    final bar = Measure(
      id: 'm',
      timeSignature: TimeSignature.fourFour,
      notes: [hat, snare],
    );
    final tokens = StaffRhythm.voice(bar, DrumVoice.hand);
    expect(tokens.first.notes, containsAll([hat, snare]));
    expect(tokens[1].notes, [hat]);
    expect(tokens[1].notes.single.tick, lessThan(tokens[1].tick));
    expect(
      tokens
          .where((t) => t.notes.contains(hat))
          .fold<int>(0, (sum, t) => sum + t.duration),
      960,
    );
    expect(tokens.last.isRest, isTrue);
    expect(
      StaffRhythm.position('hi-hat'),
      lessThan(StaffRhythm.position('snare')),
    );
    expect(
      StaffRhythm.position('snare'),
      lessThan(StaffRhythm.position('kick')),
    );
  });
}
