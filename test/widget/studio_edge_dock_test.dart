import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/home/presentation/home_dashboard.dart';
import 'package:ostinato/features/projects/presentation/project_tabs.dart';
import 'package:ostinato/features/projects/presentation/project_tab_scope.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/studio_navigation.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/app/widgets/studio_edge_dock.dart';
import 'package:ostinato/core/widgets/app_context_menu.dart';
import 'package:ostinato/features/editor/presentation/screens/editor_screen.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_controller.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_screen.dart';
import 'package:ostinato/features/practice/presentation/practice_screen.dart';
import 'package:ostinato/features/rudiments/presentation/rudiments_screen.dart';

import 'home_dashboard_test.dart' as fixture;

final _panel = find.byKey(const ValueKey('studio-dock-panel'));
Finder _button(StudioSurface surface) =>
    find.byKey(ValueKey('studio-dock-${surface.name}'));
double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.ancestor(of: _panel, matching: find.byType(FadeTransition)).first,
    )
    .opacity
    .value;

Future<void> _dock(WidgetTester tester, StudioSurface surface) async {
  final edgeFinder = find.byKey(const ValueKey('studio-dock-edge'));
  if (edgeFinder.evaluate().isEmpty) {
    if (find.byType(EditorScreen).evaluate().isNotEmpty &&
        [
          StudioSurface.metronome,
          StudioSurface.rhythmTrainer,
          StudioSurface.practice,
        ].contains(surface)) {
      ProjectTabsScope.maybeOf(tester.element(find.byType(EditorScreen)))!
          .openStudioTool!(switch (surface) {
        StudioSurface.metronome => StudioTool.metronome,
        StudioSurface.rhythmTrainer => StudioTool.rhythmTrainer,
        _ => StudioTool.practice,
      });
    } else {
      final root = ProviderScope.containerOf(
        tester.element(find.byType(ProjectTabsHost)),
      );
      root.read(studioNavigationProvider.notifier).home();
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(switch (surface) {
          StudioSurface.editor => 'Editor',
          StudioSurface.rudiments => 'Rudiments',
          StudioSurface.practice => 'Practice Mode',
          StudioSurface.metronome => 'Metronome',
          StudioSurface.rhythmTrainer => 'Rhythm Trainer',
          _ => 'Home',
        }),
      );
    }
    await tester.pumpAndSettle();
    return;
  }
  final edge = tester.getRect(edgeFinder);
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(200, 100));
  await mouse.moveTo(edge.center);
  await tester.pump();
  await tester.pumpAndSettle();
  await tester.tap(_button(surface));
  await mouse.moveTo(const Offset(200, 100));
  await mouse.removePointer();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('top toolbar opens the dock only near its center', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: StudioEdgeDock(
            current: StudioSurface.editor,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 60));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
    await mouse.moveTo(const Offset(400, 60));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
    await mouse.moveTo(const Offset(400, 150));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
    await mouse.removePointer();
  });

  testWidgets('right exit stays open; returning left, above or below closes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: StudioEdgeDock(
            current: StudioSurface.metronome,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 100));
    for (final destination in [
      const Offset(500, 300),
      const Offset(780, 40),
      const Offset(780, 560),
    ]) {
      await mouse.moveTo(const Offset(799, 300));
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(_button(StudioSurface.metronome)));
      await mouse.moveTo(const Offset(820, 300));
      await tester.pump(const Duration(seconds: 1));
      expect(
        _opacity(tester),
        1,
        reason: 'Right exit must not schedule hiding',
      );
      await mouse.moveTo(const Offset(850, 300));
      await tester.pump(const Duration(seconds: 1));
      expect(_opacity(tester), 1);
      await mouse.moveTo(destination);
      await tester.pump(const Duration(milliseconds: 390));
      expect(_opacity(tester), 1);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(_opacity(tester), 0);
    }
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'immediate reveal, left tooltip, delayed close and modal/menu blocking',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Stack(
                fit: StackFit.expand,
                children: [
                  Column(
                    children: [
                      TextButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              const AlertDialog(content: Text('Modal')),
                        ),
                        child: const Text('Dialog'),
                      ),
                      TextButton(
                        onPressed: () => showAppContextMenu(
                          context: context,
                          globalPosition: const Offset(200, 100),
                          closeOnPointerExit: false,
                          items: const [
                            AppMenuItem(value: 1, label: 'Menu item'),
                          ],
                        ),
                        child: const Text('Menu'),
                      ),
                    ],
                  ),
                  StudioEdgeDock(
                    current: StudioSurface.metronome,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(100, 100));
      await mouse.moveTo(const Offset(799, 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_opacity(tester), inExclusiveRange(0, 1));
      await mouse.moveTo(const Offset(500, 300));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(_opacity(tester), 0);
      await mouse.moveTo(const Offset(799, 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_opacity(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(_button(StudioSurface.metronome)));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Metronome')).right,
        lessThan(tester.getRect(_button(StudioSurface.metronome)).left),
      );
      await mouse.moveTo(const Offset(500, 300));
      await tester.pump(const Duration(milliseconds: 390));
      expect(_opacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(_opacity(tester), 0);
      await tester.tap(find.text('Dialog'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('studio-dock-edge')), findsNothing);
      await tester.tapAt(const Offset(600, 80));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('studio-dock-edge')), findsNothing);
      await tester.tap(find.text('Menu item'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('studio-dock-edge')), findsOneWidget);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'direct switches retain workspaces, stop audio and restore keyboard focus',
    (tester) async {
      final root = await fixture.home(tester);
      expect(find.byType(HomeDashboard), findsOneWidget);
      expect(find.byType(StudioEdgeDock), findsNothing);
      await _dock(tester, StudioSurface.editor);
      final editor = tester.state(find.byType(EditorScreen));
      expect(find.byType(StudioEdgeDock), findsOneWidget);
      await _dock(tester, StudioSurface.practice);
      final practice = tester.state(find.byType(PracticeScreen));
      await _dock(tester, StudioSurface.rudiments);
      await tester.tap(find.text('Single Stroke Roll'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Left lead'));
      await tester.pumpAndSettle();
      final rudiments = tester.state(find.byType(RudimentsScreen));
      expect(find.byType(StudioEdgeDock), findsOneWidget);
      await _dock(tester, StudioSurface.metronome);
      final metronome = tester.state(find.byType(StandaloneMetronomeScreen));
      final controller = root.read(standaloneMetronomeProvider.notifier);
      controller.setTempo(123);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        root.read(standaloneMetronomeProvider).error,
        contains('Web Audio requires a browser'),
      );
      expect(
        tester
            .widget<Focus>(find.byKey(const ValueKey('metronome-keyboard')))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      controller.stepBeat(1);
      await _dock(tester, StudioSurface.rhythmTrainer);
      expect(root.read(standaloneMetronomeProvider).playing, isFalse);
      expect(root.read(standaloneMetronomeProvider).tick, 0);
      await _dock(tester, StudioSurface.metronome);
      expect(
        tester.state(find.byType(StandaloneMetronomeScreen)),
        same(metronome),
      );
      expect(root.read(standaloneMetronomeProvider).tempo, 123);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        root.read(standaloneMetronomeProvider).error,
        contains('Web Audio requires a browser'),
      );
      expect(
        tester
            .widget<Focus>(find.byKey(const ValueKey('metronome-keyboard')))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      controller.stepBeat(1);
      await _dock(tester, StudioSurface.rudiments);
      expect(root.read(standaloneMetronomeProvider).playing, isFalse);
      expect(root.read(standaloneMetronomeProvider).tick, 0);
      expect(tester.state(find.byType(RudimentsScreen)), same(rudiments));
      expect(find.text('Single Stroke Roll'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Left lead'))
            .selected,
        isTrue,
      );
      await _dock(tester, StudioSurface.practice);
      expect(tester.state(find.byType(PracticeScreen)), same(practice));
      await _dock(tester, StudioSurface.editor);
      expect(tester.state(find.byType(EditorScreen)), same(editor));
      await _dock(tester, StudioSurface.practice);
      await tester.tap(find.text('Back to editor'));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(EditorScreen)), same(editor));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Practice without material opens the library; reduced motion and compact dock fit',
    (tester) async {
      await fixture.home(tester);
      await _dock(tester, StudioSurface.practice);
      expect(find.text('Project library'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(EditorScreen), findsNothing);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 240),
              disableAnimations: true,
            ),
            child: SizedBox(
              width: 320,
              height: 240,
              child: StudioEdgeDock(
                current: StudioSurface.metronome,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(100, 100));
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('studio-dock-edge'))),
      );
      await tester.pump();
      expect(_opacity(tester), 1);
      expect(tester.getSize(_panel).height, lessThanOrEqualTo(224));
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
