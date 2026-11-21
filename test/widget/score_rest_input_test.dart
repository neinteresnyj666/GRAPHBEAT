import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/score_view.dart';

import '../domain/entered_rests_test.dart' show restFixture, entered;

void main() {
  testWidgets(
    'duration and Rest controls return W input to the retained score position',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final controller = box.read(editorControllerProvider.notifier);
      controller.openPattern(restFixture());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: ScoreView(
                      focusedMeasureId: 'rest-bar',
                      onMeasureTimeRequest: (_, _) {},
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => controller.setPlacementDuration(960),
                        child: const Text('Quarter input'),
                      ),
                      TextButton(
                        onPressed: () => controller.setPlacementDuration(240),
                        child: const Text('Sixteenth input'),
                      ),
                      TextButton(
                        onPressed: controller.toggleRest,
                        child: const Text('Rest input'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter painter() =>
          tester.widget<CustomPaint>(paint).painter! as StaffPainter;
      final canvas = tester.renderObject<RenderBox>(paint);
      final point = canvas.localToGlobal(
        Offset(
          painter().xForTimelineTick(240),
          (painter().staffTop - 20) * StaffPainter.scale,
        ),
      );
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rest input'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quarter input'));
      await tester.pumpAndSettle();
      // 240 was the old cursor value. The quarter preview must snap to 0 just
      // as insertion does, instead of displaying a different destination.
      expect(painter().notePreview!.tick, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .single
            .durationTicks,
        960,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sixteenth input'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .map((r) => (r.tick, r.durationTicks)),
        [(0, 960), (960, 240)],
      );
      expect(
        entered(
          box.read(editorControllerProvider).selectedMeasure,
          StaffVoicing.handsFeet,
        ).map((t) => t.duration),
        [960, 240],
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
  testWidgets(
    'R previews, W enters visible sixteenths, V does nothing, Q removes',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      box.read(editorControllerProvider.notifier).openPattern(restFixture());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScoreView(
                focusedMeasureId: 'rest-bar',
                onMeasureTimeRequest: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter painter() =>
          tester.widget<CustomPaint>(paint).painter! as StaffPainter;
      final canvas = tester.renderObject<RenderBox>(paint);
      final point = canvas.localToGlobal(
        Offset(
          painter().xForTimelineTick(0),
          (painter().staffTop - 5) * StaffPainter.scale,
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: point);
      addTearDown(mouse.removePointer);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await mouse.moveTo(point + const Offset(1, 0));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).placementIsRest, isTrue);
      expect(painter().notePreview?.isRest, isTrue);
      final restInstrument = painter().notePreview!.instrument.id;
      final restY = painter().notePreview!.center.dy;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(painter().notePreview!.instrument.id, restInstrument);
      expect(painter().notePreview!.center.dy, restY);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).selectedMeasure.rests, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .single
            .durationTicks,
        240,
      );
      expect(
        entered(
          painter().pattern.measures.single,
          StaffVoicing.handsFeet,
        ).single.duration,
        240,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();
      expect(
        box
            .read(editorControllerProvider)
            .selectedMeasure
            .rests
            .map((r) => (r.tick, r.durationTicks)),
        [(0, 240), (240, 240)],
      );
      expect(
        entered(
          painter().pattern.measures.single,
          StaffVoicing.handsFeet,
        ).map((t) => t.duration),
        [240, 240],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.pumpAndSettle();
      expect(
        box.read(editorControllerProvider).selectedMeasure.rests.length,
        1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(box.read(editorControllerProvider).placementIsRest, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
