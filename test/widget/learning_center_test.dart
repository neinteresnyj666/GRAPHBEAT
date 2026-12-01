import 'package:ostinato/features/playback/presentation/standalone_metronome_screen.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_controller.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/core/utilities/studio_commands.dart';
import 'package:ostinato/features/learning/data/learning_progress.dart';
import 'package:ostinato/features/learning/domain/learning_catalog.dart';
import 'package:ostinato/features/learning/presentation/learning_center.dart';
import 'package:ostinato/features/learning/presentation/learning_lab.dart';
import 'package:ostinato/features/learning/presentation/learning_targets.dart';
import 'package:ostinato/features/editor/presentation/screens/editor_screen.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/projects/presentation/project_actions.dart';

import 'home_dashboard_test.dart' as home;

class MemoryLearningStorage extends LearningStorage {
  String? value;
  @override
  String? read() => value;
  @override
  void write(String value) => this.value = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('tool lesson isolates tempo and counts real settings changes', (
    tester,
  ) async {
    final root = await home.home(tester);
    await tester.runAsync(() => root.read(learningCatalogProvider.future));
    root.read(learningProgressProvider.notifier).reset();
    root.read(standaloneMetronomeProvider.notifier).setTempo(151);
    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ваш метроном'));
    await tester.tap(find.text('Ваш метроном'));
    await tester.pumpAndSettle();
    final finder = find.byType(StandaloneMetronomeScreen).hitTestable();
    final demo = ProviderScope.containerOf(tester.element(finder));
    expect(demo.read(standaloneMetronomeProvider).tempo, 120);
    final controller = demo.read(standaloneMetronomeProvider.notifier);
    controller.setTempo(105);
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('lesson-next'));
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    controller.setTimeSignature(TimeSignature.sixEight);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(find.byTooltip('Выйти из урока'));
    await tester.pumpAndSettle();
    expect(root.read(standaloneMetronomeProvider).tempo, 151);
    expect(
      root.read(standaloneMetronomeProvider).timeSignature,
      TimeSignature.fourFour,
    );
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact lesson keeps controls reachable without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = await home.home(tester, size: const Size(390, 568));
    await tester.runAsync(() => root.read(learningCatalogProvider.future));
    root.read(learningProgressProvider.notifier).reset();
    await tester.tap(find.byTooltip('Home navigation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Первый грув'));
    await tester.pumpAndSettle();
    expect(find.byType(LearningLab), findsOneWidget);
    expect(find.byTooltip('Выйти из урока').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Выйти из урока'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('catalog links, translations, step targets and command substitutions are valid', () async {
    final catalog = await LearningCatalog.load();
    expect(catalog.articles.length, 16);
    expect(catalog.lessons.length, greaterThanOrEqualTo(6));
    final ids = catalog.articles.map((a) => a.id).toSet();
    expect(ids.length, catalog.articles.length);
    for (final a in catalog.articles) {
      expect(a.body('en'), isNotEmpty);
      expect(a.body('ru'), isNotEmpty);
      expect(a.body('en'), isNot(contains('{{')));
      for (final id in a.related) {
        expect(ids, contains(id));
      }
    }
    for (final lesson in catalog.lessons) {
      expect(ids, contains(lesson.topic));
      expect(lesson.steps.map((s) => s.id).toSet().length, lesson.steps.length);
    }
    final loop = catalog.articles.firstWhere((a) => a.id == 'playback');
    expect(loop.searchScore('зациклить', 'ru'), greaterThan(0));
    expect(loop.searchScore('space', 'en'), greaterThan(0));
    expect(StudioCommands.label('save', apple: false), 'Ctrl+S');
    expect(StudioCommands.label('save', apple: true), '⌘S');
    expect(StudioCommands.binding('save').trigger, StudioCommands.keys['save']);
  });
  test('progress survives containers, corrupt data recovers, reset does not touch projects', () {
    final storage = MemoryLearningStorage();
    var root = ProviderContainer.test(
      overrides: [learningStorageProvider.overrideWithValue(storage)],
    );
    root.read(learningProgressProvider.notifier).update({
      'language': 'en',
      'lesson:first-groove': {'version': 1, 'step': 2},
    });
    root.dispose();
    root = ProviderContainer.test(
      overrides: [learningStorageProvider.overrideWithValue(storage)],
    );
    expect(
      root
          .read(learningProgressProvider.notifier)
          .lesson('first-groove')['step'],
      2,
    );
    root.read(learningProgressProvider.notifier).reset();
    expect(root.read(learningProgressProvider), isEmpty);
    root.dispose();
    storage.value = 'invalid';
    root = ProviderContainer.test(
      overrides: [learningStorageProvider.overrideWithValue(storage)],
    );
    expect(root.read(learningProgressProvider), isEmpty);
    root.dispose();
  });
  for (final size in [const Size(1280, 800), const Size(390, 568)]) {
    testWidgets('guide search and language fit $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final catalog = await tester.runAsync(() => LearningCatalog.load());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            learningStorageProvider.overrideWithValue(MemoryLearningStorage()),
            learningCatalogProvider.overrideWith((ref) => catalog!),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const LearningCenter(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Центр обучения'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('guide-search')),
        'зациклить',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Воспроизведение, темп, метроном и Count-in'),
        findsWidgets,
      );
      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      expect(find.text('Learning Center'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('guide-search')),
        'no-such-command-xyz',
      );
      await tester.pumpAndSettle();
      expect(find.text('0 results'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'lesson observes real grid edits, resumes and leaves original project untouched',
    (tester) async {
      final root = await home.home(tester, size: const Size(1280, 720));
      await tester.runAsync(() => root.read(learningCatalogProvider.future));
      root.read(learningProgressProvider.notifier).reset();
      await tester.tap(find.text('Editor'));
      await tester.pumpAndSettle();
      final original = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      final controller = original.read(editorControllerProvider.notifier);
      final mid = original.read(editorControllerProvider).selectedMeasureId;
      controller.addNote(measureId: mid, instrument: DrumKit.snare, tick: 1920);
      final before = original.read(editorControllerProvider).pattern;
      await tester.tap(find.byTooltip('Help and shortcuts'));
      await tester.pumpAndSettle();
      // Choose the start page then launch an isolated editor.
      await tester.tap(find.text('Быстрый ориентир').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LearningCenter>(find.byType(LearningCenter))
            .canStartLesson,
        isTrue,
      );
      await tester.tap(find.text('Первый грув'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byType(LearningLab), findsOneWidget);
      final next = find.byKey(const ValueKey('lesson-next'));
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
      final demoFinder = find.byType(EditorScreen).hitTestable();
      final demo = ProviderScope.containerOf(tester.element(demoFinder));
      expect(identical(demo, original), isFalse);
      expect(demo.read(editorControllerProvider).pattern.totalNotes, 0);
      final targetRegistry = LearningTargets.of(tester.element(demoFinder))!;
      final cell = targetRegistry.resolve('grid:kick:0')!;
      expect(cell.center.dy, lessThan(630));
      await tester.tapAt(cell.center);
      await tester.pumpAndSettle();
      expect(
        demo
            .read(editorControllerProvider)
            .pattern
            .measures
            .first
            .notes
            .any((n) => n.instrumentId == 'kick' && n.tick == 0),
        isTrue,
      );
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Добавьте малый барабан'), findsOneWidget);
      expect(demo.read(editorControllerProvider).pattern.id, isNot(before.id));
      expect(
        await tester.runAsync(
          () => root.read(projectRepositoryProvider).listProjects(),
        ),
        isEmpty,
      );
      await tester.runAsync(
        () async => tester.tap(find.byTooltip('Save project').hitTestable()),
      );
      await tester.pumpAndSettle();
      final saved = await tester.runAsync(
        () => root.read(projectRepositoryProvider).listProjects(),
      );
      expect(saved!.map((p) => p.id), [
        demo.read(editorControllerProvider).pattern.id,
      ]);

      await tester.tap(find.byTooltip('Выйти из урока'));
      await tester.pumpAndSettle();
      expect(
        identical(original.read(editorControllerProvider).pattern, before),
        isTrue,
      );
      expect(original.read(savedPatternProvider), isNull);
      expect(
        root
            .read(learningProgressProvider.notifier)
            .lesson('first-groove')['step'],
        1,
      );
      await tester.tap(find.byTooltip('Help and shortcuts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Быстрый ориентир').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LearningCenter>(find.byType(LearningCenter))
            .canStartLesson,
        isTrue,
      );
      await tester.tap(find.text('Первый грув'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Добавьте малый барабан'), findsOneWidget);
      final resumed = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen).hitTestable()),
      );
      expect(resumed.read(editorControllerProvider).pattern.totalNotes, 1);
      await tester.tap(find.byTooltip('Выйти из урока'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    },
  );
}
