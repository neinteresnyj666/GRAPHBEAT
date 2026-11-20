import 'package:ostinato/features/editor/domain/entities/note.dart';

import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';

import '../fixtures/linear_stem_example.dart';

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
    'primary beam is continuous and reaches stems at fractional zoom and DPR',
    () async {
      final base = linearStemExample();
      for (final down in [false, true]) {
        final pattern = base.copyWith(
          measures: [
            base.measures.single.copyWith(
              notes: [
                for (final (tick, duration) in [
                  (0, 480),
                  (480, 240),
                  (720, 240),
                ])
                  DrumNote(
                    id: 'h$tick',
                    stemDirection: down ? StemDirection.down : StemDirection.up,
                    instrumentId: 'hi-hat',
                    tick: tick,
                    durationTicks: duration,
                    durationIsExplicit: true,
                  ),
              ],
            ),
          ],
        );
        for (final dpr in [1.0, 1.25, 1.5, 2.0]) {
          for (final zoom in [.65, .73, .85, 1.0, 1.1, 1.25, 1.5, 2.0]) {
            final p = StaffPainter(
              pattern: pattern,
              palette: StudioPalette.dark,
              voicing: StaffVoicing.linear,
              zoom: zoom,
              devicePixelRatio: dpr,
              showTempoMarks: false,
            );
            final rec = ui.PictureRecorder();
            final canvas = ui.Canvas(rec);
            canvas.scale(dpr);
            canvas.translate(.37, .23);
            p.paint(canvas, ui.Size(p.width, StaffPainter.height));
            final picture = rec.endRecording();
            final image = await picture.toImage(
              (p.width * dpr + 4).ceil(),
              (StaffPainter.height * dpr + 4).ceil(),
            );
            final bytes = (await image.toByteData())!.buffer.asUint8List();
            // Scan through the entire primary beam, including both sides of the
            // middle stem. At this height no other symbols can hide a missing pixel.
            final y = (((down ? 169 : 47) * StaffPainter.scale + .23) * dpr)
                .floor();
            final start = ((p.xForTimelineTick(0) + (down ? 0 : 8) + .37) * dpr)
                .ceil();
            final end =
                ((p.xForTimelineTick(720) + (down ? -8 : 4) + .37) * dpr)
                    .floor();
            for (var x = start; x <= end; x++) {
              expect(
                bytes[(y * image.width + x) * 4],
                greaterThan(150),
                reason: 'gap at x=$x, zoom=$zoom, DPR=$dpr, down=$down',
              );
            }
            image.dispose();
            picture.dispose();
          }
        }
      }
    },
  );
}
