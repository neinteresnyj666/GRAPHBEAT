import 'dart:convert';

import '../../editor/domain/entities/pattern.dart';
import 'pattern_codec.dart';

/// Portable lesson package: the complete groove plus a one-based measure
/// range and teacher directions. It is intentionally a single shareable file.
final class PracticeAssignment {
  static const int maxCharacters = PatternCodec.maxProjectCharacters + 20000;
  static const int maxFileBytes = maxCharacters * 3;
  const PracticeAssignment({
    required this.title,
    required this.instructions,
    required this.pattern,
    required this.firstMeasure,
    required this.lastMeasure,
    required this.createdAt,
    this.dueAt,
  });

  final String title;
  final String instructions;
  final DrumPattern pattern;
  final int firstMeasure;
  final int lastMeasure;
  final DateTime createdAt;
  final DateTime? dueAt;

  String encode() =>
      const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'format': 'ostinato-assignment',
        'version': 1,
        'title': title,
        'instructions': instructions,
        'firstMeasure': firstMeasure,
        'lastMeasure': lastMeasure,
        'createdAt': createdAt.toUtc().toIso8601String(),
        if (dueAt != null) 'dueAt': dueAt!.toUtc().toIso8601String(),
        'project': PatternCodec.encode(pattern),
      });

  static PracticeAssignment decode(String source) {
    if (source.length > maxCharacters) {
      throw const FormatException('Assignment file is too large.');
    }
    try {
      final dynamic raw = jsonDecode(source);
      if (raw is! Map<String, dynamic> ||
          raw['format'] != 'ostinato-assignment' ||
          raw['version'] != 1 ||
          raw['title'] is! String ||
          raw['instructions'] is! String ||
          raw['project'] is! String ||
          raw['firstMeasure'] is! int ||
          raw['lastMeasure'] is! int ||
          raw['createdAt'] is! String) {
        throw const FormatException('Invalid assignment file.');
      }
      final DrumPattern pattern = PatternCodec.decode(raw['project'] as String);
      final int first = raw['firstMeasure'] as int;
      final int last = raw['lastMeasure'] as int;
      final String title = (raw['title'] as String).trim();
      final String instructions = (raw['instructions'] as String).trim();
      final DateTime? due = raw['dueAt'] == null
          ? null
          : DateTime.tryParse(raw['dueAt'] as String);
      final DateTime? created = DateTime.tryParse(raw['createdAt'] as String);
      if (title.isEmpty ||
          title.length > 120 ||
          instructions.length > 2000 ||
          first < 1 ||
          last < first ||
          last > pattern.measureCount ||
          created == null ||
          raw['dueAt'] != null && due == null) {
        throw const FormatException('Invalid assignment details.');
      }
      return PracticeAssignment(
        title: title,
        instructions: instructions,
        pattern: pattern,
        firstMeasure: first,
        lastMeasure: last,
        createdAt: created,
        dueAt: due,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid Ostinato assignment.');
    }
  }
}
