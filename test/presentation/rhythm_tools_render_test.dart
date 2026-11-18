import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/triplet_feel.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/rhythmic_performance.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import '../domain/rhythm_tools_test.dart' show straight;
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
  test(
    'manual ties share screen/PDF geometry and survive system breaks',
    () async {
      final bar = straight.measures.single;
      final p = straight.copyWith(
        measures: [
          Measure(
            id: 'from',
            timeSignature: bar.timeSignature,
            notes: [
              const DrumNote(
                id: 'a',
                instrumentId: 'snare',
                tick: 3360,
                durationTicks: 480,
                durationIsExplicit: true,
                tieToNext: true,
              ),
            ],
          ),
          Measure(
            id: 'to',
            timeSignature: bar.timeSignature,
            notes: [
              const DrumNote(
                id: 'b',
                instrumentId: 'snare',
                tick: 0,
                durationTicks: 480,
                durationIsExplicit: true,
              ),
            ],
          ),
        ],
      );
      expect(
        RhythmicPerformance(p).continuations,
        contains((measureId: 'to', noteId: 'b')),
      );
      for (final mode in StaffVoicing.values) {
        final painter = StaffPainter(
          pattern: p,
          palette: StudioPalette.dark,
          voicing: mode,
        );
        expect(painter.manualTieCurves, hasLength(1));
        for (final bar in p.measures) {
          final fragment = p.copyWith(measures: [bar]);
          expect(
            StaffPainter(
              pattern: fragment,
              tieContext: p,
              palette: StudioPalette.dark,
              voicing: mode,
            ).manualTieCurves,
            hasLength(1),
          );
        }
        final svg = await buildScoreSvg(pattern: p, voicing: mode);
        expect(svg, contains(' Q'));
      }
      if (const bool.fromEnvironment('NOTATION_REVIEW')) {
        final dir = Directory('build/rhythm-tools-review')
          ..createSync(recursive: true);
        for (final item in [
          (name: 'ties', pattern: p),
          (name: 'straight', pattern: straight),
          (
            name: 'feel',
            pattern: straight.copyWith(
              measures: [
                bar.copyWith(
                  notation: const NotationSettings(
                    tripletFeel: TripletFeel.triplet8th,
                  ),
                ),
              ],
            ),
          ),
          (
            name: 'triplets',
            pattern: straight.copyWith(
              measures: [
                bar.copyWith(
                  notes: [
                    for (var i = 0; i < 3; i++)
                      bar.notes[i].copyWith(tick: i * 320, durationTicks: 320),
                  ],
                  notation: NotationSettings(
                    tuplets: [
                      TupletHint(
                        start: MusicalPosition.fromTicks(0),
                        baseDuration: 480,
                        instruments: const ['snare'],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          (
            name: 'tied',
            pattern: straight.copyWith(
              measures: [
                bar.copyWith(
                  notes: [
                    for (var i = 0; i < 3; i++)
                      bar.notes[i].copyWith(tieToNext: i < 2),
                  ],
                ),
              ],
            ),
          ),
        ]) {
          final image = await render.raster(item.pattern, StaffVoicing.linear);
          File('${dir.path}/${item.name}.png').writeAsBytesSync(
            (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
                .asUint8List(),
          );
          image.dispose();
          File('${dir.path}/${item.name}.ost')
              .writeAsStringSync(PatternCodec.encode(item.pattern));
          File('${dir.path}/${item.name}.pdf').writeAsBytesSync(
            await buildScorePdf(
              pattern: item.pattern,
              voicing: StaffVoicing.linear,
            ),
          );
        }
      }
    },
  );
}
