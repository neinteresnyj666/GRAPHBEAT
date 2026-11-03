import 'dart:io';

import 'package:ostinato/features/projects/data/pattern_codec.dart';

/// Проверяет, что примеры документации принимаются настоящим импортным codec.
/// Запускать из корня: dart run tool/check_examples.dart.
Future<void> main() async {
  final files = Directory('docs/examples')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'));
  for (final file in files) {
    final pattern = PatternCodec.decode(await file.readAsString());
    final exported = PatternCodec.encode(pattern);
    final restored = PatternCodec.decode(exported);
    if (PatternCodec.encode(restored) != exported) {
      throw StateError('Round-trip mismatch: ${file.path}');
    }
    stdout.writeln(
      '${file.path}: OK (${pattern.measureCount} bars, ${pattern.totalNotes} notes)',
    );
  }
}
