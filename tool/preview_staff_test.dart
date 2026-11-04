import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';

void main() {
  testWidgets('render score comparison for visual inspection', (tester) async {
    for (final family in ['Inter', 'Bravura']) {
      final path = family == 'Inter'
          ? 'assets/fonts/InterVariable.ttf'
          : 'assets/fonts/Bravura.otf';
      await (FontLoader(family)..addFont(
            Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
          ))
          .load();
    }
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const width = 1700.0;
      const height = 1100.0;
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, width, height),
        Paint()..color = const Color(0xff151515),
      );
      void label(String value, double y) {
        final p = TextPainter(
          text: TextSpan(
            text: value,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        p.paint(canvas, Offset(24, y));
      }

      var y = 0.0;
      for (final mode in StaffVoicing.values) {
        label(mode.label, y + 16);
        final painter = StaffPainter(
          pattern: createInitialPattern(),
          palette: StudioPalette.dark,
          voicing: mode,
        );
        canvas.save();
        canvas.translate(12, y + 44);
        painter.paint(canvas, Size(painter.width, StaffPainter.height));
        canvas.restore();
        y += 300;
      }
      label('Whole / half / quarter / eighth / sixteenth / 32nd / 64th', 916);
      const values = [3840, 1920, 960, 480, 240, 120, 60];
      for (var i = 0; i < values.length; i++) {
        final x = 80 + i * 140.0;
        const yy = 1030.0;
        StaffGlyphs.head(
          canvas,
          Offset(x, yy),
          DrumKit.snare,
          values[i],
          NoteArticulation.normal,
          Colors.white,
        );
        if (i > 0) {
          canvas.drawLine(
            Offset(x + 5.4, yy),
            Offset(x + 5.4, yy - 40),
            Paint()
              ..color = Colors.white
              ..strokeWidth = 1.1,
          );
        }
        if (i > 2) {
          StaffGlyphs.flag(
            canvas,
            Offset(x + 5.4, yy - 40),
            i - 2,
            true,
            Colors.white,
          );
        }
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(width.toInt(), height.toInt());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('docs/screenshots/voicing-comparison.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
    });
  });
}
