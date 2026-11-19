import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/widgets/note_context_menu.dart';

void main() {
  for (final instrument in [
    DrumKit.snare,
    DrumKit.midTom,
    DrumKit.kick,
    DrumKit.crash,
    DrumKit.ride,
    DrumKit.cowbell,
  ]) {
    testWidgets(
      'technique menu offers flam only when supported: ${instrument.id}',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showNoteContextMenu(
                    context: context,
                    globalPosition: const Offset(100, 100),
                    note: DrumNote(
                      id: 'n',
                      instrumentId: instrument.id,
                      tick: 960,
                      durationTicks: 480,
                    ),
                    instrument: instrument,
                  ),
                  child: const Text('Open note menu'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open note menu'));
        await tester.pumpAndSettle();
        if (find.text('Technique').evaluate().isNotEmpty) {
          await tester.tap(find.text('Technique'));
          await tester.pumpAndSettle();
        }
        expect(
          find.text('Flam grace note'),
          instrument.supportsGraceTechnique ? findsOneWidget : findsNothing,
        );
        await tester.tapAt(const Offset(700, 500));
        await tester.pumpAndSettle();
      },
    );
  }
}
