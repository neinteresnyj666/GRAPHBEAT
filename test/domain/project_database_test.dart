import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';

void main() {
  test(
    'normalized SQLite survives closing and reopening, updates and cascades',
    () async {
      final dir = await Directory.systemTemp.createTemp('ostinato-test-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      await db.close();
      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect(
        PatternCodec.encode(await db.load(pattern.id)),
        PatternCodec.encode(pattern),
      );
      final renamed = pattern.copyWith(
        name: 'Persisted',
        measures: [pattern.measures.first],
      );
      await db.save(renamed);
      expect((await db.listProjects()).single.name, 'Persisted');
      expect((await db.select(db.bars).get()).length, 1);
      expect((await db.select(db.hits).get()).length, renamed.totalNotes);
      await db.remove(pattern.id);
      expect(await db.listProjects(), isEmpty);
      expect(await db.select(db.hits).get(), isEmpty);
    },
  );
}
