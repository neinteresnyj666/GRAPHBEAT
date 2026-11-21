import 'package:ostinato/app/widgets/studio_brand.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/app/widgets/studio_mode_transition.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_screen.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_controller.dart';
import 'package:ostinato/features/practice/presentation/practice_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/app/studio_navigation.dart';
import 'package:ostinato/features/home/presentation/home_dashboard.dart';
import 'package:ostinato/features/home/data/recent_projects.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/projects/presentation/project_actions.dart';
import 'package:ostinato/features/editor/presentation/screens/editor_screen.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/rhythm_dictation/presentation/rhythm_dictation_controller.dart';
import 'package:ostinato/features/rhythm_dictation/presentation/rhythm_dictation_screen.dart';

Future<ProviderContainer> home(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = ProjectDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final root = ProviderContainer.test(
    overrides: [projectDatabaseProvider.overrideWithValue(db)],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(container: root, child: const OstinatoApp()),
  );
  await tester.pumpAndSettle();
  return root;
}

void main() {
  testWidgets('Home animates entry into Editor and tool routes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await home(tester);
    final originalHomeState = tester.state(
      find.byKey(const ValueKey('home-mode-surface')),
    );
    await tester.tap(find.text('Editor'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final editorSurface = find.byKey(const ValueKey('editor-mode-surface'));
    expect(
      tester.state(find.byKey(const ValueKey('home-mode-surface'))),
      same(originalHomeState),
    );
    final editorFade = find.descendant(
      of: editorSurface,
      matching: find.byType(FadeTransition),
    );
    expect(
      tester.widget<FadeTransition>(editorFade.first).opacity.value,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byType(StudioBrand),
            matching: find.byType(StudioLogoMark),
          )
          .hitTestable()
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metronome'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final toolTransition = find.ancestor(
      of: find.byType(StandaloneMetronomeScreen),
      matching: find.byType(StudioModeTransition),
    );
    expect(toolTransition, findsOneWidget);
    expect(
      tester.widget<StudioModeTransition>(toolTransition).animation.value,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byType(StudioBrand),
            matching: find.byType(StudioLogoMark),
          )
          .hitTestable()
          .last,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.widget<StudioModeTransition>(toolTransition).animation.value,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StandaloneMetronomeScreen), findsNothing);
    expect(find.byType(HomeDashboard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home starts first, new is empty, logo preserves editor state and tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = await home(tester);
      expect(find.byType(HomeDashboard), findsOneWidget);
      expect(find.byType(EditorScreen), findsNothing);
      for (final mode in [
        'Editor',
        'Metronome',
        'Rhythm Trainer',
        'Practice Mode',
      ]) {
        expect(find.text(mode), findsOneWidget);
      }
      expect(find.text('Recent Projects'), findsOneWidget);
      await tester.tap(find.text('Create New Project'));
      await tester.pumpAndSettle();
      final editor = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      expect(editor.read(editorControllerProvider).pattern.name, 'Untitled');
      expect(editor.read(editorControllerProvider).pattern.totalNotes, 0);
      final c = editor.read(editorControllerProvider.notifier);
      final id = editor.read(editorControllerProvider).selectedMeasureId;
      c.addNote(measureId: id, instrument: DrumKit.snare, tick: 0);
      await tester.pumpAndSettle();
      final before = editor.read(editorControllerProvider).pattern;
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      expect(root.read(studioNavigationProvider), StudioSurface.home);
      await tester.tap(find.text('Editor'));
      await tester.pumpAndSettle();
      final resumed = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      expect(identical(resumed, editor), isTrue);
      expect(
        identical(resumed.read(editorControllerProvider).pattern, before),
        isTrue,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Projects'));
      await tester.pumpAndSettle();
      expect(find.text('Project library'), findsOneWidget);
      expect(find.text('Import .ost'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Recent projects use last-opened history and activate the existing tab',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = await home(tester);
      final repo = root.read(projectRepositoryProvider);
      final first = createEmptyPattern('First saved groove'),
          second = createEmptyPattern('Second saved groove');
      await repo.save(first);
      await repo.save(second);
      root.read(recentProjectsProvider.notifier).opened(first.id);
      root.read(recentProjectsProvider.notifier).opened(second.id);
      root.invalidate(homeProjectsProvider);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Second saved groove')).dy,
        lessThan(tester.getTopLeft(find.text('First saved groove')).dy),
      );
      await tester.tap(find.text('First saved groove'));
      await tester.pumpAndSettle();
      final editor = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      expect(editor.read(editorControllerProvider).pattern.id, first.id);
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('First saved groove'));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      expect(
        identical(
          ProviderScope.containerOf(tester.element(find.byType(EditorScreen))),
          editor,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Settings calibration is shared with Rhythm Trainer and logo returns Home',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = await home(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Increase MIDI offset'));
      await tester.tap(find.byTooltip('Increase MIDI offset'));
      await tester.pumpAndSettle();
      expect(root.read(rhythmDictationProvider).midiInputCompensationMs, 5);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rhythm Trainer'));
      await tester.pumpAndSettle();
      expect(find.byType(RhythmDictationScreen), findsOneWidget);
      final toolScope = ProviderScope.containerOf(
        tester.element(find.byType(RhythmDictationScreen)),
      );
      expect(
        toolScope.read(rhythmDictationProvider).midiInputCompensationMs,
        5,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeDashboard), findsOneWidget);
      expect(find.byType(RhythmDictationScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Metronome shares settings and Practice picks material without creating phantom tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = await home(tester);
      root.read(standaloneMetronomeProvider.notifier).setVolume(.7);
      await tester.tap(find.text('Metronome'));
      await tester.pumpAndSettle();
      expect(find.byType(StandaloneMetronomeScreen), findsOneWidget);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(StandaloneMetronomeScreen)),
      );
      expect(scope.read(standaloneMetronomeProvider).volume, .7);
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      expect(root.read(standaloneMetronomeProvider).playing, isFalse);
      await tester.tap(find.text('Practice Mode'));
      await tester.pumpAndSettle();
      expect(find.text('Project library'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(EditorScreen), findsNothing);
      await tester.tap(find.text('Templates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Basic rock · 2 bars'));
      await tester.pumpAndSettle();
      final editor = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      final pattern = editor.read(editorControllerProvider).pattern;
      expect(pattern.totalNotes, greaterThan(0));
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Practice Mode'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PracticeScreen>(find.byType(PracticeScreen)).source.id,
        pattern.id,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(StudioBrand),
              matching: find.byType(StudioLogoMark),
            )
            .hitTestable()
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeDashboard), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Home and navigation fit a compact window', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await home(tester, size: const Size(390, 568));
    expect(find.text('CREATE. EDIT. PLAY.'), findsOneWidget);
    await tester.tap(find.byTooltip('Home navigation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Templates'));
    await tester.pumpAndSettle();
    expect(find.text('Project Templates'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  for (final size in [
    const Size(1280, 600),
    const Size(390, 568),
    const Size(844, 390),
    const Size(1920, 1080),
    const Size(2560, 1440),
  ]) {
    testWidgets(
      'Home fits without scrolling at $size and aligns desktop panels',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await home(tester, size: size);
        final homeFinder = find.byType(HomeDashboard);
        expect(
          find.descendant(of: homeFinder, matching: find.byType(Scrollable)),
          findsNothing,
        );
        for (final title in [
          'Editor',
          'Metronome',
          'Rhythm Trainer',
          'Practice Mode',
        ]) {
          expect(find.text(title).hitTestable(), findsOneWidget);
          final rect = tester.getRect(find.text(title));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
        final scaffold = tester.widget<Scaffold>(
          find
              .descendant(of: homeFinder, matching: find.byType(Scaffold))
              .first,
        );
        final palette = Theme.of(tester.element(homeFinder))
            .extension<StudioPalette>()!;
        expect(scaffold.backgroundColor, palette.background);
        if (size.width >= 700) {
          final sidebar = tester.getRect(
            find.byKey(const ValueKey('home-sidebar')),
          );
          expect(sidebar.left, closeTo(0, .01));
          expect(sidebar.top, closeTo(0, .01));
          expect(sidebar.bottom, closeTo(size.height, .01));
          final footer = tester.getRect(
            find.byKey(const ValueKey('home-footer')),
          );
          final scale =
              size.width /
              tester
                  .getSize(find.byKey(const ValueKey('home-fit-canvas')))
                  .width;
          expect(size.height - footer.bottom, closeTo(24 * scale, .01));
          final recent = tester.getRect(
            find.byKey(const ValueKey('home-recent-projects')),
          );
          final cards = tester.getRect(
            find.byKey(const ValueKey('home-mode-cards')),
          );
          expect(recent.bottom, closeTo(cards.bottom, .01));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
