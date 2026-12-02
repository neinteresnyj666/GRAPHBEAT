import 'package:flutter/material.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/triplet_feel.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/services/rhythmic_performance.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

import '../domain/rhythm_tools_test.dart' show straight, select;
import 'editor_screen_test.dart' show pumpApp;

void main() {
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
  testWidgets(
    'dock drag is reversible, roll stays in articulation, and triplet button converts selected notes',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(straight);
      select(c, ['n0', 'n1']);
      await tester.pumpAndSettle();
      final rollY = tester.getCenter(find.byTooltip('Drum roll')).dy;
      expect(
        rollY,
        greaterThan(tester.getCenter(find.text('ARTICULATION & GRACE')).dy),
      );
      expect(rollY, lessThan(tester.getCenter(find.text('STEM DIRECTION')).dy));
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Drag grace notes'));
        await tester.pumpAndSettle();
        final n = box.read(editorControllerProvider).selectedNote!;
        expect(n.graceGroup!.kind, GraceGroupKind.drag);
        expect(n.graceGroup!.hits, hasLength(2));
        expect(n.graceGroup!.pair!.reversed, i == 1);
      }
      await tester.tap(find.byTooltip('Drag grace notes'));
      await tester.pumpAndSettle();
      expect(
        box.read(editorControllerProvider).selectedMeasure.notes,
        hasLength(3),
      );
      expect(box.read(editorControllerProvider).selectedNotes, hasLength(2));
      await tester.tap(find.byTooltip('Make triplet'));
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .notes
            .map((n) => n.tick),
        unorderedEquals([0, 320, 960]),
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'tie button changes music, triplet button changes timing, feel dialog applies only on OK',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final box = await pumpApp(tester, sequencer: true);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(straight);
      select(c, ['n0', 'n1', 'n2']);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Make triplet'));
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .notes
            .map((n) => n.tick),
        [0, 320, 640],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedMeasure.notes, isEmpty);
      expect(
        box.read(editorControllerProvider).selectedMeasure.notation.tuplets,
        isEmpty,
      );
      c.openPattern(straight);
      select(c, ['n0', 'n1', 'n2']);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tie selected notes'));
      await tester.pumpAndSettle();
      expect(
        RhythmicPerformance(box.read(editorControllerProvider).pattern).ties,
        hasLength(2),
      );
      await tester.tap(find.byTooltip('Triplet Feel'));
      await tester.pumpAndSettle();
      if (const bool.fromEnvironment('NOTATION_REVIEW')) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find
                .ancestor(
                  of: find.text('TRIPLET FEEL'),
                  matching: find.byType(RepaintBoundary),
                )
                .first,
          );
          final image = await boundary.toImage();
          final dir = Directory('build/rhythm-tools-review')
            ..createSync(recursive: true);
          File('${dir.path}/menu.png').writeAsBytesSync(
            (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
                .asUint8List(),
          );
          image.dispose();
        });
      }
      for (final feel in TripletFeel.values) {
        expect(find.text(feel.label), findsOneWidget);
      }
      await tester.tap(find.text('Dotted 8th'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .notation
            .tripletFeel,
        isNull,
      );
      await tester.tap(find.byTooltip('Triplet Feel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scottish 16th'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .notation
            .tripletFeel,
        TripletFeel.scottish16th,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
