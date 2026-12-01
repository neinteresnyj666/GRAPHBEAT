import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_mix.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/editor/domain/entities/triplet_feel.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/projects/presentation/video_export_plan.dart';

DrumNote hit(String id, int tick, {GraceGroup? grace}) => DrumNote(
  id: id,
  instrumentId: 'snare',
  tick: tick,
  durationTicks: 240,
  graceGroup: grace,
);

List<int> attacks(Uint8List wav) {
  final data = ByteData.sublistView(wav);
  return [
    for (var i = 44; i < wav.length; i += 2)
      if (data.getInt16(i, Endian.little) != 0) (i - 44) ~/ 2,
  ];
}

final impulses = {
  'snare': Float32List.fromList([.8]),
};

void main() {
  test(
    'global 60 fps cursor includes pickup and non-frame-aligned repeats',
    () {
      final p = createEmptyPattern('Odd cycle').copyWith(tempo: 91);
      final plan = VideoExportPlan(
        EditorState.initial(pattern: p).copyWith(
          loopRange: const TimelineRangeSelection(startTick: 0, endTick: 960),
        ),
        selection: true,
        repetitions: 4,
      );
      const lead = .08;
      expect(plan.tickForVideoFrame(0, lead), closeTo(0, 1e-5));
      expect(plan.tickForVideoFrame(4, lead), closeTo(0, 1e-5));
      for (var frame = 5; frame < 150; frame++) {
        final expected =
            ((frame / 60 - lead) % plan.cycleSeconds) * 91 * 960 / 60;
        expect(plan.tickForVideoFrame(frame, lead), closeTo(expected, 1e-5));
      }
    },
  );
  test('finite selection loops have exact samples, membership and no boundary duplicate', () async {
    final p = createEmptyPattern('Video').copyWith(tempo: 120);
    final pattern = p.copyWith(
      measures: [
        p.measures.first.copyWith(
          notes: [hit('first', 0), hit('middle', 960), hit('outside', 1920)],
        ),
      ],
    );
    final result = await PatternAudio.renderVideoLoop(
      pattern,
      startTick: 0,
      endTick: 1920,
      repetitions: 3,
      bank: impulses,
    );
    expect(result.cycleSeconds, 1);
    expect(result.wav.length, 44 + 3 * 48000 * 2);
    expect(attacks(result.wav), [0, 24000, 48000, 72000, 96000, 120000]);
    final selected = await PatternAudio.renderVideoLoop(
      pattern,
      startTick: 0,
      endTick: 1920,
      repetitions: 3,
      bank: impulses,
      members: {(measureId: pattern.measures.first.id, noteId: 'middle')},
    );
    expect(attacks(selected.wav), [24000, 72000, 120000]);
    expect(pattern.measures.first.notes.length, 3);
  });

  test(
    'drag pickup is included once before transport, then precedes each repeat',
    () async {
      final p = createEmptyPattern('Drag').copyWith(tempo: 120);
      final grace = GraceGroup(
        kind: GraceGroupKind.drag,
        hits: const [
          GraceHit(id: 'g1', instrumentId: 'snare', delayTicksBefore: 80),
          GraceHit(id: 'g2', instrumentId: 'snare', delayTicksBefore: 160),
        ],
      );
      final pattern = p.copyWith(
        measures: [
          p.measures.first.copyWith(notes: [hit('drag', 0, grace: grace)]),
        ],
      );
      final result = await PatternAudio.renderVideoLoop(
        pattern,
        startTick: 0,
        endTick: 960,
        repetitions: 2,
        bank: impulses,
      );
      expect(result.leadSeconds, closeTo(1 / 12, 1e-8));
      expect(attacks(result.wav), [0, 2000, 4000, 24000, 26000, 28000]);
      expect(result.wav.length, 44 + 52000 * 2);
    },
  );

  test('cursor inverse follows tempo changes and swung eighths independently of Grid', () {
    final p = createEmptyPattern('Feel').copyWith(
      tempo: 120,
      tempoRegions: const [
        TempoRegion(startTick: 1920, endTick: 3840, bpm: 60),
      ],
    );
    final pattern = p.copyWith(
      measures: [
        p.measures.first.copyWith(
          notation: p.measures.first.notation.copyWith(
            tripletFeel: TripletFeel.triplet8th,
          ),
          notes: [hit('a', 0), hit('b', 480)],
        ),
      ],
    );
    final state = EditorState.initial(pattern: pattern);
    final plan = VideoExportPlan(state, selection: false, repetitions: 2);
    expect(plan.cycleSeconds, 3);
    expect(plan.tickAtSeconds(1 / 3), closeTo(480, 1e-5));
    expect(plan.tickAtSeconds(2), closeTo(2880, 1e-5));
    for (final grid in GridSubdivision.values) {
      final other = VideoExportPlan(
        state.copyWith(grid: grid),
        selection: false,
        repetitions: 2,
      );
      expect(other.tickAtSeconds(1 / 3), closeTo(480, 1e-5));
      expect(other.score.measures.first.notes, pattern.measures.first.notes);
    }
  });

  test(
    'selection respects saved range, note membership, mute and project sample',
    () async {
      final p = createEmptyPattern('Selected').copyWith(tempo: 120);
      final pattern = p.copyWith(
        measures: [
          p.measures.first.copyWith(
            notes: [hit('a', 0), hit('b', 960), hit('c', 1920)],
          ),
        ],
      );
      final state = EditorState.initial(pattern: pattern).copyWith(
        loopRange: const TimelineRangeSelection(startTick: 960, endTick: 1920),
        selectedNotes: {
          NoteSelection(measureId: pattern.measures.first.id, noteId: 'b'),
        },
        selectionOrigin: SelectionOrigin.gridNotes,
      );
      final plan = VideoExportPlan(state, selection: true, repetitions: 2);
      expect(plan.score.measures.first.notes.map((n) => n.id), ['b']);
      expect(plan.audio, same(pattern));
      final muted = await PatternAudio.renderVideoLoop(
        pattern.copyWith(
          instrumentMix: {'snare': const InstrumentMixSettings(muted: true)},
        ),
        startTick: 960,
        endTick: 1920,
        repetitions: 2,
        bank: impulses,
      );
      expect(attacks(muted.wav), isEmpty);
      final custom = await PatternAudio.renderVideoLoop(
        pattern,
        startTick: 960,
        endTick: 1920,
        repetitions: 1,
        bank: {
          ...impulses,
          'project:snare': Float32List.fromList([0]),
        },
      );
      expect(attacks(custom.wav), isEmpty);
    },
  );

  test(
    'invalid ranges and impractical duration fail before recording',
    () async {
      final p = createEmptyPattern('Bounds').copyWith(tempo: 30);
      expect(
        () => VideoExportPlan(
          EditorState.initial(pattern: p),
          selection: false,
          repetitions: 33,
        ),
        throwsArgumentError,
      );
      expect(
        () => PatternAudio.renderVideoLoop(
          p,
          startTick: 100,
          endTick: 99,
          repetitions: 1,
          bank: impulses,
        ),
        throwsArgumentError,
      );
    },
  );
}
