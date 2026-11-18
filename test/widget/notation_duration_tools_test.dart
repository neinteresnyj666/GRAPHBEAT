import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/note_duration.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_glyphs.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_tools_dock.dart';

Future<List<int>> pixels(CustomPainter painter) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), const Size(24, 24));
  final picture = recorder.endRecording();
  final image = await picture.toImage(24, 24);
  final data = (await image.toByteData())!.buffer.asUint8List().toList();
  image.dispose();
  picture.dispose();
  return data;
}

class QuarterRest extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => StaffGlyphs.drawCentered(
    canvas,
    '\uE4E5',
    const Offset(12, 12),
    StudioPalette.dark.textPrimary,
    size: 30,
  );
  @override
  bool shouldRepaint(covariant QuarterRest oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Bravura')
      ..addFont(rootBundle.load('assets/fonts/Bravura.otf'));
    await loader.load();
  });
  testWidgets(
    'dot control replaces Auto and rest icon stays quarter for every duration',
    (tester) async {
      var ticks = 240;
      var rest = false;
      bool? resetScope;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return NotationToolsDock(
                  selectedCount: 1,
                  durationTicks: ticks,
                  stickingMode: false,
                  restSelected: rest,
                  rollEnabled: false,
                  onDuration: (value) => setState(() => ticks = value),
                  onToggleDot: () =>
                      setState(() => ticks = NoteDuration.toggleDot(ticks)),
                  canSetDuration: (_) => true,
                  onArticulation: (_) {},
                  onStrongAccent: () {},
                  onDynamic: (_) {},
                  onBeam: (_) {},
                  onGrace: (_) {},
                  onRoll: (_) {},
                  onToggleStickingMode: () {},
                  onStemDirection: (_) {},
                  onRest: () => setState(() => rest = !rest),
                  onResetDurations: (all) => resetScope = all,
                );
              },
            ),
          ),
        ),
      );
      expect(find.text('Auto'), findsNothing);
      final dotButton = find.byTooltip('Dotted duration');
      final dot = find.descendant(
        of: dotButton,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      );
      expect(tester.getSize(dot), const Size(5, 5));
      expect(tester.getCenter(dot), tester.getCenter(dotButton));
      await tester.tap(find.byTooltip('Dotted duration'));
      await tester.pumpAndSettle();
      expect(ticks, 360);
      await tester.tap(find.byTooltip('Eighth note'));
      await tester.pumpAndSettle();
      expect(ticks, 720);
      await tester.tap(find.byTooltip('Dotted duration'));
      await tester.pumpAndSettle();
      expect(ticks, 480);
      final reference = await tester.runAsync(() => pixels(QuarterRest()));
      for (final value in [...NoteDuration.bases, ...NoteDuration.dotted]) {
        update(() => ticks = value);
        await tester.pumpAndSettle();
        final paint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byTooltip('Rest'),
            matching: find.byType(CustomPaint),
          ),
        );
        final actual = await tester.runAsync(() => pixels(paint.painter!));
        expect(actual, reference, reason: 'duration=$value');
      }
      await tester.tap(find.byTooltip('Rest'));
      await tester.pumpAndSettle();
      expect(rest, isTrue);
      expect(ticks, NoteDuration.dotted.last);
      await tester.tap(
        find.byTooltip('Automatic grouping'),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatic durations: whole project'));
      await tester.pumpAndSettle();
      expect(resetScope, isTrue);
    },
  );
}
