import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import 'notation_render_test.dart' as render;

final heads = [
  (DrumKit.china, DrumTechnique.standard, 'China'),
  (DrumKit.splash, DrumTechnique.standard, 'Splash'),
  (DrumKit.crash, DrumTechnique.standard, 'Crash'),
  (DrumKit.hiHat, DrumTechnique.standard, 'Hi-Hat'),
  (DrumKit.hiHat, DrumTechnique.halfOpen, 'Half-open'),
  (DrumKit.openHiHat, DrumTechnique.standard, 'Open'),
  (DrumKit.snare, DrumTechnique.rimshot, 'Rimshot'),
  (DrumKit.rideBell, DrumTechnique.standard, 'Ride Bell'),
];
DrumPattern example() => DrumPattern(
  id: 'drum-head-reference',
  name: 'Drum heads',
  tempo: 100,
  createdAt: DateTime.utc(2026),
  modifiedAt: DateTime.utc(2026),
  measures: [
    Measure(
      id: 'bar',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (var i = 0; i < heads.length; i++)
          DrumNote(
            id: 'head-$i',
            instrumentId: heads[i].$1.id,
            tick: i * 480,
            durationTicks: 480,
            technique: heads[i].$2,
          ),
      ],
    ),
  ],
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final name in ['Bravura', 'Inter']) {
      await (FontLoader(name)..addFont(
            rootBundle.load(
              name == 'Bravura'
                  ? 'assets/fonts/Bravura.otf'
                  : 'assets/fonts/InterVariable.ttf',
            ),
          ))
          .load();
    }
  });
  test('reference symbols preserve Open and match rimshot to Ride Bell', () {
    expect(
      StaffGlyphs.headCode(DrumKit.china, 480, DrumTechnique.standard),
      0xE0F8,
    );
    expect(
      StaffGlyphs.headCode(DrumKit.splash, 480, DrumTechnique.standard),
      0xE0F9,
    );
    expect(
      StaffGlyphs.headCode(DrumKit.crash, 480, DrumTechnique.standard),
      0xE0F8,
    );
    expect(
      StaffGlyphs.headCode(DrumKit.hiHat, 480, DrumTechnique.halfOpen),
      0xE0F7,
    );
    expect(
      StaffGlyphs.headCode(DrumKit.openHiHat, 480, DrumTechnique.standard),
      0xE0B3,
    );
    for (final duration in [240, 480, 960, 1920]) {
      expect(
        StaffGlyphs.headCode(DrumKit.snare, duration, DrumTechnique.rimshot),
        StaffGlyphs.headCode(
          DrumKit.rideBell,
          duration,
          DrumTechnique.standard,
        ),
      );
    }
    expect(StaffRhythm.position('hi-hat'), -1);
    expect(StaffRhythm.position('pedal-hi-hat'), 9);
    expect(
      StaffGlyphs.stemAttachmentX(DrumKit.splash, DrumTechnique.standard, 480),
      7.7,
    );
    expect(
      StaffGlyphs.stemAttachmentX(DrumKit.hiHat, DrumTechnique.halfOpen, 480),
      5,
    );
    expect(
      StaffGlyphs.stemAttachmentOffset(
        DrumKit.snare,
        DrumTechnique.rimshot,
        stemsUp: true,
      ),
      0,
    );
  });
  test(
    'new heads have PDF paths and remain selectable on every grid and voicing',
    () async {
      final p = example(), encoded = PatternCodec.encode(example());
      final paths = jsonDecode(
        await rootBundle.loadString('assets/fonts/score_glyph_paths.json'),
      );
      for (final code in ['e0f7', 'e0f8', 'e0f9']) {
        expect(paths['bravura']['glyphs'][code]['path'], isNotEmpty);
      }
      for (final mode in StaffVoicing.values) {
        final svg = await buildScoreSvg(pattern: p, voicing: mode);
        final reference = await render.raster(p, mode);
        final pixels = (await reference.toByteData())!.buffer.asUint8List();
        reference.dispose();
        final painter = StaffPainter(
          pattern: p,
          palette: StudioPalette.dark,
          voicing: mode,
        );
        for (var i = 0; i < heads.length; i++) {
          expect(
            painter.noteAt(
              Offset(
                painter.xForTimelineTick(i * 480),
                (StaffPainter.staffLinesTop +
                        StaffRhythm.position(heads[i].$1.id) * 5) *
                    StaffPainter.scale,
              ),
            ),
            NoteSelection(measureId: 'bar', noteId: 'head-$i'),
          );
        }
        for (final grid in GridSubdivision.values) {
          final changed = p.copyWith(grid: grid);
          expect(await buildScoreSvg(pattern: changed, voicing: mode), svg);
          final image = await render.raster(changed, mode);
          expect((await image.toByteData())!.buffer.asUint8List(), pixels);
          image.dispose();
        }
      }
      expect(PatternCodec.encode(p), encoded);
    },
  );
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('write review score and PDF', () async {
      final dir = Directory('build/drum-head-review')
        ..createSync(recursive: true);
      final p = example();
      File('${dir.path}/heads.ost').writeAsStringSync(PatternCodec.encode(p));
      File('${dir.path}/heads.pdf').writeAsBytesSync(
        await buildScorePdf(pattern: p, voicing: StaffVoicing.linear),
      );
      final score = await render.raster(p, StaffVoicing.linear);
      File('${dir.path}/score.png').writeAsBytesSync(
        (await score.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List(),
      );
      score.dispose();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xff111111), BlendMode.src);
      for (var i = 0; i < heads.length; i++) {
        final x = 65.0 + i * 125;
        for (var line = 0; line < 5; line++) {
          canvas.drawLine(
            Offset(x - 50, 100.0 + line * 10),
            Offset(x + 50, 100.0 + line * 10),
            Paint()
              ..color = const Color(0xff555555)
              ..strokeWidth = .7,
          );
        }
        StaffGlyphs.head(
          canvas,
          Offset(x, 100.0 + StaffRhythm.position(heads[i].$1.id) * 5),
          heads[i].$1,
          480,
          NoteArticulation.normal,
          Colors.white,
          technique: heads[i].$2,
        );
        final label = TextPainter(
          text: TextSpan(
            text: heads[i].$3,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(canvas, Offset(x - label.width / 2, 22));
        label.dispose();
      }
      final picture = recorder.endRecording(),
          image = await picture.toImage(1000, 175);
      File('${dir.path}/key.png').writeAsBytesSync(
        (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List(),
      );
      image.dispose();
      picture.dispose();
    });
  }
}
