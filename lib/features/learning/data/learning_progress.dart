import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'learning_storage_stub.dart'
    if (dart.library.js_interop) 'learning_storage_web.dart';

class LearningStorage {
  String? read() => readLearningData();
  void write(String value) => writeLearningData(value);
}

final learningStorageProvider = Provider((ref) => LearningStorage());
final learningProgressProvider =
    NotifierProvider<LearningProgress, Map<String, dynamic>>(
      LearningProgress.new,
    );

class LearningProgress extends Notifier<Map<String, dynamic>> {
  bool storageAvailable = true;
  @override
  Map<String, dynamic> build() {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(ref.read(learningStorageProvider).read() ?? '{}') as Map,
      );
    } catch (_) {
      storageAvailable = false;
      return {};
    }
  }

  String get language => state['language'] == 'en' ? 'en' : 'ru';
  Map<String, dynamic> lesson(String id) {
    final value = state['lesson:$id'];
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  void update(Map<String, dynamic> changes) {
    state = Map.unmodifiable({...state, ...changes});
    try {
      ref.read(learningStorageProvider).write(jsonEncode(state));
    } catch (_) {
      storageAvailable = false;
    }
  }

  void deferUpdate(Map<String, dynamic> changes) => scheduleMicrotask(() {
    if (ref.mounted) update(changes);
  });

  void reset() {
    state = {};
    update({});
  }
}
