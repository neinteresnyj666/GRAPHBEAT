import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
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
  test(
    'flipped sixteenths have two lower beams and no stale upper connection',
    () async {
      final p = linearStemExample(flipped: true);
      final painter = StaffPainter(
        pattern: p,
        palette: StudioPalette.dark,
        voicing: StaffVoicing.linear,
      );
      final image = await render.raster(p, StaffVoicing.linear);
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final middle =
          (painter.xForTimelineTick(480) + painter.xForTimelineTick(720)) / 2 -
          6 * StaffPainter.scale;
      bool ink(double yy) {
        final x = middle.round(), y = (yy * StaffPainter.scale).round();
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if (data.getUint8(((y + dy) * image.width + x + dx) * 4) > 100) {
              return true;
            }
          }
        }
        return false;
      }

      expect(ink(169), isTrue);
      expect(ink(169 - StaffGlyphs.beamSeparation), isTrue);
      expect(ink(47), isFalse);
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      final svg = await buildScoreSvg(pattern: p, voicing: StaffVoicing.linear);
      for (final grid in GridSubdivision.values) {
        final changed = p.copyWith(grid: grid);
        final current = await render.raster(changed, StaffVoicing.linear);
        expect((await current.toByteData())!.buffer.asUint8List(), pixels);
        current.dispose();
        expect(
          await buildScoreSvg(pattern: changed, voicing: StaffVoicing.linear),
          svg,
        );
      }
    },
  );
  test(
    'Linear overrides do not change other voicing pixels or PDF vectors',
    () async {
      for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
        final before = await render.raster(linearStemExample(), mode);
        final after = await render.raster(
          linearStemExample(flipped: true),
          mode,
        );
        expect(
          (await after.toByteData())!.buffer.asUint8List(),
          (await before.toByteData())!.buffer.asUint8List(),
        );
        before.dispose();
        after.dispose();
        expect(
          await buildScoreSvg(
            pattern: linearStemExample(flipped: true),
            voicing: mode,
          ),
          await buildScoreSvg(pattern: linearStemExample(), voicing: mode),
        );
      }
    },
  );
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('write exact manual-stem review examples', () async {
      final dir = Directory('build/linear-stems-review')
        ..createSync(recursive: true);
      for (final flipped in [false, true]) {
        final p = linearStemExample(flipped: flipped);
        final name = flipped ? 'after' : 'before';
        final image = await render.raster(p, StaffVoicing.linear);
        File('${dir.path}/$name.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
        File('${dir.path}/$name.ost').writeAsStringSync(PatternCodec.encode(p));
        File('${dir.path}/$name.pdf').writeAsBytesSync(
          await buildScorePdf(pattern: p, voicing: StaffVoicing.linear),
        );
      }
    });
  }
}
