import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/projects/data/project_templates.dart';

void main() {
  test('blank template creates a fresh empty project', () {
    final first = createProjectFromTemplate('Blank', ProjectTemplate.blank);
    final second = createProjectFromTemplate('Blank', ProjectTemplate.blank);
    expect(first.totalNotes, 0);
    expect(first.measureCount, 1);
    expect(first.id, isNot(second.id));
    expect(first.measures.single.id, isNot(second.measures.single.id));
  });

  test('basic rock template copies a playable groove with fresh IDs', () {
    final first = createProjectFromTemplate('Rock', ProjectTemplate.basicRock);
    final second = createProjectFromTemplate('Rock', ProjectTemplate.basicRock);
    expect(first.measureCount, 2);
    expect(first.totalNotes, greaterThan(0));
    expect(first.measures.map((measure) => measure.id).toSet().length, 2);
    final firstNoteIds = first.measures
        .expand((measure) => measure.notes)
        .map((note) => note.id)
        .toSet();
    final secondNoteIds = second.measures
        .expand((measure) => measure.notes)
        .map((note) => note.id)
        .toSet();
    expect(firstNoteIds.intersection(secondNoteIds), isEmpty);
    expect(first.id, isNot(second.id));
  });

  test('meter and style templates produce valid multi-measure patterns', () {
    final waltz = createProjectFromTemplate(
      'Waltz',
      ProjectTemplate.waltzThreeFour,
    );
    final compound = createProjectFromTemplate(
      'Compound',
      ProjectTemplate.compoundSixEight,
    );
    final halftime = createProjectFromTemplate(
      'Half-time',
      ProjectTemplate.halftime,
    );

    expect(waltz.measures, everyElement(isNotNull));
    expect(waltz.measures.first.timeSignature.numerator, 3);
    expect(compound.measures.first.timeSignature.numerator, 6);
    expect(compound.totalNotes, greaterThan(0));
    expect(halftime.measures.first.timeSignature.numerator, 4);
    expect(halftime.totalNotes, greaterThan(0));
    expect(
      <String>{
        ...waltz.measures
            .expand((measure) => measure.notes)
            .map((note) => note.id),
        ...compound.measures
            .expand((measure) => measure.notes)
            .map((note) => note.id),
        ...halftime.measures
            .expand((measure) => measure.notes)
            .map((note) => note.id),
      }.length,
      waltz.totalNotes + compound.totalNotes + halftime.totalNotes,
    );
  });
}
