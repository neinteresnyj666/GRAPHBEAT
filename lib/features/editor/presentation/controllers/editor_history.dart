part of 'editor_controller.dart';

final class _EditorHistory {
  static const _limit = 100;
  final _undo = <_HistorySnapshot>[];
  final _redo = <_HistorySnapshot>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void clear() {
    _undo.clear();
    _redo.clear();
  }

  void clearRedo() => _redo.clear();

  void record(EditorState state) {
    _undo.add(_capture(state));
    if (_undo.length > _limit) _undo.removeAt(0);
  }

  _HistorySnapshot? undo(EditorState current) {
    if (!canUndo) return null;
    _redo.add(_capture(current));
    return _undo.removeLast();
  }

  _HistorySnapshot? redo(EditorState current) {
    if (!canRedo) return null;
    record(current);
    return _redo.removeLast();
  }

  _HistorySnapshot _capture(EditorState state) => _HistorySnapshot(
    visibleInstrumentIds: state.visibleInstrumentIds,
    pattern: state.pattern,
    selectedMeasureId: state.selectedMeasureId,
    selection: state.selection,
    selectedNotes: state.selectedNotes,
  );
}

final class _HistorySnapshot {
  const _HistorySnapshot({
    required this.visibleInstrumentIds,
    required this.pattern,
    required this.selectedMeasureId,
    required this.selection,
    required this.selectedNotes,
  });

  final List<String> visibleInstrumentIds;
  final DrumPattern pattern;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
}
