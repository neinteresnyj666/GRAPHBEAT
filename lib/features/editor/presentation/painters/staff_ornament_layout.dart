import '../../domain/entities/note.dart';
import '../../domain/services/staff_rhythm.dart';

import 'dart:math' as math;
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

  static final _sourceStemRows = Expando<List<double>>();

  /// Imported voices place each stem relative to its heads. Connected beats
  /// share one horizontal rail, including all secondary beam levels.
  static double stemEnd(
    NotationVoice voice,
    int index,
    double staffTop, {
    required bool up,
  }) {
    final token = voice.tokens[index];
    if (!token.notes.any((note) => note.importedVoice != null)) {
      return staffTop +
          (up ? -41 : 81) +
          (up ? -1 : 1) * voice.engravingLevel * 18;
    }
    final positions = _sourceStemRows[voice] ??= _importedStemPositions(voice);
    return staffTop + positions[index];
  }

  static List<double> _importedStemPositions(NotationVoice voice) {
    final positions = List<double>.filled(voice.tokens.length, 0);
    final directions = voice.directions;
    for (var first = 0; first < positions.length;) {
      final up = directions[first];
      var last = first;
      while (last + 1 < positions.length &&
          voice.beams[last].forward > 0 &&
          directions[last + 1] == up) {
        last++;
      }
      var end = up ? double.infinity : double.negativeInfinity;
      for (var i = first; i <= last; i++) {
        final token = voice.tokens[i];
        final length = 34.0 + math.max(0, token.beams - 2) * 6;
        for (final note in token.notes) {
          final head = StaffRhythm.notePosition(note) * 5.0;
          end = up
              ? math.min(end, head - length)
              : math.max(end, head + length);
        }
      }
      for (var i = first; i <= last; i++) {
        positions[i] = end.isFinite ? end : 0;
      }
      first = last + 1;
    }
    return positions;
  }
}
