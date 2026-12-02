import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/projects/data/guitar_pro_import.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'imports exact drum timing, staff steps and tuplets through portable save',
    () async {
      Map<String, Object?> beat(int? midi, {int? line}) => {
        'value': 16,
        'dots': 0,
        'actual': 7,
        'normal': 4,
        'grace': 0,
        'beam': 0,
        'stem': 1,
        'tremolo': null,
        'rest': midi == null,
        'hits': [
          if (midi != null)
            {
              'code': midi,
              'midi': midi,
              'line': line,
              'dynamic': 4,
              'ghost': false,
              'accent': 0,
              'tie': false,
            },
        ],
      };
      final data = GuitarProScore.decode(
        jsonEncode({
          'title': 'Exact drums',
          'tempo': 90,
          'tracks': [
            {
              'name': 'Kit',
              'bars': [
                {
                  'top': 4,
                  'bottom': 4,
                  'tempo': [],
                  'feel': 0,
                  'voices': [
                    [
                      beat(36, line: 7),
                      beat(null),
                      beat(92, line: 0),
                      beat(37),
                      beat(53),
                      beat(42),
                      beat(35),
                    ],
                  ],
                },
              ],
            },
          ],
        }),
        'drums.gp',
      );
      final result = data.convertTrack(0);
      final bar = result.pattern.measures.single;
      expect(bar.notes.map((note) => note.instrumentId), [
        'kick-f',
        'half-open-hi-hat',
        'snare-side-stick',
        'ride-bell',
        'hi-hat',
        'kick',
      ]);
      expect(bar.notes[1].musicalPosition, MusicalPosition(1920, 7));
      expect(bar.notes[1].musicalDuration, MusicalPosition(960, 7));
      expect(bar.notation.tuplets.single.actualCount, 7);
      expect(bar.notes.first.importedStaffPosition, isNull);
      expect(StaffRhythm.notePosition(bar.notes.first), 7);
      expect(bar.notation.tripletFeel, isNull);
      expect(result.warnings.single, contains('Fractional rest'));
      final reloaded = PatternCodec.decode(PatternCodec.encode(result.pattern));
      expect(StaffRhythm.notePosition(reloaded.measures.single.notes.first), 7);
      expect(
        reloaded.measures.single.notation.tuplets.single.memberIds.length,
        6,
      );
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.save(result.pattern);
      final local = await db.load(result.pattern.id);
      expect(StaffRhythm.notePosition(local.measures.single.notes.first), 7);
    },
  );
  for (final onBeat in [false, true]) {
    test('keeps source engraving and grace timing (on beat: $onBeat)', () {
      Map<String, Object?> hit(int midi, {bool ghost = false}) => {
        'midi': midi,
        'code': midi,
        'line': 8,
        'ghost': ghost,
        'dynamic': 2,
        'accent': 0,
        'tie': false,
      };
      Map<String, Object?> beat(
        List<Map<String, Object?>> hits, {
        int value = 8,
        int grace = 0,
        int playback = 0,
        int? display,
        String? text,
      }) => {
        'value': value,
        'dots': 0,
        'actual': -1,
        'normal': -1,
        'grace': grace,
        'beam': 0,
        'stem': 0,
        'playbackStart': playback,
        'displayStart': display,
        'text': text,
        'rest': false,
        'hits': hits,
      };
      final score = GuitarProScore.decode(
        jsonEncode({
          'title': 'Source engraving',
          'tempo': 155,
          'tracks': [
            {
              'name': 'Drums',
              'bars': [
                {
                  'top': 4,
                  'bottom': 4,
                  'tempo': [],
                  'feel': 0,
                  'section': 'DROP 1',
                  'voices': [
                    [
                      beat([
                        hit(35),
                        hit(42, ghost: true),
                        {
                          ...hit(38),
                          'midi': null,
                          'code': null,
                          'continuation': true,
                        },
                      ]),
                      beat(
                        [hit(38)],
                        value: 32,
                        grace: onBeat ? 1 : 2,
                        playback: onBeat ? 480 : 430,
                      ),
                      beat(
                        [hit(35), hit(38), hit(51)],
                        playback: onBeat ? 530 : 480,
                        display: 480,
                        text: 'VOICE 1',
                      ),
                      beat([hit(35)], value: 2, playback: 960),
                      beat([hit(35)], value: 4, playback: 2880),
                    ],
                  ],
                },
                {
                  'top': 4,
                  'bottom': 4,
                  'tempo': [],
                  'feel': 0,
                  'voices': [
                    [
                      beat([hit(38)], text: 'DROP 2'),
                      beat([hit(38)], text: 'LR'),
                      beat([hit(38)]),
                      beat([hit(35)], text: 'K'),
                      beat([hit(44)], text: 'H'),
                      beat([hit(38), hit(51)], text: 'R'),
                      beat([hit(38)], text: 'Let ring'),
                    ],
                  ],
                },
                {'top': 4, 'bottom': 4, 'tempo': [], 'feel': 0, 'voices': []},
              ],
            },
          ],
        }),
        'test.gp',
      );
      final result = score.convertTrack(0);
      expect(result.warnings.single, contains('without an instrument code'));
      final original = result.pattern;
      final restored = PatternCodec.decode(PatternCodec.encode(original));
      final bar = restored.measures.first;
      expect(restored.measures.map((m) => m.sectionName), [
        'DROP 1',
        'DROP 2',
        'DROP 2',
      ]);
      expect(bar.sectionName, 'DROP 1');
      expect(bar.notation.importedBeatText['480'], 'VOICE 1');
      final next = restored.measures[1];
      expect(next.notation.importedBeatText, {'2400': 'R', '2880': 'Let ring'});
      expect(
        next.notes
            .where((note) => note.sticking != null)
            .map((note) => (note.tick, note.sticking)),
        [
          (480, StickingHand.left),
          (960, StickingHand.right),
          (1440, StickingHand.kick),
          (1920, StickingHand.foot),
        ],
      );
      expect(
        bar.notes.singleWhere((n) => n.instrumentId == 'hi-hat').articulation,
        NoteArticulation.ghost,
      );
      final principal = bar.notes.singleWhere((n) => n.graceGroup != null);
      expect(principal.instrumentId, 'snare');
      expect(principal.graceGroup!.hits.single.delayTicksBefore, 50);
      expect(principal.graceGroup!.useHitVelocity, isTrue);
      final voice = StaffRhythm.plan(bar, StaffVoicing.linear).voices.single;
      expect(voice.tokens.first.notes.length, 2);
      expect(voice.beams.first.forward, 1);
      expect(voice.tokens.where((t) => t.isRest), isEmpty);
      final chord = voice.tokens.firstWhere((t) => t.tick == 480);
      expect(chord.notes.map((n) => StaffRhythm.notePosition(n)), [8, 0, 3]);
      for (final mode in StaffVoicing.values) {
        final painter = StaffPainter(
          pattern: restored,
          palette: StudioPalette.dark,
          voicing: mode,
        );
        final centers = {
          for (final note in chord.notes)
            note.instrumentId: painter.noteCenterFor(
              NoteSelection(measureId: bar.id, noteId: note.id),
            )!,
        };
        // Filled heads use the editor's one-pixel optical stem adjustment.
        expect(
          centers['ride']!.dx,
          closeTo(centers['snare']!.dx, StaffPainter.scale),
        );
        expect(centers['ride']!.dy, painter.staffTop * StaffPainter.scale);
        expect(
          centers['kick']!.dy,
          (painter.staffTop + 40) * StaffPainter.scale,
        );
      }
      for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
        final voices = StaffRhythm.plan(bar, mode).voices;
        expect(voices.map((v) => v.profileVoice), [0, 1]);
        final upper = voices.first.tokens.indexWhere((t) => t.tick == 480);
        final lower = voices.last.tokens.indexWhere((t) => t.tick == 480);
        expect(voices.first.directions[upper], isTrue);
        expect(voices.last.directions[lower], isFalse);
        expect(
          voices.first.tokens[upper].notes.map((n) => n.instrumentId),
          mode == StaffVoicing.handsFeet ? ['ride', 'snare'] : ['ride'],
        );
      }
      final principalTick = onBeat ? 530 : 480;
      final graceTick = onBeat ? 480 : 430;
      expect(
        bar.playbackDelayFor(
          bar.notes.singleWhere(
            (n) => n.instrumentId == 'kick' && n.tick == 480,
          ),
        ),
        principalTick - 480,
      );
      final impulse = Float32List.fromList([.5]);
      final pcm = ByteData.sublistView(
        PatternAudio.render(
          restored,
          bank: {'kick': impulse, 'snare': impulse, 'closed-hi-hat': impulse},
        ),
      );
      int amplitude(int tick) => pcm
          .getInt16(
            44 + PatternAudio.sampleForTick(tick, 155) * 2,
            Endian.little,
          )
          .abs();
      expect(amplitude(graceTick), greaterThan(0));
      expect(amplitude(principalTick), greaterThan(amplitude(graceTick)));
    });
  }
}
