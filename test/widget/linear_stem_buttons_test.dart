import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../fixtures/linear_stem_example.dart';
import '../domain/linear_stem_controls_test.dart' show choose, verifySplit;
import 'editor_screen_test.dart' show pumpApp;

void main() {
  testWidgets(
    'stem buttons act only in Linear and Automatic restores the beam',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = await pumpApp(tester, sequencer: true);
      final c = container.read(editorControllerProvider.notifier);
      final original = linearStemExample();
      c.openPattern(original);
      choose(c, ['sixteenth-a', 'sixteenth-b']);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Stems down'));
      await tester.pumpAndSettle();
      expect(
        PatternCodec.encode(container.read(editorControllerProvider).pattern),
        PatternCodec.encode(original),
      );
      c.setVoicing(StaffVoicing.linear);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Stems down'));
      await tester.pumpAndSettle();
      verifySplit(container.read(editorControllerProvider).pattern);
      await tester.tap(find.byTooltip('Automatic stem direction'));
      await tester.pumpAndSettle();
      final voice = StaffRhythm.plan(
        container.read(editorControllerProvider).pattern.measures.single,
        StaffVoicing.linear,
      ).voices.single;
      expect(voice.directions.take(3), [true, true, true]);
      expect(voice.beams.first.forward, 1);
    },
  );
}
