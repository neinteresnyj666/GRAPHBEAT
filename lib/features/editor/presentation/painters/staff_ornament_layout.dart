import '../../domain/entities/note.dart';
import '../../domain/services/staff_rhythm.dart';

import 'dart:ui';

import 'staff_glyphs.dart';

/// Visual ornament geometry shared by Canvas and vector export.
abstract final class StaffOrnamentLayout {
  static bool graceStemsUp(GraceGroup group) =>
      group.kind != GraceGroupKind.drag ||
      group.hits.any((hit) => StaffRhythm.position(hit.instrumentId) < 4);

  static const dragHeadSize = 28.0;
  static const dragStemHeight = 23.0;
  static const dragBeamThickness = 2.4;
  static const dragBeamSeparation = 4.0;

  /// Solid tremolo strokes sit toward the head, clear of every rhythmic beam.
  /// Their slope is always ascending on the page, for either stem direction.
  static List<List<Offset>> rollStrokes({
    required double stemX,
    required double stemEnd,
    required bool stemsUp,
    required int beamCount,
    required int strokeCount,
  }) {
    final lastBeam =
        (beamCount > 0 ? beamCount - 1 : 0) * StaffGlyphs.beamSeparation;
    final first = lastBeam + StaffGlyphs.beamThickness / 2 + 4 + 3.5;
    return [
      for (var i = 0; i < strokeCount; i++)
        [
          Offset(
            stemX - 5,
            stemEnd + (stemsUp ? 1 : -1) * (first + i * 5.5) + .5,
          ),
          Offset(
            stemX + 5,
            stemEnd + (stemsUp ? 1 : -1) * (first + i * 5.5) - 3.5,
          ),
          Offset(
            stemX + 5,
            stemEnd + (stemsUp ? 1 : -1) * (first + i * 5.5) - .5,
          ),
          Offset(
            stemX - 5,
            stemEnd + (stemsUp ? 1 : -1) * (first + i * 5.5) + 3.5,
          ),
        ],
    ];
  }
}
