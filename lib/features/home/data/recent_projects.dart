import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../projects/presentation/project_actions.dart';
import 'recent_storage_stub.dart'
    if (dart.library.js_interop) 'recent_storage_web.dart';

final homeProjectsProvider = FutureProvider(
  (ref) => ref.watch(projectRepositoryProvider).listProjects(),
);
final recentProjectsProvider =
    NotifierProvider<RecentProjects, Map<String, int>>(RecentProjects.new);

class RecentProjects extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() {
    try {
      final raw = jsonDecode(readRecentHistory() ?? '{}') as Map;
      return {
        for (final e in raw.entries)
          if (e.key is String && e.value is int)
            e.key as String: e.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  void opened(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final latest = state.values.fold<int>(0, (a, b) => a > b ? a : b);
    final next = {...state, id: now > latest ? now : latest + 1};
    final entries = next.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    state = Map.unmodifiable(Map.fromEntries(entries.take(100)));
    _save();
  }

  void remove(String id) {
    state = Map.unmodifiable({...state}..remove(id));
    _save();
  }

  void _save() => writeRecentHistory(jsonEncode(state));
}
