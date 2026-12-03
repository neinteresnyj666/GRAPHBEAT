import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/widgets/editor_structure_sidebar.dart';

DrumPattern structureExample() => DrumPattern(
  id: 'navigation',
  name: 'Structure navigation',
  tempo: 90,
  createdAt: DateTime.utc(2026),
  modifiedAt: DateTime.utc(2026),
  measures: [
    for (var i = 0; i < 20; i++)
      Measure(
        id: 'm$i',
        timeSignature: TimeSignature.fourFour,
        sectionName: i < 4
            ? 'Intro'
            : i < 12
            ? 'Verse'
            : 'Chorus',
        notes: [
          DrumNote(
            id: 'n$i',
            instrumentId: 'kick',
            tick: 0,
            durationTicks: 480,
          ),
        ],
      ),
  ],
);

void main() {
  late ProviderContainer container;
  late EditorController editor;
  setUp(() {
    container = ProviderContainer.test();
    editor = container.read(editorControllerProvider.notifier);
    editor.openPattern(structureExample());
  });
  tearDown(() => container.dispose());
  Future<void> mount(
    WidgetTester tester, {
    String initial = 'm5',
    double height = 410,
  }) async {
    var focused = initial;
    editor.selectMeasure(focused);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                height: height,
                child: StatefulBuilder(
                  builder: (context, setState) => EditorStructureSidebar(
                    focusedMeasureId: focused,
                    onNavigate: (id) {
                      editor.selectMeasure(id);
                      setState(() => focused = id);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'browsing preserves focused measure, selection navigates, next stops at section edge',
    (tester) async {
      await mount(tester);
      expect(find.text('06 / 20'), findsOneWidget);
      expect(find.text('05'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.tap(find.text('Chorus'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).selectedMeasureId, 'm5');
      expect(find.text('13'), findsOneWidget);
      expect(find.text('05'), findsNothing);
      await tester.tap(find.text('14'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).selectedMeasureId, 'm13');
      expect(find.text('14 / 20'), findsOneWidget);
      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).selectedMeasureId, 'm12');
      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).selectedMeasureId, 'm12');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('section drag moves real measures and undo restores them', (
    tester,
  ) async {
    await mount(tester);
    final before = container
        .read(editorControllerProvider)
        .pattern
        .measures
        .map((m) => m.id)
        .toList();
    await tester.drag(find.text('Intro'), const Offset(0, 92));
    await tester.pumpAndSettle();
    expect(
      container.read(editorControllerProvider).pattern.measures.first.id,
      'm4',
    );
    expect(container.read(editorControllerProvider).pattern.totalNotes, 20);
    editor.undo();
    await tester.pumpAndSettle();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .map((m) => m.id),
      before,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('section secondary click exposes shared structure commands', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('Verse'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Rename section'), findsOneWidget);
    expect(find.text('Remove section boundary'), findsOneWidget);
    expect(find.text('Delete section and measures'), findsOneWidget);
  });
  testWidgets(
    'measure context duplicates the clicked measure and supports undo',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('07'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Delete measure'), findsOneWidget);
      await tester.tap(find.text('Duplicate measure'));
      await tester.pumpAndSettle();
      final pattern = container.read(editorControllerProvider).pattern;
      expect(pattern.measureCount, 21);
      expect(pattern.measures[6].id, 'm6');
      expect(pattern.measures[7].sectionName, 'Verse');
      final source = pattern.measures[6].notes.single;
      final copy = pattern.measures[7].notes.single;
      expect(copy.id, isNot(source.id));
      expect(copy.instrumentId, source.instrumentId);
      expect(copy.musicalPosition, source.musicalPosition);
      expect(copy.musicalDuration, source.musicalDuration);
      expect(pattern.measures[8].id, 'm7');
      expect(
        container.read(editorControllerProvider).selectedMeasureId,
        pattern.measures[7].id,
      );
      editor.undo();
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).pattern.measureCount, 20);
    },
  );
  testWidgets(
    'measure deletion confirms only the target and preserves the edited measure',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('07'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete measure'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).pattern.measureCount, 20);
      await tester.tap(find.text('Delete measure'));
      await tester.pumpAndSettle();
      expect(container.read(editorControllerProvider).pattern.measureCount, 19);
      expect(
        container.read(editorControllerProvider).pattern.measureById('m6'),
        isNull,
      );
      expect(container.read(editorControllerProvider).selectedMeasureId, 'm5');
      editor.undo();
      await tester.pumpAndSettle();
      expect(
        container
            .read(editorControllerProvider)
            .pattern
            .measureById('m6')!
            .notes,
        hasLength(1),
      );
    },
  );
  testWidgets(
    'structure and measure menus survive pointer exit and Escape closes them',
    (tester) async {
      await mount(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text('Verse')));
      await tester.pump();
      await tester.tap(find.text('Verse'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await mouse.moveTo(const Offset(10, 10));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Rename section'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Rename section'), findsNothing);
      await tester.tap(find.text('MEASURE'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await mouse.moveTo(const Offset(20, 20));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byTooltip('Add measure after'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add measure after'), findsNothing);
      await mouse.removePointer();
    },
  );
  testWidgets('selected measure responds to mouse hover', (tester) async {
    await mount(tester);
    final label = find.text('06');
    Material material() => tester.widget<Material>(
      find.ancestor(of: label, matching: find.byType(Material)).first,
    );
    final before = material().color;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(0, 0));
    await mouse.moveTo(tester.getCenter(label));
    await tester.pumpAndSettle();
    expect(material().color, isNot(before));
    await mouse.removePointer();
  });
  testWidgets('sidebar handles short editor heights without overflow', (
    tester,
  ) async {
    await mount(tester, height: 240);
    expect(tester.takeException(), isNull);
  });
  test('remove boundary preserves musical material and undo', () {
    final before = container.read(editorControllerProvider).pattern;
    editor.removeSectionBoundary('m4');
    final merged = container.read(editorControllerProvider).pattern;
    expect(merged.sections.length, 2);
    expect(merged.measures.map((m) => m.id), before.measures.map((m) => m.id));
    for (var i = 0; i < 20; i++) {
      expect(
        identical(
          merged.measures[i].notes.first,
          before.measures[i].notes.first,
        ),
        isTrue,
      );
    }
    editor.undo();
    expect(container.read(editorControllerProvider).pattern.sections.length, 3);
  });
}
