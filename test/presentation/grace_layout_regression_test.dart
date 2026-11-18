import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/selection_loop.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_measure_layout.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../fixtures/screenshot_rhythm.dart';
import '../fixtures/syncopated_intro.dart';
import '../fixtures/duration_edit_groove.dart';
import '../fixtures/nt_project.dart';
import 'notation_render_test.dart' as render;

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
  test('leading grace heads clear the meter for narrow, wide and reflowed measures', () {
    for (final count in [1, 3, 8]) {
      for (final meter in [
        TimeSignature.fourFour,
        const TimeSignature(11, 8),
      ]) {
        for (final width in [240.0, 608.0, 1200.0]) {
          final original = screenshotRhythm(graceCount: count);
          final measure = original.measures.single.copyWith(
            timeSignature: meter,
          );
          final geometry = StaffMeasureLayout(measure, width);
          // Include the furthest left chord-head displacement and grace head width.
          final leftmost =
              60 + StaffMeasureLayout.graceX(geometry.x(0) - 9, count - 1) - 6;
          expect(
            leftmost,
            greaterThan(99),
            reason: 'count=$count width=$width meter=$meter',
          );
          expect(geometry.usable, greaterThan(0));
        }
      }
    }
  });
  test('grace padding is included in hit testing, preview and time-coordinate mapping', () {
    final p = screenshotRhythm();
    for (final width in [240.0, 608.0, 1200.0]) {
      final painter = StaffPainter(
        pattern: p,
        palette: StudioPalette.dark,
        voicing: StaffVoicing.linear,
        sheetBarWidths: [width],
      );
      for (final tick in [0.0, 320.0, 640.0, 1920.0, 3200.0]) {
        final x = painter.xForTimelineTick(tick);
        expect(painter.measureTickForX(0, x), closeTo(tick, 0.000001));
        expect(painter.continuousTimelineTickForX(x), closeTo(tick, 0.000001));
        expect(painter.timelineTickForX(x), closeTo(tick, 0.000001));
      }
      final center = ui.Offset(
        painter.xForTimelineTick(0),
        103 * StaffPainter.scale,
      );
      expect(
        painter.noteAt(center),
        const NoteSelection(measureId: 'reference', noteId: 'snare-0'),
      );
      expect(
        painter
            .previewAt(
              center,
              selectedMeasureId: 'reference',
              visibleInstruments: [DrumKit.snare],
              durationTicks: 960,
            )
            ?.existingNoteId,
        'snare-0',
      );
      expect(
        painter.notesInRect(
          ui.Rect.fromCenter(center: center, width: 4, height: 4),
        ),
        contains(
          const NoteSelection(measureId: 'reference', noteId: 'snare-0'),
        ),
      );
      final graceX =
          (60 + StaffMeasureLayout.graceX(painter.measureLayout(0).x(0), 0)) *
          StaffPainter.scale;
      expect(
        painter.timeSignatureMeasureAt(ui.Offset(graceX, center.dy)),
        isNull,
      );
    }
  });
  test('the screenshot rhythm retains notation, PDF content and selected-note ends across all grids', () async {
    final p = screenshotRhythm();
    for (final mode in StaffVoicing.values) {
      final reference = await buildScoreSvg(pattern: p, voicing: mode);
      for (final grid in GridSubdivision.values) {
        final changed = p.copyWith(grid: grid);
        expect(await buildScoreSvg(pattern: changed, voicing: mode), reference);
      }
    }
    for (final grid in GridSubdivision.values) {
      final state = EditorState.initial(pattern: p.copyWith(grid: grid))
          .copyWith(voicing: StaffVoicing.linear);
      final span = selectedNoteSpan(state, {
        const NoteSelection(measureId: 'reference', noteId: 'snare-3200'),
      });
      expect(span!.loop.endTick, 3840);
    }
  });
  for (final p in [
    syncopatedIntro(),
    elevenEightGroove(),
    restCollisionGroove(),
    shortNoteGroove(60),
    shortNoteGroove(120),
    durationEditGroove(),
    durationEditGroove(duration: 480),
    durationEditGroove(duration: 240),
    durationEditGroove(duration: 60),
    ntProject(),
    ntRestoredProject(),
    meterTransitionProject(),
    meterTransitionProject(changed: true),
  ]) {
    test('${p.id} is stable on all grids and voicings', () async {
      final directory = const bool.fromEnvironment('NOTATION_REVIEW')
          ? (Directory('build/syncopation-review/${p.id}')
              ..createSync(recursive: true))
          : null;
      for (final mode in StaffVoicing.values) {
        final svg = await buildScoreSvg(pattern: p, voicing: mode);
        final image = await render.raster(
          p,
          mode,
          showTempoMarks: p.id == 'nt-project-regression',
        );
        final pixels = (await image.toByteData())!.buffer.asUint8List();
        if (directory != null) {
          File('${directory.path}/${mode.name}.svg').writeAsStringSync(svg);
          if (p.id.startsWith('nt-')) {
            File(
              '${directory.path}/${mode.name}.pdf',
            ).writeAsBytesSync(await buildScorePdf(pattern: p, voicing: mode));
          }
          File('${directory.path}/${mode.name}.png').writeAsBytesSync(
            (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
                .asUint8List(),
          );
        }
        image.dispose();
        for (final grid in GridSubdivision.values) {
          final changed = p.copyWith(grid: grid);
          expect(await buildScoreSvg(pattern: changed, voicing: mode), svg);
          final raster = await render.raster(
            changed,
            mode,
            showTempoMarks: p.id == 'nt-project-regression',
          );
          expect((await raster.toByteData())!.buffer.asUint8List(), pixels);
          raster.dispose();
        }
      }
      if (directory != null) {
        File('${directory.path}/reference.json')
            .writeAsStringSync(PatternCodec.encode(p));
      }
    });
  }
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('render screenshot regression for visual inspection', () async {
      final p = screenshotRhythm();
      final directory = Directory('build/mixed-tuplet-review')
        ..createSync(recursive: true);
      final painter = StaffPainter(
        pattern: p,
        palette: StudioPalette.dark,
        voicing: StaffVoicing.linear,
        showTempoMarks: false,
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
      File('${directory.path}/reference.png').writeAsBytesSync(
        (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List(),
      );
      image.dispose();
      picture.dispose();
      File('${directory.path}/reference.pdf').writeAsBytesSync(
        await buildScorePdf(pattern: p, voicing: StaffVoicing.linear),
      );
      File('${directory.path}/reference.json')
          .writeAsStringSync(PatternCodec.encode(p));
    });
  }
}
