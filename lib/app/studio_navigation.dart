import 'package:flutter_riverpod/flutter_riverpod.dart';

enum StudioSurface { home, editor }

enum StudioTool { metronome, rhythmTrainer, practice }

enum StudioMode { editor, metronome, rhythmTrainer, practice }

final studioNavigationProvider =
    NotifierProvider<StudioNavigation, StudioSurface>(StudioNavigation.new);

class StudioNavigation extends Notifier<StudioSurface> {
  StudioSurface? _previousSurface;

  bool get hasPreviousSurface => _previousSurface != null;

  @override
  StudioSurface build() => StudioSurface.home;
  void home() {
    if (state != StudioSurface.home) _previousSurface = state;
    state = StudioSurface.home;
  }

  void editor() {
    _previousSurface = StudioSurface.editor;
    state = StudioSurface.editor;
  }

  void returnToPrevious() {
    if (state == StudioSurface.home && _previousSurface != null) {
      state = _previousSurface!;
    }
  }
}
