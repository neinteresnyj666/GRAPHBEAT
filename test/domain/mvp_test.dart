import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

void main() {
  test(
    'import rejects incompatible articulation and overlapping durations',
    () {
      final source = jsonDecode(
        PatternCodec.encode(createInitialPattern()),
      ) as Map<String, dynamic>;
      final bar = source['measures'][0];
      final notes = bar['notes'] as List;
      final firstHat = notes.first;
      firstHat['duration'] = 960;
      expect(
        () => PatternCodec.decode(jsonEncode(source)),
        throwsFormatException,
      );
      firstHat['duration'] = 480;
      final kick = notes.firstWhere((n) => n['instrument'] == 'kick');
      kick['articulation'] = 'open';
      expect(
        () => PatternCodec.decode(jsonEncode(source)),
        throwsFormatException,
      );
    },
  );
  test(
    'all meters and subdivisions accept the last cell without overrunning',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final c = container.read(editorControllerProvider.notifier);
      for (final meter in TimeSignature.presets) {
        for (final grid in GridSubdivision.values) {
          c.newPattern('Test');
          c.setSelectedTimeSignature(meter);
          c.setGrid(grid);
          final id = container.read(editorControllerProvider).selectedMeasureId;
          c.addNote(
            measureId: id,
            instrument: DrumKit.kick,
            tick: meter.measureTicks - 1,
          );
          final note = container.read(editorControllerProvider).selectedNote!;
          expect(note.tick % grid.tickStep, 0);
          expect(note.endTick, lessThanOrEqualTo(meter.measureTicks));
        }
      }
    },
  );

  test('note movement and measure edits are undoable', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    c.newPattern('Before');
    c.addNote(
      measureId: container.read(editorControllerProvider).selectedMeasureId,
      instrument: DrumKit.snare,
      tick: 0,
    );
    c.moveSelectedNote(1);
    expect(container.read(editorControllerProvider).selectedNote!.tick, 240);
    // Placement duration is an editing preference. It does not rewrite the
    // selected note or create a musical undo step.
    c.setPlacementDuration(480);
    expect(
      container.read(editorControllerProvider).placementDurationTicks,
      480,
    );
    expect(
      container.read(editorControllerProvider).selectedNote!.durationTicks,
      240,
    );
    c.duplicateMeasure();
    final bars = container.read(editorControllerProvider).pattern.measures;
    expect(bars[0].notes.single.id, isNot(bars[1].notes.single.id));
    c.reorderMeasure(-1);
    expect(container.read(editorControllerProvider).selectedMeasureIndex, 0);
    c.deleteMeasure();
    expect(container.read(editorControllerProvider).pattern.measureCount, 1);
    c.undo();
    expect(container.read(editorControllerProvider).pattern.measureCount, 2);
    c.rename('After');
    c.undo();
    expect(container.read(editorControllerProvider).pattern.name, 'Before');
  });

  test(
    'JSON round trip preserves music but gives imported records fresh IDs',
    () {
      final original = createInitialPattern();
      final restored = PatternCodec.decode(PatternCodec.encode(original));
      expect(PatternCodec.encode(restored), PatternCodec.encode(original));
      expect(restored.id, isNot(original.id));
      expect(
        restored.measures.first.notes.first.id,
        isNot(original.measures.first.notes.first.id),
      );
    },
  );

  test('untrusted JSON rejects out of range and malformed values', () {
    final data = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    for (final value in [-1, 0, 301]) {
      expect(
        () => PatternCodec.decode(jsonEncode({...data, 'tempo': value})),
        throwsFormatException,
      );
    }
    expect(
      () => PatternCodec.decode(jsonEncode({...data, 'measures': []})),
      throwsFormatException,
    );
    data['measures'][0]['notes'][0]['tick'] = -1;
    expect(() => PatternCodec.decode(jsonEncode(data)), throwsFormatException);
  });

  test(
    'both engraved voices cover every tick and preserve each note duration',
    () {
      final p = createInitialPattern();
      for (final bar in p.measures) {
        for (final voice in DrumVoice.values) {
          final tokens = StaffRhythm.voice(bar, voice);
          var at = 0;
          for (final token in tokens) {
            expect(token.tick, at);
            at += token.duration;
          }
          expect(at, bar.lengthTicks);
          for (final n in bar.notes.where(
            (n) => DrumKit.requireById(n.instrumentId).voice == voice,
          )) {
            expect(
              tokens
                  .where((t) => t.notes.contains(n))
                  .fold(0, (sum, t) => sum + t.duration),
              n.durationTicks,
            );
          }
        }
      }
    },
  );

  test('WAV contains PCM with exact tempo-derived length and deterministic samples', () {
    final p = createInitialPattern();
    final audio = PatternAudio.render(p);
    final bytes = ByteData.sublistView(audio);
    expect(ascii.decode(audio.sublist(0, 4)), 'RIFF');
    expect(bytes.getUint32(24, Endian.little), PatternAudio.sampleRate);
    expect(
      bytes.getUint32(40, Endian.little),
      PatternAudio.sampleForTick(p.totalTicks, p.tempo) * 2,
    );
    expect(audio.sublist(44).any((v) => v != 0), isTrue);
    expect(PatternAudio.render(p), audio);
    expect(PatternAudio.render(p, click: true), isNot(audio));
    expect(PatternAudio.sampleForTick(960, 120), 24000);
  });
}
