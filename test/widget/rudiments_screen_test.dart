import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/rudiments/presentation/rudiments_screen.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/screens/editor_screen.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';

import 'home_dashboard_test.dart' show home;

void main() {
  testWidgets(
    'Home catalog opens a rudiment, mirrors hands and opens an independent editor copy',
    (tester) async {
      await home(tester, size: const Size(1440, 1000));
      await tester.tap(find.text('Rudiments'));
      await tester.pumpAndSettle();
      expect(find.byType(RudimentsScreen), findsOneWidget);
      expect(find.text('40 DRUM RUDIMENTS'), findsOneWidget);
      await tester.tap(find.text('Flam').first);
      await tester.pumpAndSettle();
      final notation = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is StaffPainter,
      );
      StaffPainter score() =>
          tester.widget<CustomPaint>(notation).painter! as StaffPainter;
      expect(
        score().pattern.measures.single.notes.first.graceGroup!.gainScale,
        .5,
      );
      expect(
        score().pattern.measures.single.notes.first.sticking,
        StickingHand.right,
      );
      await tester.tap(find.text('Left lead'));
      await tester.pumpAndSettle();
      expect(
        score().pattern.measures.single.notes.first.sticking,
        StickingHand.left,
      );
      expect(
        score()
            .pattern
            .measures
            .single
            .notes
            .first
            .graceGroup!
            .hits
            .first
            .sticking,
        StickingHand.right,
      );
      await tester.tap(find.text('Open copy in editor'));
      await tester.pumpAndSettle();
      expect(find.byType(RudimentsScreen), findsNothing);
      expect(find.byType(EditorScreen), findsOneWidget);
      final box = ProviderScope.containerOf(
        tester.element(find.byType(EditorScreen)),
      );
      final p = box.read(editorControllerProvider).pattern;
      expect(p.name, 'Flam');
      expect(p.id, isNot('rudiment-20'));
      expect(p.measures.single.notes.first.graceGroup!.gainScale, .5);
      await tester.pump(const Duration(milliseconds: 350));
    },
  );
  testWidgets('catalog reflows and returns Home without creating a project', (
    tester,
  ) async {
    await home(tester, size: const Size(700, 900));
    await tester.tap(find.byTooltip('Home navigation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rudiments').last);
    await tester.pumpAndSettle();
    expect(find.text('40 DRUM RUDIMENTS'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(RudimentsScreen), findsNothing);
    expect(find.text('Create New Project'), findsOneWidget);
  });
}
