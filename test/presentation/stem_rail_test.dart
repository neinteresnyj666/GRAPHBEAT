import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';

Measure bar(StemDirection first, StemDirection second) => Measure(
  id: 'bar',
  timeSignature: const TimeSignature(11, 8),
  notes: [
    DrumNote(
      id: 'a',
      instrumentId: 'kick',
      tick: 0,
      durationTicks: 40,
      stemDirection: first,
    ),
    DrumNote(
      id: 'b',
      instrumentId: 'kick',
      tick: 240,
      durationTicks: 40,
      stemDirection: second,
    ),
    const DrumNote(id: 'c', instrumentId: 'kick', tick: 480, durationTicks: 40),
  ],
);
List<bool> directions(Measure measure) {
  final tokens = StaffRhythm.engraved(measure, StaffVoicing.handsFeet, 1);
  return StaffRhythm.stemDirections(
    tokens,
    StaffRhythm.beamPlan(
      tokens,
      measure.timeSignature,
      GridSubdivision.sixteenth,
    ),
    defaultUp: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Bravura')
      ..addFont(rootBundle.load('assets/fonts/Bravura.otf'));
    await loader.load();
  });
  test(
    'a flipped kick inside a lower beam stays attached to the lower rail',
    () {
      expect(
        directions(bar(StemDirection.automatic, StemDirection.up)).take(2),
        [false, false],
      );
    },
  );
  test('mixed overrides follow the voice in every voicing', () {
    for (final mode in StaffVoicing.values) {
      final measure = bar(StemDirection.automatic, StemDirection.up);
      final voice = mode == StaffVoicing.linear ? 0 : 1;
      final tokens = StaffRhythm.engraved(measure, mode, voice);
      final links = StaffRhythm.beamPlan(
        tokens,
        measure.timeSignature,
        GridSubdivision.sixteenth,
      );
      final resolved = StaffRhythm.stemDirections(
        tokens,
        links,
        defaultUp: voice == 0,
      );
      expect(resolved.take(2), [voice == 0, voice == 0]);
    }
  });
  test('contradicting chord overrides do not depend on note order', () {
    final a = const DrumNote(
      id: 'a',
      instrumentId: 'kick',
      tick: 0,
      durationTicks: 240,
      stemDirection: StemDirection.up,
    );
    final b = const DrumNote(
      id: 'b',
      instrumentId: 'snare',
      tick: 0,
      durationTicks: 240,
      stemDirection: StemDirection.down,
    );
    for (final chord in [
      [a, b],
      [b, a],
    ]) {
      final tokens = [StaffToken(0, 240, chord)];
      final links = StaffRhythm.beamPlan(
        tokens,
        TimeSignature.fourFour,
        GridSubdivision.sixteenth,
      );
      expect(StaffRhythm.stemDirections(tokens, links, defaultUp: false), [
        false,
      ]);
    }
  });
  test('an entirely flipped beam retains its manual direction', () {
    expect(directions(bar(StemDirection.up, StemDirection.up)).take(2), [
      true,
      true,
    ]);
  });
  test('a broken beam allows an independent manual stem direction', () {
    final original = bar(StemDirection.automatic, StemDirection.up);
    final broken = original.copyWith(
      notes: [
        original.notes.first.copyWith(beamDirective: BeamDirective.breakBeam),
        ...original.notes.skip(1),
      ],
    );
    expect(directions(broken).take(2), [false, true]);
  });
  test(
    'the kick stem is painted continuously from the head to the lower beam',
    () async {
      final now = DateTime.utc(2026);
      final painter = StaffPainter(
        pattern: DrumPattern(
          id: 'p',
          name: 'Rail regression',
          tempo: 90,
          measures: [bar(StemDirection.automatic, StemDirection.up)],
          createdAt: now,
          modifiedAt: now,
        ),
        palette: StudioPalette.dark,
        voicing: StaffVoicing.handsFeet,
      );
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      painter.paint(canvas, ui.Size(painter.width, StaffPainter.height));
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        painter.width.ceil(),
        StaffPainter.height.ceil(),
      );
      final pixels = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      // A down stem lies on the left of its kick head. Check well away from
      // staff lines and noteheads, between the bass drum and the lower rail.
      final x = (painter.xForTimelineTick(240) - 5.9 * StaffPainter.scale)
          .round();
      for (
        var y = (150 * StaffPainter.scale).round();
        y < (166 * StaffPainter.scale).round();
        y++
      ) {
        final opaque = [
          x - 1,
          x,
          x + 1,
        ].any((xx) => pixels.getUint8((y * image.width + xx) * 4 + 3) > 100);
        expect(opaque, isTrue, reason: 'missing kick stem at y=$y');
      }
      image.dispose();
      picture.dispose();
    },
  );
}
