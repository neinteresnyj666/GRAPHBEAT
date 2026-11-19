import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/presentation/layout/viewport_zoom.dart';
import 'package:ostinato/features/editor/presentation/layout/notation_geometry.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/editor_workspace.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_canvas.dart';
import 'package:ostinato/features/editor/presentation/widgets/instrument_rail.dart';

void main() {
  test('minimum zoom fits both axes and stays fitted through viewport and row changes', () {
    final x = ViewportZoom(maxFactor: 4);
    final y = ViewportZoom(maxFactor: 2.1);
    for (final (width, height, rows, ticks) in [
      (900.0, 450.0, 14, 3840),
      (420.0, 310.0, 24, 6720),
      (1200.0, 600.0, 3, 1920),
      (600.0, 350.0, 18, 15360),
    ]) {
      final fitX =
          width * 960 / (NotationMetrics.quarterWidthAtFullZoom * ticks);
      final fitY =
          (height - NotationMetrics.beatLabelHeight) /
          (rows * NotationMetrics.rowHeight);
      final baseX = math.max(1.0, fitX);
      final baseY = math.max(1.0, fitY);
      x.resolve(fitScale: fitX, baseScale: baseX);
      y.resolve(fitScale: fitY, baseScale: baseY);
      for (var i = 0; i < 100; i++) {
        x.factor = x.next(.8);
        y.factor = y.next(.8);
      }
      expect(
        x.resolve(fitScale: fitX, baseScale: baseX) *
            NotationMetrics.quarterWidthAtFullZoom *
            ticks /
            960,
        closeTo(width, 1e-8),
      );
      expect(
        y.resolve(fitScale: fitY, baseScale: baseY) *
                rows *
                NotationMetrics.rowHeight +
            NotationMetrics.beatLabelHeight,
        closeTo(height, 1e-8),
      );
      // Zooming in remains available; returning to minimum cannot undershoot.
      final minX = x.factor;
      x.factor = x.next(1.2);
      expect(x.factor, greaterThan(minX));
      x.factor = x.next(.01);
      expect(x.factor, minX);
    }
  });

  test('fitted boundary follows a reflow immediately and can be reset', () {
    final zoom = ViewportZoom(maxFactor: 4);
    zoom.resolve(fitScale: .5, baseScale: 1);
    zoom.factor = zoom.next(.001);
    expect(zoom.resolve(fitScale: .8, baseScale: 1), .8);
    expect(zoom.resolve(fitScale: .2, baseScale: 1), .2);
    zoom.reset();
    expect(zoom.factor, 1);
    expect(zoom.resolve(fitScale: .2, baseScale: 1), 1);
  });

  testWidgets(
    'workspace and instrument rail fill the same height through resize and family expansion',
    (tester) async {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 700));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final state = ref
                      .watch(editorControllerProvider)
                      .copyWith(zoomPercent: 1);
                  return EditorWorkspace(
                    state: state,
                    focusedMeasureId: state.selectedMeasureId,
                    onMeasureTap: (_) {},
                    onCellTap: (_) {},
                    onCellContext: (_, _) {},
                  );
                },
              ),
            ),
          ),
        ),
      );
      void checkFit() {
        final canvas = tester.widget<NotationCanvas>(
          find.byType(NotationCanvas),
        );
        final size = tester.getSize(find.byType(NotationCanvas));
        final rail = tester.widget<InstrumentRail>(find.byType(InstrumentRail));
        expect(canvas.geometry.contentWidth, closeTo(size.width, .01));
        expect(canvas.geometry.contentHeight, closeTo(size.height, .01));
        expect(rail.geometry, same(canvas.geometry));
        expect(rail.height, closeTo(canvas.geometry.contentHeight, .01));
      }

      await tester.pumpAndSettle();
      checkFit();
      container
          .read(editorControllerProvider.notifier)
          .toggleInstrumentFamily('hi-hat');
      await tester.pumpAndSettle();
      checkFit();
      await tester.binding.setSurfaceSize(const Size(850, 620));
      await tester.pumpAndSettle();
      checkFit();
      expect(tester.takeException(), isNull);
    },
  );
}
