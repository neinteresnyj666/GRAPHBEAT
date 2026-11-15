import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/playback/data/drum_sample_bank.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';

DrumNote hit(
  String instrument, {
  NoteArticulation articulation = NoteArticulation.normal,
  DrumTechnique technique = DrumTechnique.standard,
  int tick = 0,
}) => DrumNote(
  id: '$instrument-$tick',
  instrumentId: instrument,
  tick: tick,
  durationTicks: 120,
  velocity: 127,
  articulation: articulation,
  technique: technique,
);

void main() {
  final bank = <String, Float32List>{};
  setUpAll(() {
    for (final entry in DrumSamples.files.entries) {
      bank[entry.key] = DrumSamples.decode(
        File('assets/audio/drums/${entry.value}').readAsBytesSync(),
        PatternAudio.sampleRate,
      );
    }
  });
  test('bundled drum and temporary technique recordings decode cleanly', () {
    expect(
      bank.keys,
      containsAll([
        'closed-hi-hat',
        'closed-hi-hat-accent',
        'open-hi-hat',
        'pedal-hi-hat',
        'snare',
        'snare-accent',
        'snare-ghost',
        'kick',
        'high-tom',
        'mid-tom',
        'low-tom',
        'crash',
        'ride',
        'ride-bell',
        'china',
        'cowbell',
        'splash',
        'stack',
        'snare-side-stick',
        'snare-rimshot',
        'hi-hat-half-open',
        'crash-choked',
        'ride-choked',
        'ride-bell-choked',
        'china-choked',
        'splash-choked',
        'stack-choked',
      ]),
    );
    for (final sample in bank.values) {
      expect(sample, isNotEmpty);
      expect(sample.every((v) => v.isFinite && v.abs() <= 1), isTrue);
      expect(sample.any((v) => v.abs() > .01), isTrue);
    }
    expect(bank['snare-accent'], isNot(orderedEquals(bank['snare']!)));
    expect(
      bank['closed-hi-hat-accent'],
      isNot(orderedEquals(bank['closed-hi-hat']!)),
    );
  });
  test('accent recordings and open hats are selected by articulation', () {
    expect(
      DrumSamples.keyFor(hit('snare', articulation: NoteArticulation.accent)),
      'snare-accent',
    );
    expect(
      DrumSamples.keyFor(hit('hi-hat', articulation: NoteArticulation.accent)),
      'closed-hi-hat-accent',
    );
    expect(
      DrumSamples.keyFor(
        hit('closed-hi-hat', articulation: NoteArticulation.accent),
      ),
      'closed-hi-hat-accent',
    );
    expect(
      DrumSamples.keyFor(hit('hi-hat', articulation: NoteArticulation.open)),
      'open-hi-hat',
    );
    expect(
      DrumSamples.keyFor(hit('snare', articulation: NoteArticulation.ghost)),
      'snare-ghost',
    );
    expect(
      DrumSamples.keyFor(hit('kick', articulation: NoteArticulation.accent)),
      'kick',
    );
  });
  test('techniques use replaceable temporary articulation recordings', () {
    expect(
      DrumSamples.keyFor(hit('snare', technique: DrumTechnique.sideStick)),
      'snare-side-stick',
    );
    expect(
      DrumSamples.keyFor(hit('snare', technique: DrumTechnique.rimshot)),
      'snare-rimshot',
    );
    expect(
      DrumSamples.keyFor(
        hit('closed-hi-hat', technique: DrumTechnique.halfOpen),
      ),
      'hi-hat-half-open',
    );
    expect(
      DrumSamples.keyFor(hit('crash', technique: DrumTechnique.choked)),
      'crash-choked',
    );
  });
  test(
    'rendered PCM uses the selected recording rather than synthetic audio',
    () {
      final pattern = createInitialPattern();
      for (final articulation in [
        NoteArticulation.normal,
        NoteArticulation.accent,
      ]) {
        final note = hit('snare', articulation: articulation);
        final p = pattern.copyWith(
          measures: [
            pattern.measures.first.copyWith(notes: [note]),
          ],
        );
        final wav = ByteData.sublistView(PatternAudio.render(p, bank: bank));
        final sample = bank[DrumSamples.keyFor(note)]!;
        final at = sample.indexWhere((v) => v.abs() > .01);
        expect(
          wav.getInt16(44 + at * 2, Endian.little),
          (sample[at] * .38 * 32767).round(),
        );
      }
    },
  );
  test('splash, cowbell and china use their mapped recordings', () {
    final pattern = createInitialPattern();
    for (final instrument in ['splash', 'cowbell', 'china']) {
      final p = pattern.copyWith(
        measures: [
          pattern.measures.first.copyWith(notes: [hit(instrument)]),
        ],
      );
      expect(PatternAudio.render(p, bank: bank), isNot(PatternAudio.render(p)));
    }
  });
  test('a closed hat chokes an open recording at its onset', () {
    final pattern = createInitialPattern();
    final p = pattern.copyWith(
      measures: [
        pattern.measures.first.copyWith(
          notes: [hit('open-hi-hat'), hit('closed-hi-hat', tick: 960)],
        ),
      ],
    );
    final syntheticBank = {
      'open-hi-hat': Float32List(144000)..fillRange(0, 144000, .5),
      'closed-hi-hat': Float32List(144000),
    };
    final wav = ByteData.sublistView(
      PatternAudio.render(p, bank: syntheticBank),
    );
    final choke = PatternAudio.sampleForTick(960, p.tempo);
    expect(wav.getInt16(44 + (choke - 200) * 2, Endian.little), greaterThan(0));
    expect(wav.getInt16(44 + choke * 2, Endian.little), 0);
    expect(wav.getInt16(44 + (choke + 1000) * 2, Endian.little), 0);
  });
  test('a hat choke is found across a measure boundary', () {
    final source = createInitialPattern();
    final pattern = source.copyWith(
      measures: [
        source.measures.first.copyWith(notes: [hit('open-hi-hat', tick: 3360)]),
        source.measures.last.copyWith(notes: [hit('pedal-hi-hat', tick: 480)]),
      ],
    );
    final syntheticBank = {
      'open-hi-hat': Float32List(144000)..fillRange(0, 144000, .5),
      'pedal-hi-hat': Float32List(144000),
    };
    final wav = ByteData.sublistView(
      PatternAudio.render(pattern, bank: syntheticBank),
    );
    final int choke = PatternAudio.sampleForTick(3840 + 480, pattern.tempo);
    expect(wav.getInt16(44 + (choke - 200) * 2, Endian.little), greaterThan(0));
    expect(wav.getInt16(44 + choke * 2, Endian.little), 0);
  });
  testWidgets('the packaged sample bank loads and is cached', (tester) async {
    await tester.runAsync(() async {
      final keys = {...DrumSamples.files.keys, ...DrumSamples.metronomeKeys};
      final first = await DrumSampleBank.load(keys: keys);
      expect(first.keys, unorderedEquals(keys));
      final next = await DrumSampleBank.load(keys: keys);
      for (final key in keys) {
        expect(next[key], same(first[key]));
      }
      final subset = await DrumSampleBank.load(
        keys: {'ride-choked', 'ride-bell-choked'},
      );
      expect(subset.keys, unorderedEquals(['ride-choked', 'ride-bell-choked']));
      expect(subset['ride-choked'], same(subset['ride-bell-choked']));
    });
  });

  test('cooperative WAV encoding matches the synchronous PCM output', () async {
    final pattern = createInitialPattern();
    final expected = PatternAudio.render(pattern, click: true, bank: bank);
    final result = await PatternAudio.renderCooperatively(
      pattern,
      click: true,
      bank: bank,
    );
    expect(result, orderedEquals(expected));
  });
}
