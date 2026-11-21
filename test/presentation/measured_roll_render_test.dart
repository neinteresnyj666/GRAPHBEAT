import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import '../domain/entered_rests_test.dart' show restFixture;
import 'notation_render_test.dart' show raster;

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
  test('stemless whole-note rolls export exactly the existing one/two/three stroke polygons', () async {
    for (var count = 1; count <= 3; count++) {
      final p = restFixture(
        notes: [
          DrumNote(
            id: 'n',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 3840,
            roll: RollSpec(slashes: count),
          ),
        ],
      );
      for (final mode in StaffVoicing.values) {
        final svg = await buildScoreSvg(pattern: p, voicing: mode);
        expect(RegExp('<polygon points=').allMatches(svg).length, count);
        final image = await raster(p, mode);
        if (const bool.fromEnvironment('ROLL_REVIEW')) {
          Directory('build/roll-review').createSync(recursive: true);
          File('build/roll-review/whole-$count-${mode.name}.png')
              .writeAsBytesSync(
                (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
                    .asUint8List(),
              );
        }
        image.dispose();
      }
    }
  });
}
