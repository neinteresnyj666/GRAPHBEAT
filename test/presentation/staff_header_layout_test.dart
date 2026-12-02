import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/editor/domain/entities/triplet_feel.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_header_layout.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_painter.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

DrumPattern headerExample(TripletFeel feel) {
  final notes = <DrumNote>[
    for (var tick = 0; tick < 3840; tick += 480)
      DrumNote(
        id: 'hh-$tick',
        instrumentId: 'hi-hat',
        tick: tick,
        durationTicks: 240,
        articulation: tick == 960
            ? NoteArticulation.accent
            : NoteArticulation.normal,
        graceGroup: tick == 0
            ? GraceGroup(
                kind: GraceGroupKind.flam,
                hits: const [
                  GraceHit(
                    id: 'flam',
                    instrumentId: 'snare',
                    delayTicksBefore: 40,
                  ),
                ],
              )
            : null,
      ),
    for (final tick in [0, 320, 640, 1920])
      DrumNote(
        id: 'sn-$tick',
        instrumentId: 'snare',
        tick: tick,
        durationTicks: 240,
      ),
    for (final tick in [0, 1440, 2880])
      DrumNote(
        id: 'kick-$tick',
        instrumentId: 'kick',
        tick: tick,
        durationTicks: 240,
      ),
  ];
  return DrumPattern(
    id: 'sheet-headers',
    name: 'Sheet headers',
    tempo: 166,
    createdAt: DateTime.utc(2026),
    modifiedAt: DateTime.utc(2026),
    measures: [
      Measure(
        id: 'intro',
        sectionName: 'Intro',
        timeSignature: TimeSignature.fourFour,
        notation: NotationSettings(tripletFeel: feel),
        notes: notes,
      ),
      Measure(
        id: 'straight',
        timeSignature: TimeSignature.fourFour,
        notation: const NotationSettings(tripletFeel: TripletFeel.none),
        notes: [
          for (final n in notes)
            DrumNote(
              id: 'b-${n.id}',
              instrumentId: n.instrumentId,
              tick: n.tick,
              durationTicks: n.durationTicks,
              articulation: n.articulation,
            ),
        ],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('saved Guitar Pro text does not repeat the section title', () async {
    final base = headerExample(TripletFeel.none);
    final first = base.measures.first.copyWith(
      sectionName: 'DROP 1',
      notation: const NotationSettings(
        importedBeatText: {
          '0': 'Drop  1',
          '480': 'drop 1 · Let ring',
          '960': 'DROP 1',
        },
      ),
    );
    final pattern = base.copyWith(measures: [first]);
    final saved = PatternCodec.decode(PatternCodec.encode(pattern));
    final layout = StaffHeaderLayout(saved, (_) => 360);
    expect(layout.primitives.whereType<HeaderText>().map((item) => item.text), [
      'DROP 1',
      'Let ring',
    ]);
    final svg = await buildScoreSvg(
      pattern: saved,
      voicing: StaffVoicing.linear,
    );
    final clean = saved.copyWith(
      measures: [
        first.copyWith(
          notation: const NotationSettings(
            importedBeatText: {'480': 'Let ring'},
          ),
        ),
      ],
    );
    expect(
      svg,
      await buildScoreSvg(pattern: clean, voicing: StaffVoicing.linear),
    );
  });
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
  test('header marks stay inside their own measure and never overlap each other or the notation body', () {
    for (final feel in TripletFeel.values) {
      final p = headerExample(feel);
      for (final width in [125.0, 240.0, 608.0]) {
        final layout = StaffHeaderLayout(p, (_) => width);
        for (final mark in layout.placements) {
          final i = p.indexOfMeasure(mark.measureId);
          expect(mark.bounds.left, greaterThanOrEqualTo(60 + i * width));
          expect(
            mark.bounds.right,
            lessThanOrEqualTo(60 + (i + 1) * width - 8),
          );
          expect(mark.bounds.top, greaterThanOrEqualTo(0));
          expect(mark.bounds.bottom, lessThan(layout.height));
          for (final other in layout.placements) {
            if (!identical(mark, other)) {
              expect(mark.bounds.overlaps(other.bounds), isFalse);
            }
          }
        }
        expect(layout.placements.where((m) => m.kind == 'feel'), hasLength(2));
      }
    }
  });
  test('dense tempo changes reserve separate rows and do not overlap feel', () {
    final source = headerExample(TripletFeel.triplet16th);
    final p = source.copyWith(
      tempoRegions: [
        for (var i = 0; i < 8; i++)
          TempoRegion(startTick: i * 240, endTick: (i + 1) * 240, bpm: 100 + i),
      ],
    );
    final layout = StaffHeaderLayout(p, (_) => 125);
    final tempos = layout.placements.where((m) => m.kind == 'tempo').toList();
    expect(tempos.length, greaterThanOrEqualTo(8));
    for (final a in layout.placements) {
      for (final b in layout.placements) {
        if (!identical(a, b)) expect(a.bounds.overlaps(b.bounds), isFalse);
      }
    }
    expect(layout.height, greaterThan(250));
  });
  test('pinned selection matches empty and populated measures without widening hit testing', () {
    final source = headerExample(TripletFeel.triplet8th);
    final full = StaffPainter(pattern: source, palette: StudioPalette.dark);
    final notes = {const NoteSelection(measureId: 'intro', noteId: 'kick-0')};
    final populated = full.pinnedSheetSelectionRect(notes)!;
    final empty = StaffPainter(
      pattern: source.copyWith(
        measures: [Measure(id: 'empty', timeSignature: TimeSignature.fourFour)],
      ),
      palette: StudioPalette.dark,
    );
    final silent = empty.pinnedSheetSelectionRect(
      {},
      range: const TimelineRangeSelection(startTick: 0, endTick: 3840),
    )!;
    expect(populated.top, silent.top);
    expect(populated.bottom, silent.bottom);
    expect(populated.left, greaterThanOrEqualTo(52 * StaffPainter.scale));
    expect(
      populated.right,
      lessThanOrEqualTo((60 + full.barWidth(0) - 8) * StaffPainter.scale),
    );
    expect(full.measureAtStaff(const Offset(200, 10)), isNull);
    expect(full.measureAtStaff(const Offset(200, 120)), 'intro');
  });
  if (const bool.fromEnvironment('NOTATION_REVIEW')) {
    test('write dense header visual examples and PDF', () async {
      final dir = Directory('build/sheet-polish-review')
        ..createSync(recursive: true);
      for (final feel in TripletFeel.values) {
        final p = headerExample(feel),
            body = StaffPainter(
              pattern: headerExample(feel),
              palette: StudioPalette.dark,
              showHeaderAnnotations: false,
            );
        final header = StaffHeaderLayout(p, body.barWidth);
        final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
        canvas.drawColor(const Color(0xff111111), BlendMode.src);
        StaffHeaderPainter(
          header,
          Colors.white,
        ).paint(canvas, Size(body.width, header.height * StaffPainter.scale));
        canvas.save();
        canvas.translate(0, header.height * StaffPainter.scale);
        body.paint(
          canvas,
          Size(body.width, StaffPainter.height * StaffPainter.scale),
        );
        canvas.restore();
        final pic = recorder.endRecording(),
            img = await pic.toImage(
              body.width.ceil(),
              ((StaffPainter.height + header.height) * StaffPainter.scale)
                  .ceil(),
            );
        File('${dir.path}/${feel.name}.png').writeAsBytesSync(
          (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        File('${dir.path}/${feel.name}.pdf').writeAsBytesSync(
          await buildScorePdf(pattern: p, voicing: StaffVoicing.handsFeet),
        );
        File('${dir.path}/${feel.name}.ost')
            .writeAsStringSync(PatternCodec.encode(p));
        img.dispose();
        pic.dispose();
      }
    });
  }
}
