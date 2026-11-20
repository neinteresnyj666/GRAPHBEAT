import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import '../fixtures/linear_stem_example.dart';
import 'notation_render_test.dart' as render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in ['Bravura', 'Inter']) {
      await (FontLoader(font)..addFont(
            rootBundle.load(
              font == 'Bravura'
                  ? 'assets/fonts/Bravura.otf'
                  : 'assets/fonts/InterVariable.ttf',
            ),
          ))
          .load();
    }
  });
  final base = linearStemExample();
  final bar = base.measures.single.copyWith(
    notes: [
      const DrumNote(
        id: 'a',
        instrumentId: 'kick',
        tick: 0,
        durationTicks: 240,
        durationIsExplicit: true,
      ),
      const DrumNote(
        id: 'b',
        instrumentId: 'hi-hat',
        tick: 240,
        durationTicks: 240,
        durationIsExplicit: true,
      ),
      const DrumNote(
        id: 'c',
        instrumentId: 'snare',
        tick: 480,
        durationTicks: 480,
        durationIsExplicit: true,
      ),
    ],
  );
  final before = base.copyWith(measures: [bar]);
  final after = before.copyWith(
    measures: [
      bar.copyWith(
        notes: [
          bar.notes[0].copyWith(beamDirective: BeamDirective.breakSecondary),
          ...bar.notes.skip(1),
        ],
      ),
    ],
  );

  test(
    'real selection command retains both hooks and timing, undo restores',
    () {
      final container = ProviderContainer.test();
      final c = container.read(editorControllerProvider.notifier);
      c.openPattern(before);
      c.setVoicing(StaffVoicing.linear);
      c.selectNotes(
        [
          for (final id in ['a', 'b'])
            NoteSelection(measureId: bar.id, noteId: id),
        ],
        origin: SelectionOrigin.scoreObjects,
        range: null,
      );
      c.setBeamDirective(BeamDirective.breakSecondary);
      final current = container.read(editorControllerProvider).pattern;
      final original = StaffRhythm.plan(bar, StaffVoicing.linear).voices.single;
      final voice = StaffRhythm.plan(
        current.measures.single,
        StaffVoicing.linear,
      ).voices.single;
      expect(
        voice.tokens.map((t) => (t.position, t.length, t.sourceIds.join(','))),
        original.tokens.map(
          (t) => (t.position, t.length, t.sourceIds.join(',')),
        ),
      );
      expect(voice.beams.take(3).map((b) => (b.backward, b.forward)), [
        (0, 1),
        (1, 1),
        (1, 0),
      ]);
      expect(StaffRhythm.beamletDirection(voice.tokens, voice.beams, 0), 1);
      expect(StaffRhythm.beamletDirection(voice.tokens, voice.beams, 1), -1);
      c.undo();
      expect(
        StaffRhythm.plan(
          container.read(editorControllerProvider).pattern.measures.single,
          StaffVoicing.linear,
        ).voices.single.beams.first.forward,
        2,
      );
      c.redo();
      expect(
        container
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .notes
            .first
            .beamDirective,
        BeamDirective.breakSecondary,
      );
    },
  );

  test('secondary breaks retain hooks for 16th, 32nd and 64th levels', () {
    for (final duration in [240, 120, 60]) {
      for (final direction in [StemDirection.up, StemDirection.down]) {
        final notes = [
          for (var i = 0; i < 3; i++)
            DrumNote(
              id: '$i',
              instrumentId: 'snare',
              tick: i * duration,
              durationTicks: duration,
              durationIsExplicit: true,
              linearStemDirection: direction,
              beamDirective: i < 2
                  ? BeamDirective.breakSecondary
                  : BeamDirective.automatic,
            ),
        ];
        final voice = StaffRhythm.plan(
          bar.copyWith(notes: notes),
          StaffVoicing.linear,
        ).voices.single;
        expect(voice.tokens.take(3).map((t) => t.duration), [
          duration,
          duration,
          duration,
        ]);
        expect(voice.beams[0].forward, 1);
        expect(StaffRhythm.beamletDirection(voice.tokens, voice.beams, 0), 1);
        // Consecutive explicit cuts still retain the receiving hook.
        expect(voice.beams[1].forward, 1);
        expect(StaffRhythm.beamletDirection(voice.tokens, voice.beams, 1), -1);
        expect(
          voice.directions.take(3),
          List.filled(3, direction == StemDirection.up),
        );
      }
    }
  });

  test(
    'screen and PDF retain receiving hook inside continuous primary beam',
    () async {
      final painter = StaffPainter(
        pattern: after,
        palette: StudioPalette.dark,
        voicing: StaffVoicing.linear,
      );
      final image = await render.raster(after, StaffVoicing.linear);
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      bool ink(double xx, double yy) {
        final x = (xx * StaffPainter.scale).round();
        final y = (yy * StaffPainter.scale).round();
        for (var dy = -1; dy <= 1; dy++) {
          if (data.getUint8(((y + dy) * image.width + x) * 4) > 100) {
            return true;
          }
        }
        return false;
      }

      final first = painter.xForTimelineTick(0) / StaffPainter.scale;
      final second = painter.xForTimelineTick(240) / StaffPainter.scale;
      expect(ink(first + 11, 47 + StaffGlyphs.beamSeparation), isTrue);
      expect(ink(second + 1, 47 + StaffGlyphs.beamSeparation), isTrue);
      expect(
        ink((first + second) / 2, 47 + StaffGlyphs.beamSeparation),
        isFalse,
      );
      expect(ink((first + second) / 2, 47), isTrue);
      final svg = await buildScoreSvg(
        pattern: after,
        voicing: StaffVoicing.linear,
      );
      final hooks =
          RegExp(
                r'<path d="M([\d.]+) ([\d.]+)L([\d.]+) ([\d.]+)"[^>]+stroke-width="([\d.]+)"',
              )
              .allMatches(svg)
              .where(
                (m) =>
                    (double.parse(m[2]!) -
                                (47 + StaffGlyphs.beamSeparation) *
                                    StaffPainter.scale)
                            .abs() <
                        .02 &&
                    m[2] == m[4] &&
                    (double.parse(m[5]!) -
                                StaffGlyphs.beamThickness * StaffPainter.scale)
                            .abs() <
                        .02,
              )
              .toList();
      expect(hooks, hasLength(2));
      expect(
        double.parse(hooks[0][3]!) - double.parse(hooks[0][1]!),
        closeTo(9 * StaffPainter.scale, .02),
      );
      expect(
        double.parse(hooks[1][3]!) - double.parse(hooks[1][1]!),
        closeTo(-9 * StaffPainter.scale, .02),
      );
      expect(
        svg,
        isNot(
          await buildScoreSvg(pattern: before, voicing: StaffVoicing.linear),
        ),
      );
      if (const bool.fromEnvironment('NOTATION_REVIEW')) {
        final dir = Directory('build/secondary-beams-review')
          ..createSync(recursive: true);
        File('${dir.path}/after.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        File('${dir.path}/after.ost')
            .writeAsStringSync(PatternCodec.encode(after));
        File('${dir.path}/after.pdf').writeAsBytesSync(
          await buildScorePdf(pattern: after, voicing: StaffVoicing.linear),
        );
      }
      image.dispose();
    },
  );
}
