import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/services/tuplet_editing.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/painters/tuplet_bracket_layout.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import 'instrument_families_test.dart' show part;
import '../domain/sequential_tuplet_voicing_test.dart'
    show sequentialTupletPart;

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
  test('sequential 5/3/straight notation has one normal voice and matching head geometry', () async {
    final p = sequentialTupletPart();
    final dir = Directory('build/tuplet-review');
    if (const bool.fromEnvironment('TUPLET_REVIEW')) {
      dir.createSync(recursive: true);
    }
    for (final mode in StaffVoicing.values) {
      final painter = StaffPainter(
        pattern: p,
        palette: StudioPalette.dark,
        voicing: mode,
      );
      final plan = StaffRhythm.plan(p.measures.single, mode);
      expect(plan.voices, hasLength(1));
      expect(plan.voices.single.engravingLevel, 0);
      for (final note in p.measures.single.notes) {
        final ref = NoteSelection(
          measureId: p.measures.single.id,
          noteId: note.id,
        );
        expect(painter.noteAt(painter.noteCenterFor(ref)!), ref);
      }
      final svg = await buildScoreSvg(pattern: p, voicing: mode);
      for (final grid in GridSubdivision.values) {
        expect(
          await buildScoreSvg(
            pattern: p.copyWith(grid: grid),
            voicing: mode,
          ),
          svg,
        );
      }
      if (const bool.fromEnvironment('TUPLET_REVIEW')) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..drawColor(const ui.Color(0xff111111), ui.BlendMode.src);
        painter.paint(canvas, ui.Size(painter.width, painter.renderedHeight));
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          painter.width.ceil(),
          painter.renderedHeight.ceil(),
        );
        File('${dir.path}/sequential-${mode.name}.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
        picture.dispose();
        File('${dir.path}/sequential-${mode.name}.svg').writeAsStringSync(svg);
      }
    }
    if (const bool.fromEnvironment('TUPLET_REVIEW')) {
      File('${dir.path}/sequential.ost')
          .writeAsStringSync(PatternCodec.encode(p));
      File('${dir.path}/sequential.pdf').writeAsBytesSync(
        await buildScorePdf(pattern: p, voicing: StaffVoicing.linear),
      );
    }
  });

  test('overlapping independent groups have separate brackets, exact head hit-tests and matching exports', () async {
    var p = part([
      for (final id in ['hi-hat', 'snare', 'ride'])
        for (var i = 0; i < 2; i++)
          DrumNote(
            id: '$id-$i',
            instrumentId: id,
            tick: i * 240,
            durationTicks: 240,
          ),
    ]);
    var bar = p.measures.single;
    for (final item in [('hi-hat', 5, 4), ('snare', 7, 4), ('ride', 9, 8)]) {
      bar = TupletEditing.apply(
        bar,
        actual: item.$2,
        normal: item.$3,
        selectedIds: {'${item.$1}-0', '${item.$1}-1'},
        instruments: [item.$1],
      );
    }
    p = p.copyWith(measures: [bar], name: 'Independent 5 7 9');
    final dir = Directory('build/tuplet-review');
    if (const bool.fromEnvironment('TUPLET_REVIEW')) {
      dir.createSync(recursive: true);
    }
    for (final mode in StaffVoicing.values) {
      final painter = StaffPainter(
        pattern: p,
        palette: StudioPalette.dark,
        voicing: mode,
      );
      final layout = TupletBracketLayout.positions(
        StaffRhythm.plan(bar, mode),
        staffTop: painter.staffTop,
      );
      expect(
        layout.values.where((v) => v.visible).map((v) => v.y).toSet().length,
        3,
      );
      expect(
        layout.values.map((v) => v.y),
        everyElement(greaterThanOrEqualTo(0)),
      );
      for (final n in bar.notes) {
        final ref = NoteSelection(measureId: bar.id, noteId: n.id);
        final center = painter.noteCenterFor(ref)!;
        expect(painter.noteAt(center), ref);
        expect(center.dy, lessThan(painter.renderedHeight));
      }
      final expected = await buildScoreSvg(pattern: p, voicing: mode);
      for (final grid in GridSubdivision.values) {
        expect(
          await buildScoreSvg(
            pattern: p.copyWith(grid: grid),
            voicing: mode,
          ),
          expected,
        );
      }
      if (const bool.fromEnvironment('TUPLET_REVIEW')) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xff111111), ui.BlendMode.src);
        painter.paint(canvas, ui.Size(painter.width, painter.renderedHeight));
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          painter.width.ceil(),
          painter.renderedHeight.ceil(),
        );
        File('${dir.path}/polyrhythm-${mode.name}.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
        picture.dispose();
        File('${dir.path}/polyrhythm-${mode.name}.svg')
            .writeAsStringSync(expected);
      }
    }
    if (const bool.fromEnvironment('TUPLET_REVIEW')) {
      File('${dir.path}/polyrhythm.ost')
          .writeAsStringSync(PatternCodec.encode(p));
      File('${dir.path}/polyrhythm.pdf').writeAsBytesSync(
        await buildScorePdf(pattern: p, voicing: StaffVoicing.linear),
      );
    }
  });
}
