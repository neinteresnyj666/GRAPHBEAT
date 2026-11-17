import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../fixtures/notation_examples.dart';

void main() {
  test('notation settings, tuplets, explicit lengths and techniques survive portable and database round trips', () async {
    final original = notationExamples().first;
    final measure = original.measures.single.copyWith(
      notation: NotationSettings(
        beatGroups: [2, 2],
        detectTuplets: false,
        tuplets: [
          TupletHint(start: MusicalPosition.fromTicks(0), baseDuration: 480),
        ],
      ),
    );
    final pattern = original.copyWith(measures: [measure]);
    final decoded = PatternCodec.decode(PatternCodec.encode(pattern));
    expect(
      decoded.measures.single.notation.toJson(),
      measure.notation.toJson(),
    );
    expect(PatternCodec.encode(decoded), PatternCodec.encode(pattern));
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final p in [pattern, ...notationExamples()]) {
      await db.save(p);
      final loaded = await db.load(p.id);
      expect(PatternCodec.encode(loaded), PatternCodec.encode(p));
      await db.remove(p.id);
    }
  });
  test('v17 projects default to automatic notation and retain events', () {
    final pattern = notationExamples()[2];
    final raw =
        jsonDecode(PatternCodec.encode(pattern)) as Map<String, dynamic>;
    raw['version'] = 17;
    for (final m in raw['measures']) {
      (m as Map).remove('notation');
    }
    final loaded = PatternCodec.decode(jsonEncode(raw));
    expect(loaded.totalNotes, pattern.totalNotes);
    expect(loaded.measures.single.notation.detectTuplets, isTrue);
    expect(
      StaffRhythm.plan(
        loaded.measures.single,
        StaffVoicing.linear,
      ).voices.single.tuplets,
      isNotEmpty,
    );
  });
  test(
    'schema 26 migrates notation without losing existing notes or rests',
    () async {
      final dir = await Directory.systemTemp.createTemp('notation-schema-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/project.sqlite');
      var db = ProjectDatabase(NativeDatabase(file));
      final original = notationExamples().first;
      final p = original.copyWith(
        measures: [
          original.measures.single.copyWith(
            rests: const [
              StaffRest(
                id: 'rest',
                instrumentId: 'snare',
                tick: 3600,
                durationTicks: 240,
              ),
            ],
          ),
        ],
      );
      await db.save(p);
      await db.customStatement('ALTER TABLE bars DROP COLUMN notation');
      await db.customStatement('PRAGMA user_version = 26');
      await db.close();
      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final loaded = await db.load(p.id);
      expect(PatternCodec.encode(loaded), PatternCodec.encode(p));
    },
  );
}
