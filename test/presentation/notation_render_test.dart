import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import '../fixtures/notation_examples.dart';
import '../domain/entered_rests_test.dart' show restFixture;
import '../domain/common_rest_spans_test.dart' show commonRestFixture;

Future<ui.Image> raster(
  DrumPattern p,
  StaffVoicing mode, {
  bool showTempoMarks = false,
}) async {
  final painter = StaffPainter(
    pattern: p,
    palette: StudioPalette.dark,
    voicing: mode,
    showTempoMarks: showTempoMarks,
  );
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xff111111), ui.BlendMode.src);
  painter.paint(canvas, ui.Size(painter.width, StaffPainter.height));
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    painter.width.ceil(),
    StaffPainter.height.ceil(),
  );
  picture.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final name in ['Bravura', 'Inter']) {
      final loader = FontLoader(name)
        ..addFont(
          rootBundle.load(
            name == 'Bravura'
                ? 'assets/fonts/Bravura.otf'
                : 'assets/fonts/InterVariable.ttf',
          ),
        );
      await loader.load();
    }
  });
  test('blank bars paint only staff lines in the writing area', () async {
    for (final mode in StaffVoicing.values) {
      final image = await raster(restFixture(), mode);
      final data = (await image.toByteData())!;
      // Away from the clef, meter, measure number and barlines, every column
      // must match: a hard-coded whole-rest fallback would add ink here.
      for (var y = 110; y < 220; y++) {
        final reference = (y * image.width + (image.width * .8).floor()) * 4;
        for (var x = (image.width * .3).floor(); x < image.width * .75; x++) {
          final at = (y * image.width + x) * 4;
          expect(
            data.getUint32(at),
            data.getUint32(reference),
            reason: '$mode unexpected ink at $x,$y',
          );
        }
      }
      image.dispose();
    }
  });
  test('screen pixels and exported vector notation are identical on every input grid', () async {
    final p = notationExamples()[2];
    for (final mode in StaffVoicing.values) {
      final reference = await buildScoreSvg(pattern: p, voicing: mode);
      final image = await raster(p, mode);
      final expected = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      for (final grid in GridSubdivision.values) {
        final changed = p.copyWith(grid: grid);
        expect(await buildScoreSvg(pattern: changed, voicing: mode), reference);
        final actual = await raster(changed, mode);
        expect((await actual.toByteData())!.buffer.asUint8List(), expected);
        actual.dispose();
      }
    }
  });
  test('tied continuation is selectable using its source event ID', () {
    final source = notationExamples()[6];
    final bar = source.measures.single;
    final p = source.copyWith(
      measures: [
        bar.copyWith(
          notes: [
            for (final note in bar.notes)
              if (note.id == 'sync')
                note.copyWith(durationTicks: 1200)
              else
                note,
          ],
        ),
      ],
    );
    final painter = StaffPainter(
      pattern: p,
      palette: StudioPalette.dark,
      voicing: StaffVoicing.handsFeet,
    );
    final x = painter.xForTimelineTick(2880);
    expect(
      painter.noteAt(ui.Offset(x, (88 + 3 * 5) * StaffPainter.scale)),
      const NoteSelection(measureId: 'durations', noteId: 'sync'),
    );
  });
  test(
    'audio PCM is unchanged by notation settings, input grids and rendering',
    () {
      final p = notationExamples().last;
      final reference = PatternAudio.render(p);
      for (final grid in GridSubdivision.values) {
        final changed = p.copyWith(
          grid: grid,
          measures: [
            p.measures.single.copyWith(
              notation: p.measures.single.notation.copyWith(
                detectTuplets: false,
              ),
            ),
          ],
        );
        expect(PatternAudio.render(changed), reference);
      }
    },
  );
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('write common-rest regression artifacts in every voicing', () async {
      final dir = Directory('build/notation-review')
        ..createSync(recursive: true);
      final pattern = restFixture().copyWith(
        measures: [commonRestFixture()],
        kitInstrumentIds: ['high-tom', 'low-tom', 'pedal-hi-hat'],
      );
      for (final mode in StaffVoicing.values) {
        final image = await raster(pattern, mode);
        File('${dir.path}/common-rest-${mode.name}.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
        File('${dir.path}/common-rest-${mode.name}.pdf').writeAsBytesSync(
          await buildScorePdf(pattern: pattern, voicing: mode),
        );
      }
    });
    test('write representative review artifacts', () async {
      final dir = Directory('build/notation-review')
        ..createSync(recursive: true);
      for (final p in notationExamples()) {
        final id = p.measures.single.id;
        final image = await raster(p, StaffVoicing.handsFeet);
        File('${dir.path}/$id.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
        File('${dir.path}/$id.pdf').writeAsBytesSync(
          await buildScorePdf(pattern: p, voicing: StaffVoicing.handsFeet),
        );
        File('${dir.path}/$id.json').writeAsStringSync(PatternCodec.encode(p));
      }
    });
  }
}
