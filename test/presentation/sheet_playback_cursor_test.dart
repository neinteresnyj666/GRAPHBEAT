import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/layout/sheet_page_layout.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/widgets/notation_sheet_view.dart';
import 'package:ostinato/features/playback/presentation/playback_controller.dart';

class _Transport extends PlaybackController {
  @override
  PlaybackState build() => const PlaybackState();
  void setPlaying(bool playing) =>
      state = PlaybackState(playing: playing, tick: 480);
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
        transport.setPlaying(false);
        await tester.pumpAndSettle();
        expect(painters().any((p) => p.insertionCursorTick == 480), isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
