import '../../../../core/utilities/id_factory.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';

final class StructureBlock {
  StructureBlock(this.name, Iterable<Measure> measures)
    : key = IdFactory.next('structure'),
      measures = measures.toList();

  final String key;
  String? name;
  final List<Measure> measures;

  String get label => name ?? 'Untitled section';
}

final class StructureDraft {
  StructureDraft(this.base) {
    reset();
  }

  final DrumPattern base;
  final blocks = <StructureBlock>[];
  late final originalIds = base.measures.map((measure) => measure.id).toSet();

  void reset() {
    blocks
      ..clear()
      ..addAll(
        base.sections.map(
          (section) => StructureBlock(
            section.name,
            base.measures.getRange(section.startIndex, section.endIndex),
          ),
        ),
      );
  }

  bool get changed {
    var index = 0;
    for (final block in blocks) {
      for (final measure in block.measures) {
        if (index >= base.measureCount ||
            measure.id != base.measures[index].id ||
            block.name != base.measures[index].sectionName) {
          return true;
        }
        index++;
      }
    }
    return index != base.measureCount;
  }

  String? get issue {
    for (var index = 1; index < blocks.length; index++) {
      final String? name = blocks[index].name;
      if (name != null && blocks[index - 1].name == name) {
        return 'Adjacent blocks with the same name form one section. '
            'Rename one block or move it.';
      }
    }
    return null;
  }

  List<Measure> get arrangement => [
    for (final block in blocks)
      for (final measure in block.measures)
        measure.sectionName == block.name
            ? measure
            : measure.copyWith(
                sectionName: block.name,
                clearSectionName: block.name == null,
              ),
  ];

  StructureBlock add(int slot, String name, int bars, TimeSignature meter) {
    final block = StructureBlock(name, [
      for (var index = 0; index < bars; index++)
        Measure(
          id: IdFactory.next('measure'),
          timeSignature: meter,
          sectionName: name,
        ),
    ]);
    blocks.insert(slot, block);
    return block;
  }

  void move(StructureBlock block, int slot) {
    final source = blocks.indexOf(block);
    if (source < 0 || source == slot || source + 1 == slot) return;
    blocks.removeAt(source);
    blocks.insert(source < slot ? slot - 1 : slot, block);
  }

  bool canRemove(StructureBlock block) =>
      blocks.contains(block) &&
      blocks.length > 1 &&
      blocks.fold<int>(0, (total, item) => total + item.measures.length) >
          block.measures.length;

  void remove(StructureBlock block) {
    if (canRemove(block)) blocks.remove(block);
  }

  int transferCapacity(StructureBlock block, {required bool grow}) {
    final index = blocks.indexOf(block);
    if (index < 0 || blocks.length < 2) return 0;
    final neighbor = blocks[index + 1 < blocks.length ? index + 1 : index - 1];
    return (grow ? neighbor : block).measures.length - 1;
  }

  void transfer(StructureBlock block, int count, {required bool grow}) {
    if (count <= 0 || count > transferCapacity(block, grow: grow)) return;
    final index = blocks.indexOf(block);
    final toRight = index + 1 < blocks.length;
    final neighbor = blocks[toRight ? index + 1 : index - 1];
    final left = toRight ? block : neighbor;
    final right = toRight ? neighbor : block;
    if (grow == toRight) {
      left.measures.addAll(right.measures.getRange(0, count));
      right.measures.removeRange(0, count);
    } else {
      final cut = left.measures.length - count;
      right.measures.insertAll(
        0,
        left.measures.getRange(cut, left.measures.length),
      );
      left.measures.removeRange(cut, left.measures.length);
    }
  }
}
