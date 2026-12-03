import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/layout/sheet_page_layout.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_sheet_view.dart';
import 'package:ostinato/features/playback/presentation/playback_controller.dart';

class _Transport extends PlaybackController {
  @override
  PlaybackState build() => const PlaybackState();
  void setPlaying(bool playing, {double tick = 480}) =>
      state = PlaybackState(playing: playing, tick: tick);
}

void main() {
  for (final pages in [false, true]) {
    testWidgets(
      'Sheet static caret yields to playback and returns on stop (pages=$pages)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = ProviderContainer.test(
          overrides: [playbackProvider.overrideWith(_Transport.new)],
        );
        addTearDown(container.dispose);
        final editor = container.read(editorControllerProvider.notifier);
        editor.setGridInsertionCursor(
          measureId: 'measure-1',
          tick: 480,
          surface: CursorSurface.score,
        );
        final initial = container.read(editorControllerProvider);
        expect(initial.voicing, StaffVoicing.linear);
        final pattern = initial.pattern.copyWith(
          measures: [
            ...initial.pattern.measures,
            for (var index = 0; index < 70; index++)
              Measure(
                id: 'follow-$index',
                timeSignature: initial.pattern.measures.first.timeSignature,
              ),
          ],
        );
        editor.openPattern(pattern);
        editor.setGridInsertionCursor(
          measureId: 'measure-1',
          tick: 480,
          surface: CursorSurface.score,
        );
        final state = container.read(editorControllerProvider);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: NotationSheetView(
                  pageSettings: SheetPageSettings(),
                  paginated: pages,
                  pattern: state.pattern,
                  zoom: 1,
                  selectedMeasureId: state.selectedMeasureId,
                  onMeasureSelected: (
                    id, {
                    extend = false,
                    toggle = false,
                    preserveRange = false,
                  }) {},
                  onClearSelection: () {},
                  onEditMeasure: (_) {},
                  onMeasureContext: (_, _) {},
                  onZoomStep: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        List<StaffPainter> painters() => tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<StaffPainter>()
            .toList();
        expect(painters().any((p) => p.insertionCursorTick == 480), isTrue);
        final transport =
            container.read(playbackProvider.notifier) as _Transport;
        transport.setPlaying(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));
        expect(painters().every((p) => p.insertionCursorTick == null), isTrue);
        expect(
          container.read(editorControllerProvider).insertionCursorTick,
          480,
        );
        final scroll = tester
            .widget<ListView>(find.byType(ListView).first)
            .controller!;
        expect(scroll.offset, 0);
        transport.setPlaying(true, tick: pattern.totalTicks - 240.0);
        await tester.pump(const Duration(milliseconds: 32));
        await tester.pump(const Duration(milliseconds: 210));
        expect(
          scroll.offset,
          greaterThan(scroll.position.viewportDimension / 2),
        );
        expect(
          container.read(editorControllerProvider).selectedMeasureId,
          'measure-1',
        );
        transport.setPlaying(true);
        await tester.pump(const Duration(milliseconds: 32));
        await tester.pump(const Duration(milliseconds: 210));
        expect(scroll.offset, lessThan(1));
        transport.setPlaying(false);
        await tester.pumpAndSettle();
        expect(painters().any((p) => p.insertionCursorTick == 480), isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
