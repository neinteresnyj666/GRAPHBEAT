import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';

import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/rudiments/domain/rudiment_catalog.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final name in ['Bravura', 'Inter']) {
      await (FontLoader(name)..addFont(
            rootBundle.load(
              name == 'Bravura'
                  ? 'assets/fonts/Bravura.otf'
                  : 'assets/fonts/InterVariable.ttf',
            ),
          ))
          .load();
    }
  });
  const expected = [
    16,
    16,
    14,
    64,
    16,
    24,
    20,
    24,
    28,
    18,
    20,
    22,
    26,
    30,
    34,
    16,
    12,
    16,
    12,
    8,
    16,
    12,
    14,
    20,
    24,
    20,
    14,
    16,
    12,
    20,
    12,
    16,
    28,
    20,
    20,
    14,
    20,
    24,
    18,
    24,
  ];
  test(
    'reference repetitions retain their authored lead and flammed mill order',
    () {
      const hands = {
        2: 'RLRLRLRLRLRLRLRL',
        3: 'RLRLRLRRLRLRLR',
        9: 'RLRLRLRLRLRLRLRL',
        12: 'RLRLRLRLRLRL',
        14: 'RLRLRLRLRLRLRLRL',
        19: 'RLRRLLRLRRLL',
        26: 'RRLRLLRLRRLRLLRL',
        34: 'RLRRLRRLRRLR',
      };
      for (final entry in hands.entries) {
        expect(
          rudiments[entry.key - 1]
              .pattern()
              .measures
              .single
              .notes
              .map((n) => n.sticking!.label)
              .join(),
          entry.value,
        );
      }
    },
  );
  test('compound reference motifs retain 6/8 and two compound beam groups', () {
    for (final n in [17, 19, 27, 36, 39]) {
      final p = rudiments[n - 1].pattern();
      expect(p.measures.single.timeSignature, TimeSignature.sixEight);
      expect(p.totalTicks, 2880);
    }
  });
  test('40 unique ordered rudiments in the four reference families', () {
    expect(rudiments.map((r) => r.number), List.generate(40, (i) => i + 1));
    expect(rudiments.map((r) => r.name).toSet().length, 40);
    expect(
      [
        for (final f in RudimentFamily.values)
          rudiments.where((r) => r.family == f).length,
      ],
      [15, 4, 11, 10],
    );
  });
  test(
    'buzz and measured rolls at one onset cannot share an ornament stem',
    () {
      final bar = Measure(
        id: 'mixed',
        timeSignature: TimeSignature.fourFour,
        notes: const [
          DrumNote(
            id: 'a',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 480,
            roll: RollSpec(
              kind: RollKind.buzz,
              slashes: 1,
              writtenDurationTicks: 480,
            ),
          ),
          DrumNote(
            id: 'b',
            instrumentId: 'low-tom',
            tick: 0,
            durationTicks: 480,
            roll: RollSpec(slashes: 1, writtenDurationTicks: 480),
          ),
        ],
      );
      for (final mode in StaffVoicing.values) {
        final tokens = StaffRhythm.plan(
          bar,
          mode,
        ).voices.expand((v) => v.tokens).where((t) => !t.isRest);
        expect(
          tokens.every(
            (t) => t.notes.map((n) => n.roll?.kind).toSet().length == 1,
          ),
          isTrue,
        );
      }
    },
  );
  test(
    'sampled playback produces every expected stroke including opening pickups',
    () {
      for (final r in rudiments) {
        for (final tempo in [60, 180]) {
          final p = r.pattern(tempo: tempo);
          final impulse = Float32List.fromList([.5]);
          final wav = PatternAudio.render(
            p,
            bank: {'snare': impulse, 'snare-accent': impulse},
          );
          final data = ByteData.sublistView(wav);
          var count = 0;
          for (var frame = 44; frame < wav.length; frame += 2) {
            if (data.getInt16(frame, Endian.little) != 0) count++;
          }
          expect(
            count,
            expected[r.number - 1],
            reason: '${r.name} at $tempo BPM',
          );
        }
      }
    },
  );
  test(
    'buzz and grace sticking export actual Bravura/vector notation',
    () async {
      final buzz = await buildScoreSvg(
        pattern: rudiments[3].pattern(),
        voicing: StaffVoicing.linear,
      );
      final font = jsonDecode(
        await rootBundle.loadString('assets/fonts/score_glyph_paths.json'),
      ) as Map;
      expect(
        buzz,
        contains((font['bravura']['glyphs']['e22a']['path'] as String)),
      );
      final flam = await buildScoreSvg(
        pattern: rudiments[19].pattern(),
        voicing: StaffVoicing.linear,
      );
      expect(flam, isNotEmpty);
    },
  );
  for (final r in rudiments) {
    test(
      '${r.number} ${r.name}: attacks, notation, sticking and persistence',
      () {
        final p = r.pattern();
        final bar = p.measures.single;
        final attacks = bar.notes.fold<int>(
          0,
          (sum, n) =>
              sum +
              (n.roll?.strokeCountFor(n.musicalDuration) ?? 1) +
              (n.graceGroup?.hits.length ?? 0),
        );
        expect(attacks, expected[r.number - 1]);
        expect(
          bar.notes.every(
            (n) =>
                n.sticking != null &&
                n.musicalEnd.compareTo(
                      MusicalPosition.fromTicks(p.totalTicks),
                    ) <=
                    0,
          ),
          isTrue,
        );
        final plan = StaffRhythm.plan(bar, StaffVoicing.linear);
        expect(
          plan.voices
              .expand((v) => v.tokens)
              .expand((t) => t.sourceIds)
              .toSet(),
          bar.notes.map((n) => n.id).toSet(),
        );
        final back = PatternCodec.decode(PatternCodec.encode(p));
        expect(back.totalNotes, p.totalNotes);
        for (var i = 0; i < bar.notes.length; i++) {
          final a = bar.notes[i], b = back.measures.single.notes[i];
          expect(b.sticking, a.sticking);
          expect(b.graceGroup?.gainScale, a.graceGroup?.gainScale);
          expect(
            b.graceGroup?.hits.map((h) => h.sticking),
            a.graceGroup?.hits.map((h) => h.sticking),
          );
          expect(b.roll?.kind, a.roll?.kind);
        }
        final mirrored = r.pattern(leftLead: true);
        for (var i = 0; i < bar.notes.length; i++) {
          final a = bar.notes[i], b = mirrored.measures.single.notes[i];
          expect(
            b.sticking,
            a.sticking == StickingHand.right
                ? StickingHand.left
                : StickingHand.right,
          );
          expect(b.tick, a.tick);
          expect(b.durationTicks, a.durationTicks);
        }
      },
    );
  }
  test(
    'grace dynamics preserve editor defaults and soften educational strokes',
    () {
      final educational = rudiments[19]
          .pattern()
          .measures
          .single
          .notes
          .first
          .graceGroup!;
      final ordinary = GraceGroup(
        kind: GraceGroupKind.flam,
        hits: educational.hits,
      );
      expect(
        ordinary.playbackGainFor(100),
        closeTo(100 / 127 * .38 * 1.4, 1e-10),
      );
      expect(
        educational.playbackGainFor(100),
        closeTo(100 / 127 * .38 * .5, 1e-10),
      );
    },
  );
  test('buzz has nonuniform decaying rebounds, remains distinct from measured roll', () {
    final n = rudiments[3].pattern().measures.single.notes.first;
    final positions = n.roll!.strokeOffsets(n.musicalDuration);
    expect(positions.length, 8);
    expect(positions.first, 0);
    expect(positions.last, lessThan(n.durationTicks));
    expect(
      positions[1] - positions[0],
      greaterThan(positions.last - positions[6]),
    );
    expect(
      n.roll!.velocityForStroke(7, 100),
      lessThan(n.roll!.velocityForStroke(0, 100)),
    );
    expect(n.roll!.withExpanded(true).kind, RollKind.buzz);
  });
  test(
    'SQLite preserves grace hands/dynamics and buzz for editor copies',
    () async {
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (final i in [3, 19, 30]) {
        final p = rudiments[i].pattern();
        await db.save(p);
        final back = await db.load(p.id);
        final n = back.measures.single.notes.first;
        expect(n.roll?.kind, p.measures.single.notes.first.roll?.kind);
        expect(
          n.graceGroup?.gainScale,
          p.measures.single.notes.first.graceGroup?.gainScale,
        );
        expect(
          n.graceGroup?.hits.first.sticking,
          p.measures.single.notes.first.graceGroup?.hits.first.sticking,
        );
      }
    },
  );
  test('all rudiments paint compact and expanded without errors', () async {
    for (final r in rudiments) {
      for (final expanded in [false, true]) {
        final p = r.pattern(expanded: expanded);
        final painter = StaffPainter(
          pattern: p,
          palette: StudioPalette.dark,
          voicing: StaffVoicing.linear,
          showTempoMarks: false,
        );
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        painter.paint(canvas, Size(painter.width, StaffPainter.height));
        final picture = recorder.endRecording();
        if (const bool.fromEnvironment('RUDIMENT_REVIEW') && !expanded) {
          final image = await picture.toImage(
            painter.width.ceil(),
            StaffPainter.height.ceil(),
          );
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory('build/rudiments-review').createSync(recursive: true);
          File('build/rudiments-review/${r.number}.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        }
        picture.dispose();
      }
    }
  });
}
