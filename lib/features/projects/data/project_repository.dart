import '../../editor/domain/entities/pattern.dart';
import 'project_database.dart';

/// Persistence boundary used by application features. Implement another
/// adapter here when a remote or encrypted store becomes available; UI code
/// should not depend on Drift schema or generated row classes for writes.
abstract interface class ProjectRepository {
  Future<void> save(DrumPattern pattern);
  Future<void> remove(String id);
  Future<DrumPattern> load(String id);
  Future<int> saveRevision(DrumPattern pattern, int? expectedRevision);
  Future<({DrumPattern pattern, int revision})> loadRevision(String id);
  Future<List<Project>> listProjects({bool favoritesOnly = false});
  Future<Map<String, Set<String>>> listProjectMeters();
  Future<void> setFavorite(String id, bool favorite);
  Future<void> setCollection(String id, String? collection);
  Future<void> setLibraryMetadata(
    String id, {
    required String? style,
    required int? difficulty,
  });
  Future<void> saveDictationSession(DictationSessionRecord record);
  Future<List<DictationSession>> listDictationSessions({int limit = 50});
  Future<void> savePracticeSession(PracticeSessionRecord record);
  Future<List<PracticeSession>> listPracticeSessions({int limit = 50});
}

/// Existing local database adapter. It intentionally keeps the proven SQLite
/// implementation intact while feature consumers depend on this boundary.
final class LocalProjectRepository implements ProjectRepository {
  const LocalProjectRepository(this.database);

  final ProjectDatabase database;

  @override
  Future<void> save(DrumPattern pattern) => database.save(pattern);
  @override
  Future<void> remove(String id) => database.remove(id);
  @override
  Future<DrumPattern> load(String id) => database.load(id);
  @override
  Future<int> saveRevision(DrumPattern pattern, int? expectedRevision) =>
      database.saveRevision(pattern, expectedRevision);
  @override
  Future<({DrumPattern pattern, int revision})> loadRevision(String id) =>
      database.loadRevision(id);
  @override
  Future<List<Project>> listProjects({bool favoritesOnly = false}) =>
      database.listProjects(favoritesOnly: favoritesOnly);
  @override
  Future<Map<String, Set<String>>> listProjectMeters() =>
      database.listProjectMeters();
  @override
  Future<void> setFavorite(String id, bool favorite) =>
      database.setFavorite(id, favorite);
  @override
  Future<void> setCollection(String id, String? collection) =>
      database.setCollection(id, collection);
  @override
  Future<void> setLibraryMetadata(
    String id, {
    required String? style,
    required int? difficulty,
  }) => database.setLibraryMetadata(id, style: style, difficulty: difficulty);
  @override
  Future<void> saveDictationSession(DictationSessionRecord record) =>
      database.saveDictationSession(record);
  @override
  Future<List<DictationSession>> listDictationSessions({int limit = 50}) =>
      database.listDictationSessions(limit: limit);
  @override
  Future<void> savePracticeSession(PracticeSessionRecord record) =>
      database.savePracticeSession(record);
  @override
  Future<List<PracticeSession>> listPracticeSessions({int limit = 50}) =>
      database.listPracticeSessions(limit: limit);
}
