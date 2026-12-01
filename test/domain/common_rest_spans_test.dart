import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';

Measure commonRestFixture({
  bool fixedFoot = false,
  String restInstrument = 'high-tom',
}) => Measure(
  id: 'common',
  timeSignature: const TimeSignature(4, 4),
  notes: [
    const DrumNote(
      id: 'low',
      instrumentId: 'low-tom',
      tick: 1440,
      durationTicks: 480,
    ),
    const DrumNote(
      id: 'high',
      instrumentId: 'high-tom',
      tick: 1920,
      durationTicks: 480,
    ),
    DrumNote(
      id: 'foot',
      instrumentId: 'pedal-hi-hat',
      tick: 1920,
      durationTicks: fixedFoot ? 960 : 480,
      durationIsExplicit: fixedFoot,
    ),
  ],
  rests: [
    StaffRest(
      id: 'entered',
      instrumentId: restInstrument,
      tick: 2400,
      durationTicks: 240,
    ),
  ],
);

List<StaffToken> visibleRests(NotationPlan plan) => plan.voices
    .expand((v) => v.tokens)
    .where((t) => t.isRest && !t.isSpacer && !t.isMeasureRest)
    .toList();

void main() {
  test(
    'common silence after a tom and pedal respects an authored sixteenth',
    () {
      for (final instrument in ['high-tom', 'pedal-hi-hat']) {
        final bar = commonRestFixture(restInstrument: instrument);
        for (final mode in StaffVoicing.values) {
          final plan = StaffRhythm.plan(bar, mode);
          final rests = visibleRests(plan);
          expect(
            rests.where((t) => t.tick >= 2400).map((t) => (t.tick, t.duration)),
            [(2400, 240), (2640, 240), (2880, 960)],
            reason: '$mode $instrument',
          );
          expect(rests.singleWhere((t) => t.tick == 2400).restSourceIds, {
            'entered',
          });
          for (final voice in plan.voices) {
            var end = 0;
            for (final token in voice.tokens) {
              expect(token.tick, end);
              end += token.duration;
            }
            expect(end, 3840);
          }
          if (mode == StaffVoicing.linear) continue;
          expect(
            rests
                .where((t) => t.tick >= 2400)
                .every((t) => t.sharedAcrossProfiles),
            isTrue,
          );
          final positions = StaffRestLayout.positions(
            plan,
            (t) => 100 + t / 3840 * 1200,
          );
          for (final rest in rests.where((t) => t.tick >= 2400)) {
            expect(
              positions[rest]!.dy,
              108,
              reason: '$mode ${rest.tick} must be central',
            );
          }
        }
        expect(
          bar.notes.map(
            (n) => (n.id, n.tick, n.durationTicks, n.durationIsExplicit),
          ),
          [
            ('low', 1440, 480, false),
            ('high', 1920, 480, false),
            ('foot', 1920, 480, false),
          ],
        );
        expect(bar.rests.single.durationTicks, 240);
      }
    },
  );

  test(
    'different leading rest decomposition shares only genuinely common silence',
    () {
      for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
        final rests = visibleRests(StaffRhythm.plan(commonRestFixture(), mode));
        expect(
          rests
              .where((t) => t.tick < 1920)
              .map((t) => (t.tick, t.duration, t.sharedAcrossProfiles)),
          [(0, 960, true), (960, 480, true), (1440, 480, false)],
        );
      }
    },
  );

  test('explicit sounding duration retains its independent opposing rest', () {
    for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
      final plan = StaffRhythm.plan(commonRestFixture(fixedFoot: true), mode);
      final entered = visibleRests(plan)
          .singleWhere((t) => t.restSourceIds.contains('entered'));
      expect(entered.sharedAcrossProfiles, isFalse);
      expect(
        plan.voices
            .expand((v) => v.tokens)
            .singleWhere((t) => t.notes.any((n) => n.id == 'foot'))
            .duration,
        960,
      );
      expect(
        visibleRests(plan)
            .singleWhere((t) => t.tick == 2640)
            .sharedAcrossProfiles,
        isFalse,
      );
    }
  });

  test('a shared automatic segment can be suppressed in both profiles', () {
    for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
      final bar = commonRestFixture();
      final token = visibleRests(StaffRhythm.plan(bar, mode))
          .singleWhere((t) => t.tick == 2640);
      expect(token.automaticRestKeys, hasLength(2));
      final hidden = bar.copyWith(
        notation: NotationSettings(
          suppressedAutoRestKeys: token.automaticRestKeys.toList(),
        ),
      );
      expect(
        visibleRests(StaffRhythm.plan(hidden, mode))
            .where((t) => t.tick == 2640),
        isEmpty,
      );
      expect(
        visibleRests(StaffRhythm.plan(hidden, mode))
            .singleWhere((t) => t.tick == 2400)
            .restSourceIds,
        {'entered'},
      );
    }
  });
}
