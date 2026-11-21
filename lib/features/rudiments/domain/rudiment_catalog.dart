import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/notation_settings.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/time_signature.dart';

enum RudimentFamily {
  rolls('Rolls'),
  paradiddles('Paradiddles'),
  flams('Flams'),
  drags('Drags');

  const RudimentFamily(this.label);
  final String label;
}

/// Authored reference music. Never derived from the current input grid.
final class Rudiment {
  Rudiment(
    this.number,
    this.name,
    this.family,
    this.slug,
    this._write, {
    this.timeSignature,
  });
  final int number;
  final String name, slug;
  final RudimentFamily family;
  final TimeSignature? timeSignature;
  final void Function(_Writer) _write;
  String get source => 'https://www.drumeo.com/beat/$slug/';
  DrumPattern pattern({
    int tempo = 80,
    bool leftLead = false,
    bool expanded = false,
  }) {
    final w = _Writer(number, leftLead, expanded);
    _write(w);
    final total = w.tick;
    final meter =
        timeSignature ??
        (total % 960 == 0
            ? TimeSignature(total ~/ 960, 4)
            : TimeSignature(total ~/ 480, 8));
    return DrumPattern(
      id: 'rudiment-$number',
      name: name,
      tempo: tempo,
      kitInstrumentIds: const ['snare'],
      createdAt: DateTime.utc(2026),
      modifiedAt: DateTime.utc(2026),
      measures: [
        Measure(
          id: 'rudiment-$number-bar',
          timeSignature: meter,
          notes: w.notes,
          rests: w.rests,
          notation: NotationSettings(detectTuplets: false, tuplets: w.tuplets),
        ),
      ],
    );
  }
}

final class _Writer {
  _Writer(this.number, this.leftLead, this.expanded);
  final int number;
  final bool leftLead, expanded;
  final notes = <DrumNote>[];
  final rests = <StaffRest>[];
  final tuplets = <TupletHint>[];
  int tick = 0;
  StickingHand hand(String value) =>
      (value == 'R') != leftLead ? StickingHand.right : StickingHand.left;
  void hit(
    String value,
    int duration, {
    bool accent = false,
    String? grace,
    bool roll = false,
    bool buzz = false,
    int? written,
  }) {
    final h = hand(value);
    final opposite = h == StickingHand.right
        ? StickingHand.left
        : StickingHand.right;
    final id = 'r$number-n${notes.length}';
    notes.add(
      DrumNote(
        id: id,
        instrumentId: 'snare',
        tick: tick,
        durationTicks: duration,
        durationIsExplicit: true,
        velocity: accent ? 116 : 86,
        articulation: accent
            ? NoteArticulation.accent
            : NoteArticulation.normal,
        sticking: h,
        graceGroup: grace == null
            ? null
            : GraceGroup(
                kind: grace == 'drag'
                    ? GraceGroupKind.drag
                    : GraceGroupKind.flam,
                gainScale: .50,
                hits: [
                  for (var i = 0; i < (grace == 'drag' ? 2 : 1); i++)
                    GraceHit(
                      id: '$id-g$i',
                      instrumentId: 'snare',
                      delayTicksBefore: grace == 'drag' ? 80 * (i + 1) : 60,
                      velocity: 43,
                      sticking: opposite,
                    ),
                ],
              ),
        roll: roll || buzz
            ? RollSpec(
                kind: buzz ? RollKind.buzz : RollKind.doubleStroke,
                slashes: 1,
                writtenDurationTicks: written ?? duration,
                lead: h == StickingHand.right
                    ? StickingLead.right
                    : StickingLead.left,
                expanded: expanded && !buzz,
              )
            : null,
      ),
    );
    tick += duration;
  }

  void run(
    String hands, {
    int duration = 240,
    Set<int> accents = const {},
    Set<int> flams = const {},
    Set<int> drags = const {},
    Set<int> rolls = const {},
    bool buzz = false,
    int? written,
  }) {
    for (var i = 0; i < hands.length; i++) {
      hit(
        hands[i],
        duration,
        accent: accents.contains(i),
        grace: flams.contains(i)
            ? 'flam'
            : drags.contains(i)
            ? 'drag'
            : null,
        roll: rolls.contains(i),
        buzz: buzz,
        written: written,
      );
    }
  }

  void tuplet(
    String hands, {
    int written = 480,
    int actual = 3,
    int normal = 2,
    Set<int> accents = const {},
    Set<int> flams = const {},
    Set<int> drags = const {},
    Set<int> rolls = const {},
  }) {
    assert(hands.length == actual);
    final start = tick, first = notes.length;
    run(
      hands,
      duration: written * normal ~/ actual,
      written: written,
      accents: accents,
      flams: flams,
      drags: drags,
      rolls: rolls,
    );
    tuplets.add(
      TupletHint(
        start: MusicalPosition.fromTicks(start),
        baseDuration: written,
        actualCount: actual,
        normalCount: normal,
        instruments: const ['snare'],
        memberIds: notes.skip(first).map((n) => n.id).toList(),
      ),
    );
  }

  void rest(int duration) {
    rests.add(
      StaffRest(
        id: 'r$number-rest${rests.length}',
        instrumentId: 'snare',
        tick: tick,
        durationTicks: duration,
      ),
    );
    tick += duration;
  }
}

/// Rhythmic motifs transcribed from Drumeo's 40-rudiment reference and lessons.
/// Repeated halves include their opposite-hand version where the source alternates.
final rudiments = <Rudiment>[
  Rudiment(
    1,
    'Single Stroke Roll',
    RudimentFamily.rolls,
    'single-stroke-roll',
    (w) => w.run('RLRLRLRLRLRLRLRL'),
  ),
  Rudiment(
    2,
    'Single Stroke Four',
    RudimentFamily.rolls,
    'single-stroke-four',
    (w) {
      for (final h in ['RLRL', 'RLRL', 'RLRL', 'RLRL']) {
        w.tuplet(h.substring(0, 3), written: 240);
        w.hit(h[3], 480);
      }
    },
  ),
  Rudiment(
    3,
    'Single Stroke Seven',
    RudimentFamily.rolls,
    'single-stroke-seven',
    (w) {
      for (final h in ['RLRLRLR', 'RLRLRLR']) {
        w.tuplet(h.substring(0, 6), written: 240, actual: 6, normal: 4);
        w.hit(h[6], 960);
      }
    },
  ),
  Rudiment(
    4,
    'Multiple Bounce Roll',
    RudimentFamily.rolls,
    'multiple-bounce-roll',
    (w) => w.run('RLRLRLRL', duration: 480, buzz: true),
  ),
  Rudiment(
    5,
    'Double Stroke Roll',
    RudimentFamily.rolls,
    'double-stroke-roll',
    (w) => w.run('RLRLRLRL', duration: 480, rolls: {0, 1, 2, 3, 4, 5, 6, 7}),
  ),
  Rudiment(
    6,
    'Triple Stroke Roll',
    RudimentFamily.rolls,
    'triple-stroke-roll',
    (w) {
      for (var i = 0; i < 4; i++) {
        w.tuplet('RRRLLL', written: 240, actual: 6, normal: 4);
      }
    },
  ),
  Rudiment(7, 'Five Stroke Roll', RudimentFamily.rolls, 'five-stroke-roll', (
    w,
  ) {
    for (final h in ['RLR', 'LRL', 'RLR', 'LRL']) {
      w.run(h.substring(0, 2), rolls: {0, 1});
      w.hit(h[2], 480, accent: true);
    }
  }),
  Rudiment(8, 'Six Stroke Roll', RudimentFamily.rolls, 'six-stroke-roll', (w) {
    for (var i = 0; i < 4; i++) {
      w.run('RLRL', rolls: {1, 2}, accents: {0, 3});
    }
  }),
  Rudiment(9, 'Seven Stroke Roll', RudimentFamily.rolls, 'seven-stroke-roll', (
    w,
  ) {
    for (final h in ['RLRL', 'RLRL', 'RLRL', 'RLRL']) {
      w.run(h, rolls: {0, 1, 2}, accents: {3});
    }
  }),
  Rudiment(10, 'Nine Stroke Roll', RudimentFamily.rolls, 'nine-stroke-roll', (
    w,
  ) {
    for (final h in ['RLRLR', 'LRLRL']) {
      w.run(h.substring(0, 4), rolls: {0, 1, 2, 3});
      w.hit(h[4], 960, accent: true);
    }
  }),
  Rudiment(11, 'Ten Stroke Roll', RudimentFamily.rolls, 'ten-stroke-roll', (w) {
    for (var i = 0; i < 2; i++) {
      w.run('RLRLRL', rolls: {0, 1, 2, 3}, accents: {4, 5});
      w.rest(480);
    }
  }),
  Rudiment(
    12,
    'Eleven Stroke Roll',
    RudimentFamily.rolls,
    'eleven-stroke-roll',
    (w) {
      for (final h in ['RLRLRL', 'RLRLRL']) {
        w.run(h, rolls: {0, 1, 2, 3, 4}, accents: {5});
        w.rest(480);
      }
    },
  ),
  Rudiment(
    13,
    'Thirteen Stroke Roll',
    RudimentFamily.rolls,
    'thirteen-stroke-roll',
    (w) {
      for (final h in ['RLRLRLR', 'LRLRLRL']) {
        w.run(h.substring(0, 6), rolls: {0, 1, 2, 3, 4, 5});
        w.hit(h[6], 480, accent: true);
      }
    },
  ),
  Rudiment(
    14,
    'Fifteen Stroke Roll',
    RudimentFamily.rolls,
    'fifteen-stroke-roll',
    (w) {
      for (final h in ['RLRLRLRL', 'RLRLRLRL']) {
        w.run(h, rolls: {0, 1, 2, 3, 4, 5, 6}, accents: {7});
      }
    },
  ),
  Rudiment(
    15,
    'Seventeen Stroke Roll',
    RudimentFamily.rolls,
    'seventeen-stroke-roll',
    (w) {
      for (final h in ['RLRLRLRLR', 'LRLRLRLRL']) {
        w.run(h.substring(0, 8), rolls: {0, 1, 2, 3, 4, 5, 6, 7});
        w.hit(h[8], 960, accent: true);
      }
    },
  ),
  Rudiment(
    16,
    'Single Paradiddle',
    RudimentFamily.paradiddles,
    'single-paradiddle',
    (w) => w.run('RLRRLRLLRLRRLRLL', accents: {0, 4, 8, 12}),
  ),
  Rudiment(
    17,
    'Double Paradiddle',
    RudimentFamily.paradiddles,
    'double-paradiddle',
    (w) => w.run('RLRLRRLRLRLL', accents: {0, 6}),
    timeSignature: TimeSignature.sixEight,
  ),
  Rudiment(
    18,
    'Triple Paradiddle',
    RudimentFamily.paradiddles,
    'triple-paradiddle',
    (w) => w.run('RLRLRLRRLRLRLRLL', accents: {0, 8}),
  ),
  Rudiment(
    19,
    'Single Paradiddle-Diddle',
    RudimentFamily.paradiddles,
    'single-paradiddle-diddle',
    (w) => w.run('RLRRLLRLRRLL', accents: {0, 6}),
    timeSignature: TimeSignature.sixEight,
  ),
  Rudiment(
    20,
    'Flam',
    RudimentFamily.flams,
    'flam',
    (w) => w.run('RLRL', duration: 960, flams: {0, 1, 2, 3}),
  ),
  Rudiment(21, 'Flam Accent', RudimentFamily.flams, 'flam-accent', (w) {
    for (final h in ['RLR', 'LRL', 'RLR', 'LRL']) {
      w.tuplet(h, flams: {0}, accents: {0});
    }
  }),
  Rudiment(
    22,
    'Flam Tap',
    RudimentFamily.flams,
    'flam-tap',
    (w) => w.run(
      'RRLLRRLL',
      duration: 480,
      flams: {0, 2, 4, 6},
      accents: {0, 2, 4, 6},
    ),
  ),
  Rudiment(23, 'Flamacue', RudimentFamily.flams, 'flamacue', (w) {
    for (final h in ['RLRLR', 'LRLRL']) {
      w.run(h.substring(0, 4), flams: {0}, accents: {1});
      w.hit(h[4], 960, grace: 'flam');
    }
  }),
  Rudiment(
    24,
    'Flam Paradiddle',
    RudimentFamily.flams,
    'flam-paradiddle',
    (w) =>
        w.run('RLRRLRLLRLRRLRLL', flams: {0, 4, 8, 12}, accents: {0, 4, 8, 12}),
  ),
  Rudiment(
    25,
    'Pataflafla',
    RudimentFamily.flams,
    'pataflafla',
    (w) => w.run(
      'RLRLRLRLRLRLRLRL',
      flams: {0, 3, 4, 7, 8, 11, 12, 15},
      accents: {0, 3, 4, 7, 8, 11, 12, 15},
    ),
  ),
  Rudiment(
    26,
    'Single Flammed Mill',
    RudimentFamily.flams,
    'single-flammed-mill',
    (w) =>
        w.run('RRLRLLRLRRLRLLRL', flams: {0, 4, 8, 12}, accents: {0, 4, 8, 12}),
  ),
  Rudiment(
    27,
    'Flam Paradiddle-Diddle',
    RudimentFamily.flams,
    'flam-paradiddle-diddle',
    (w) => w.run('RLRRLLLRLLRR', flams: {0, 6}, accents: {0, 6}),
    timeSignature: TimeSignature.sixEight,
  ),
  Rudiment(
    28,
    'Swiss Army Triplet',
    RudimentFamily.flams,
    'swiss-army-triplet',
    (w) {
      for (var i = 0; i < 4; i++) {
        w.tuplet('RRL', flams: {0}, accents: {0});
      }
    },
  ),
  Rudiment(
    29,
    'Inverted Flam Tap',
    RudimentFamily.flams,
    'inverted-flam-tap',
    (w) => w.run(
      'RLLRRLLR',
      duration: 480,
      flams: {0, 2, 4, 6},
      accents: {0, 2, 4, 6},
    ),
  ),
  Rudiment(30, 'Flam Drag', RudimentFamily.flams, 'flam-drag', (w) {
    for (final h in ['RLR', 'LRL', 'RLR', 'LRL']) {
      w.tuplet(h, flams: {0}, rolls: {1}, accents: {0});
    }
  }),
  Rudiment(
    31,
    'Drag',
    RudimentFamily.drags,
    'drag-ruff',
    (w) => w.run('RLRL', duration: 960, drags: {0, 1, 2, 3}),
  ),
  Rudiment(
    32,
    'Single Drag Tap',
    RudimentFamily.drags,
    'single-drag-tap',
    (w) => w.run(
      'RLLRRLLR',
      duration: 480,
      drags: {0, 2, 4, 6},
      accents: {1, 3, 5, 7},
    ),
  ),
  Rudiment(33, 'Double Drag Tap', RudimentFamily.drags, 'double-drag-tap', (w) {
    for (final h in ['RRL', 'LLR', 'RRL', 'LLR']) {
      w.tuplet(h, drags: {0, 1}, accents: {2});
    }
  }),
  Rudiment(34, 'Lesson 25', RudimentFamily.drags, 'lesson-25', (w) {
    for (final h in ['RLR', 'RLR', 'RLR', 'RLR']) {
      w.run(h.substring(0, 2), drags: {0});
      w.hit(h[2], 480, accent: true);
    }
  }),
  Rudiment(
    35,
    'Single Dragadiddle',
    RudimentFamily.drags,
    'single-dragadiddle',
    (w) =>
        w.run('RLRRLRLLRLRRLRLL', rolls: {0, 4, 8, 12}, accents: {0, 4, 8, 12}),
  ),
  Rudiment(
    36,
    'Drag Paradiddle #1',
    RudimentFamily.drags,
    'drag-paradiddle-1',
    (w) {
      for (final h in ['RRLRR', 'LLRLL']) {
        w.hit(h[0], 480, accent: true);
        w.run(h.substring(1), drags: {0});
      }
    },
    timeSignature: TimeSignature.sixEight,
  ),
  Rudiment(
    37,
    'Drag Paradiddle #2',
    RudimentFamily.drags,
    'drag-paradiddle-2',
    (w) {
      for (final h in ['RRRLRR', 'LLLRLL']) {
        w.hit(h[0], 480, accent: true);
        w.hit(h[1], 480, grace: 'drag');
        w.run(h.substring(2), drags: {0});
      }
    },
  ),
  Rudiment(38, 'Single Ratamacue', RudimentFamily.drags, 'single-ratamacue', (
    w,
  ) {
    for (final h in ['RLRL', 'LRLR', 'RLRL', 'LRLR']) {
      w.tuplet(h.substring(0, 3), written: 240, drags: {0});
      w.hit(h[3], 480, accent: true);
    }
  }),
  Rudiment(39, 'Double Ratamacue', RudimentFamily.drags, 'double-ratamacue', (
    w,
  ) {
    for (final h in ['RRLRL', 'LLRLR']) {
      w.hit(h[0], 480, grace: 'drag');
      w.tuplet(h.substring(1, 4), written: 240, drags: {0});
      w.hit(h[4], 480, accent: true);
    }
  }, timeSignature: TimeSignature.sixEight),
  Rudiment(40, 'Triple Ratamacue', RudimentFamily.drags, 'triple-ratamacue', (
    w,
  ) {
    for (final h in ['RRRLRL', 'LLLRLR']) {
      w.run(h.substring(0, 2), duration: 480, drags: {0, 1});
      w.tuplet(h.substring(2, 5), written: 240, drags: {0});
      w.hit(h[5], 480, accent: true);
    }
  }),
];
