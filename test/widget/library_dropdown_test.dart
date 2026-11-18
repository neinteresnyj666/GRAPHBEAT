import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/core/widgets/attached_popup_menu.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/projects/presentation/project_actions.dart';

void main() {
  testWidgets('attached menu matches its button and opens below it', (
    tester,
  ) async {
    String? value;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Center(
            child: AttachedPopupMenuButton<String>(
              onSelected: (v) => value = v,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'one', child: Text('One')),
                const PopupMenuItem(value: 'two', child: Text('Two')),
              ],
              child: const SizedBox(
                key: ValueKey('button'),
                width: 160,
                height: 32,
                child: Text('Choose'),
              ),
            ),
          ),
        ),
      ),
    );
    final button = tester.getRect(find.byKey(const ValueKey('button')));
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byType(MenuItemButton).first);
    expect(menu.top, greaterThanOrEqualTo(button.bottom));
    expect(menu.left, closeTo(button.left, 1));
    expect(menu.width, closeTo(button.width, 1));
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(value, 'two');
    expect(find.text('One'), findsNothing);
  });
  for (final surface in [const Size(1100, 900), const Size(390, 568)]) {
    testWidgets(
      'library deletion confirms and leaves an unsaved editor at $surface',
      (tester) async {
        await tester.binding.setSurfaceSize(surface);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final db = ProjectDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final p = createInitialPattern();
        final revision = await db.saveRevision(p, null);
        final container = ProviderContainer.test(
          overrides: [projectDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        container.read(editorControllerProvider.notifier).openPattern(p);
        container.read(savedPatternProvider.notifier).mark(p, revision);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const Scaffold(body: ProjectActions()),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Projects and export'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open library'));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();
        expect(find.text('Project library'), findsOneWidget);
        await tester.ensureVisible(find.byTooltip('Delete saved project'));
        await tester.tap(find.byTooltip('Delete saved project'));
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => db.listProjects()), hasLength(1));
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip('Delete saved project'));
        await tester.tap(find.byTooltip('Delete saved project'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete project'));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => db.listProjects()), isEmpty);
        expect(container.read(savedPatternProvider), isNull);
        expect(container.read(savedPatternProvider.notifier).revision, isNull);
        expect(container.read(editorControllerProvider).pattern.id, p.id);
        expect(find.text('No saved projects yet.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
