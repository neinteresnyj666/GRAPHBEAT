import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/presentation/video_export.dart';

void main() {
  for (final size in [const Size(1280, 720), const Size(390, 568)]) {
    testWidgets('video settings fit $size and retain the selection snapshot', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final pattern = createInitialPattern();
      final state = EditorState.initial(pattern: pattern).copyWith(
        loopRange: const TimelineRangeSelection(startTick: 960, endTick: 2880),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => VideoExportDialog(state: state),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Selected loop range'), findsOneWidget);
      expect(find.textContaining('60 fps'), findsWidgets);
      await tester.ensureVisible(find.text('720p'));
      await tester.tap(find.text('720p'));
      await tester.pumpAndSettle();
      expect(find.text('1440p'), findsOneWidget);
      await tester.tap(find.text('4K · 2160p'));
      await tester.pumpAndSettle();
      expect(find.text('4K · 2160p'), findsOneWidget);
      await tester.ensureVisible(find.text('White on black'));
      await tester.tap(find.text('White on black'));
      await tester.ensureVisible(find.byTooltip('More repetitions'));
      await tester.tap(find.byTooltip('More repetitions'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('video-repetitions')))
            .data,
        '2',
      );
      expect(state.pattern, same(pattern));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(VideoExportDialog), findsNothing);
    });
  }
}
