import 'dart:io';

import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/pattern_editing.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

DrumPattern ntProject({String id = 'nt-project-regression'}) =>
    PatternCodec.decodeDraft(
      File('test/fixtures/nt_duration_regression.ost').readAsStringSync(),
      id: id,
      createdAt: DateTime.utc(2026, 11, 18),
      modifiedAt: DateTime.utc(2026, 11, 18),
    );

// The user confirmed the original straight spelling, not the accidental fixed
// 160-tick opening value. Preserve its stored gate and restore inferred writing.
DrumPattern ntRestoredProject() {
  final p = ntProject(id: 'nt-restored');
  return p.copyWith(
    measures: [
      for (final m in p.measures)
        m.copyWith(
          notes: [
            for (final n in m.notes)
              n.roll == null ? n.copyWith(durationIsExplicit: false) : n,
          ],
        ),
    ],
  );
}

DrumPattern meterTransitionProject({bool changed = false}) {
  final p = ntRestoredProject();
  final fitting = p.measures.single.notes
      .where((n) => n.musicalEnd.wholeTicks <= 3840)
      .toList();
  final example = DrumPattern(
    id: changed ? 'meter-after' : 'meter-before',
    name: 'Meter transition regression',
    tempo: 86,
    kitInstrumentIds: p.effectiveKitInstrumentIds,
    measures: [
      for (final id in ['meter-a', 'meter-b'])
        Measure(
          id: id,
          timeSignature: const TimeSignature(9, 8),
          notes: fitting,
        ),
    ],
    createdAt: p.createdAt,
    modifiedAt: p.modifiedAt,
  );
  return changed
      ? PatternEditing.setTimeSignature(
          pattern: example,
          measureId: 'meter-b',
          timeSignature: const TimeSignature(8, 8),
          now: p.modifiedAt,
        )
      : example;
}
